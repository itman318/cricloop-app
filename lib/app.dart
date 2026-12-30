import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';

/// Set when the app is built (--dart-define=SITE=https://...). Empty: the app asks once.
const builtSite = String.fromEnvironment('SITE');

/// The time now. Tests set it.
DateTime Function() clock = DateTime.now;

late AppState app;

class NoAnswer implements Exception {}

class Gone implements Exception {}

/// Settings, the follow list and the way to the site.
class AppState extends ChangeNotifier {
  final SharedPreferences prefs;
  final http.Client client;
  /// True while the site does not answer, so the screens can say that scores may be old.
  final offline = ValueNotifier<bool>(false);
  final _seen = <String, ({String tag, String body})>{};

  AppState(this.prefs, {http.Client? client}) : client = client ?? http.Client();

  String get site => builtSite.isNotEmpty ? builtSite : prefs.getString('site') ?? '';
  bool get fixedSite => builtSite.isNotEmpty;
  void setSite(String s) {
    prefs.setString('site', s);
    _seen.clear();
    for (final k in _kept) {
      prefs.remove('k:$k');
    }
    prefs.remove('kept');
    offline.value = false;
    notifyListeners();
  }

  ThemeMode get theme => ThemeMode.values[(prefs.getInt('theme') ?? 0).clamp(0, 2)];
  void setTheme(ThemeMode m) {
    prefs.setInt('theme', m.index);
    notifyListeners();
  }

  /* ---------- following: kept on this phone ---------- */
  Map<String, String> get follows {
    try {
      return obj(jsonDecode(prefs.getString('follows') ?? '{}')).map((k, v) => MapEntry(k, str(v)));
    } catch (_) {
      return {};
    }
  }

  bool isFollowed(String kind, int id) => follows.containsKey('$kind:$id');
  void follow(String kind, int id, String name, bool on) {
    final f = follows;
    if (on) {
      f['$kind:$id'] = name;
    } else {
      f.remove('$kind:$id');
    }
    prefs.setString('follows', jsonEncode(f));
    notifyListeners();
  }

  String get followQuery {
    final by = <String, List<String>>{};
    for (final k in follows.keys) {
      final p = k.split(':');
      (by[p[0]] ??= []).add(p[1]);
    }
    return [for (final e in by.entries) '${e.key}=${e.value.take(100).join(',')}'].join('&');
  }

  /* ---------- reading the site ---------- */
  List<String> get _kept => prefs.getStringList('kept') ?? [];

  /// "cricloop.com/" becomes "https://cricloop.com". Null when it cannot be an address.
  static String? cleanSite(String typed) {
    var s = typed.trim();
    if (s.isEmpty || s.contains(' ')) return null;
    if (!s.contains('://')) s = 'https://$s';
    final u = Uri.tryParse(s);
    if (u == null || !u.host.contains('.') || u.userInfo.isNotEmpty) return null;
    final emulator = u.scheme == 'http' && u.host == '10.0.2.2';
    if (u.scheme != 'https' && !emulator) return null;
    return '${u.scheme}://${u.authority}${u.path.replaceAll(RegExp(r'/+$'), '')}';
  }

  /// Full address of a picture or page the site names, such as /uploads/x.webp.
  String at(String path) {
    if (path.startsWith('http')) return path;
    final u = Uri.parse(site);
    return '${u.scheme}://${u.authority}${path.startsWith('/') ? '' : '/'}$path';
  }

  Future<Json> get(String path, {bool keep = false}) async {
    final had = _seen[path];
    try {
      final r = await client.get(Uri.parse('$site/$path'), headers: {'Accept': 'application/json', if (had != null && had.tag.isNotEmpty) 'If-None-Match': had.tag}).timeout(const Duration(seconds: 12));
      if (r.statusCode == 404) {
        offline.value = false;
        throw Gone();
      }
      if (r.statusCode == 304 && had != null) {
        offline.value = false;
        return obj(jsonDecode(had.body));
      }
      if (r.statusCode != 200) throw NoAnswer();
      final body = utf8.decode(r.bodyBytes);
      final j = jsonDecode(body);
      if (j is! Map || j['ok'] != true) throw NoAnswer();
      offline.value = false;
      _seen[path] = (tag: r.headers['etag'] ?? '', body: body);
      if (_seen.length > 60) _seen.remove(_seen.keys.first);
      if (keep && (had == null || had.body != body)) _keep(path, body);
      return obj(j);
    } on Gone {
      rethrow;
    } catch (_) {
      offline.value = true;
      final old = had?.body ?? prefs.getString('k:$path');
      if (old != null) {
        try {
          return obj(jsonDecode(old));
        } catch (_) {/* a damaged copy is no copy */}
      }
      throw NoAnswer();
    }
  }

  void _keep(String path, String body) {
    if (body.length > 400000) return;
    final l = _kept..remove(path)..add(path);
    while (l.length > 20) {
      prefs.remove('k:${l.removeAt(0)}');
    }
    prefs.setStringList('kept', l);
    prefs.setString('k:$path', body);
  }

  Future<HomeData> home() async => HomeData(await get('json/home', keep: true));
  Future<(List<Match>, bool)> matches(String show, [int page = 1]) async {
    final j = await get('json/matches?show=$show${page > 1 ? '&page=$page' : ''}', keep: page == 1);
    return (many(j['matches'], Match.new), yes(j['more']));
  }

  /// A plain file first: it costs the site almost nothing, however many phones are watching.
  Future<FullMatch> match(String code) async {
    Json j;
    try {
      j = await get('data/$code.app.json', keep: true);
    } on Gone {
      j = await get('json/match/$code');
    }
    return FullMatch(obj(j['match']));
  }

  Future<(List<Ref>, List<Ref>)> seriesList() async {
    final j = await get('json/series', keep: true);
    return (many(j['series'], Ref.new), many(j['local'], Ref.new));
  }

  Future<SeriesData> series(int id) async => SeriesData(await get('json/series/$id', keep: true));
  Future<TeamData> team(int id) async => TeamData(await get('json/team/$id'));
  Future<PlayerData> player(int id) async => PlayerData(await get('json/player/$id'));
  Future<(List<Story>, bool)> news([int page = 1]) async {
    final j = await get('json/news${page > 1 ? '?page=$page' : ''}', keep: page == 1);
    return (many(j['news'], Story.new), yes(j['more']));
  }

  Future<Story> story(int id) async => Story(obj((await get('json/news/$id', keep: true))['story']));
  Future<Found> search(String q) async => Found(await get('json/search?q=${Uri.encodeQueryComponent(q)}'));
  Future<List<Match>> following() async => follows.isEmpty ? [] : many((await get('json/following?$followQuery', keep: true))['matches'], Match.new);
  Future<(String, List<Block>)> page(String slug) async {
    final p = obj((await get('json/page/$slug', keep: true))['page']);
    return (str(p['title']), blocks(p['body']));
  }
}
