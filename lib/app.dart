import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'fans.dart';
import 'models.dart';
import 'screens/play.dart' show Quiz, Duel, Half, Medal;

/// Set when the app is built (--dart-define=SITE=https://...). Empty: the app asks once.
const builtSite = String.fromEnvironment('SITE');

/// The time now. Tests set it.
DateTime Function() clock = DateTime.now;

late AppState app;

class NoAnswer implements Exception {}

class Gone implements Exception {}

/// The last answers of the site, as files in the phone's cache. A long match is too big for the settings.
class Saved {
  final Directory dir;
  Saved([Directory? d]) : dir = d ?? Directory('${Directory.systemTemp.path}/cricloop');
  static const most = 40;
  /// A short name for any address: a phone refuses file names over 255 letters, and a long follow list gives one.
  File _file(String path) {
    var a = 0x811c9dc5, b = 5381;
    for (final c in utf8.encode(path)) {
      a = ((a ^ c) * 0x01000193) & 0xffffffff;
      b = (b * 33 + c) & 0xffffffff;
    }
    return File('${dir.path}/${a.toRadixString(16)}-${b.toRadixString(16)}-${path.length}');
  }

  String? read(String path) {
    try {
      return _file(path).readAsStringSync();
    } catch (_) {
      return null;
    }
  }

  void write(String path, String body) {
    try {
      dir.createSync(recursive: true);
      final f = _file(path), t = File('${f.path}.new');
      t.writeAsStringSync(body);
      t.renameSync(f.path); // a phone that stops half way keeps the old copy
      final all = dir.listSync().whereType<File>().toList();
      if (all.length > most) {
        all.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
        for (final x in all.take(all.length - most)) {
          x.deleteSync();
        }
      }
    } catch (_) {/* a full phone still shows live scores */}
  }

  void clear() {
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {/* nothing was saved */}
  }
}

/// Settings, the follow list and the way to the site.
class AppState extends ChangeNotifier {
  final SharedPreferences prefs;
  final http.Client client;
  /// True while the site does not answer, so the screens can say that scores may be old.
  final offline = ValueNotifier<bool>(false);
  final _seen = <String, ({String tag, String body})>{};
  final Saved saved;
  /// What the site has turned on: ads, votes, comments, rankings, notifications.
  final config = ValueNotifier<Config>(const Config.none());

  AppState(this.prefs, {http.Client? client, Saved? saved}) : client = client ?? http.Client(), saved = saved ?? Saved();

  String get site => builtSite.isNotEmpty ? builtSite : prefs.getString('site') ?? '';
  bool get fixedSite => builtSite.isNotEmpty;
  void setSite(String s) {
    final other = s != site;
    prefs.setString('site', s);
    _seen.clear();
    saved.clear();
    if (other) { // the numbers of another site mean other teams
      prefs.remove('follows');
      prefs.remove('codes');
    }
    offline.value = false;
    config.value = const Config.none();
    readConfig();
    notifyListeners();
  }

  /// Keep the screen on while a live match is open.
  bool get awake => prefs.getBool('awake') ?? true;
  void setAwake(bool on) {
    prefs.setBool('awake', on);
    notifyListeners();
  }

  /// The last words that found something, the newest first.
  List<String> get sought => prefs.getStringList('sought') ?? const [];
  void seek(String q) => prefs.setStringList('sought', [q, for (final s in sought) if (s.toLowerCase() != q.toLowerCase()) s].take(6).toList());

  bool get remind => prefs.getBool('remind') ?? true;
  void setRemind(bool on) {
    prefs.setBool('remind', on);
    notifyListeners();
  }

  /// What to hear about: start, wkt, res.
  Set<String> get tellKinds => (prefs.getStringList('tell') ?? const ['start', 'wkt', 'res']).toSet();
  void setTell(String kind, bool on) {
    final k = tellKinds;
    on ? k.add(kind) : k.remove(kind);
    prefs.setStringList('tell', k.toList());
    notifyListeners();
  }

  /// Members of the paid plan see no ads. The account page says so, and it is believed for ten days.
  bool get showAds => config.value.ads.on && clock().millisecondsSinceEpoch > (prefs.getInt('plus') ?? 0);
  void setPlus(bool on) {
    final was = showAds;
    on ? prefs.setInt('plus', clock().add(const Duration(days: 10)).millisecondsSinceEpoch) : prefs.remove('plus');
    if (was != showAds) notifyListeners();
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

  /// The codes of followed matches: a match shared only by its link opens by its code, not by its number.
  Map<String, String> get codes {
    try {
      return obj(jsonDecode(prefs.getString('codes') ?? '{}')).map((k, v) => MapEntry(k, str(v)));
    } catch (_) {
      return {};
    }
  }

  /// The screen of something that is followed, by its key in [follows].
  String placeOf(String key) {
    final code = key.startsWith('match:') ? codes[key.substring(6)] ?? '' : '';
    return code.isEmpty ? '/${key.replaceFirst(':', '/')}' : '/m/$code';
  }

  bool isFollowed(String kind, int id) => follows.containsKey('$kind:$id');
  void follow(String kind, int id, String name, bool on, {String code = ''}) {
    final f = follows, c = codes;
    if (on) {
      f['$kind:$id'] = name;
    } else {
      f.remove('$kind:$id');
    }
    if (kind == 'match') {
      if (on && code.isNotEmpty) c['$id'] = code; else c.remove('$id');
      prefs.setString('codes', jsonEncode(c));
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
    final c = codes;
    final links = [for (final id in (by['match'] ?? const <String>[]).take(100)) if ((c[id] ?? '').isNotEmpty) c[id]!];
    return [for (final e in by.entries) '${e.key}=${e.value.take(100).join(',')}', if (links.isNotEmpty) 'code=${links.join(',')}'].join('&');
  }

  /* ---------- reading the site ---------- */
  /// "cricloop.com/" becomes "https://cricloop.com". Null when it cannot be an address.
  static String? cleanSite(String typed) {
    var s = typed.trim();
    if (s.isEmpty || s.contains(' ')) return null;
    if (!s.contains('://')) s = 'https://$s';
    final u = Uri.tryParse(s);
    if (u == null || !u.host.contains('.') || u.userInfo.isNotEmpty) return null;
    final emulator = u.scheme == 'http' && u.host == '10.0.2.2';
    final plain = u.scheme == 'http' && !u.hasPort; // copied from a browser: the app itself only speaks https
    if (u.scheme != 'https' && !plain && !emulator) return null;
    return '${emulator ? 'http' : 'https'}://${u.authority}${u.path.replaceAll(RegExp(r'/+$'), '')}';
  }

  /// Looks for a CricLoop site at an address. When the site sends its visitors on, from cricloop.com
  /// to www.cricloop.com, the place it sends them to is the address. Null: another website answers there.
  Future<String?> findSite(String s) async {
    final asked = Uri.parse('$s/json/home');
    final r = await client.send(http.Request('GET', asked)).timeout(const Duration(seconds: 15));
    final body = await r.stream.bytesToString().timeout(const Duration(seconds: 15));
    if (r.statusCode != 200 || !body.startsWith('{"ok":true')) return null;
    final at = r is http.BaseResponseWithUrl ? (r as http.BaseResponseWithUrl).url : asked;
    return at.scheme == asked.scheme && at.path.endsWith('/json/home') ? '$at'.split('?').first.replaceFirst(RegExp(r'/json/home$'), '') : s;
  }

  /// www.cricloop.com and cricloop.com are the same website.
  static bool sameHost(String a, String b) => a.replaceFirst('www.', '') == b.replaceFirst('www.', '');

  /// Full address of a picture or page the site names, such as /uploads/x.webp.
  String at(String path) {
    if (path.startsWith('http')) return path;
    final u = Uri.parse(site);
    return '${u.scheme}://${u.authority}${path.startsWith('/') ? '' : '/'}$path';
  }

  /// A long random word this phone made for itself. It goes along only with a vote and with the leaderboard.
  String get device {
    var d = prefs.getString('device') ?? '';
    if (d.length < 32) {
      const a = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
      final r = Random.secure();
      d = [for (var i = 0; i < 40; i++) a[r.nextInt(a.length)]].join();
      prefs.setString('device', d);
    }
    return d;
  }

  String _said = '';
  Future<void> readConfig() async {
    if (site.isEmpty) return;
    try {
      final j = await get('json/config', keep: true), now = jsonEncode(j);
      if (config.value.on && now == _said) return; // nothing new, so nothing on the screen moves
      _said = now;
      config.value = Config(j);
    } on Gone {
      config.value = const Config.none(); // a site from before 1.7
    } catch (_) {/* asked again as soon as the site answers, see main */}
  }

  /// Sends a small thing to the site. An answer with ok: false has its reason in error.
  Future<Json> post(String path, Json data) async {
    try {
      final r = await client.post(Uri.parse('$site/$path'), headers: {'Accept': 'application/json', 'Content-Type': 'application/json', 'X-CL': '1', 'X-Device': device}, body: jsonEncode(data)).timeout(const Duration(seconds: 12));
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      return j is Map ? obj(j) : const {'ok': false, 'error': 'That did not work. Try again.'};
    } catch (_) {
      return const {'ok': false, 'error': 'No connection. Try again.'};
    }
  }

  /// An opened app and the ads that were looked at, as plain numbers for the owner of the site.
  Future<void> seen({bool page = false, List<int> ads = const []}) async {
    if (!config.value.on) return;
    final day = '${clock().year}-${clock().month}-${clock().day}', first = page && prefs.getString('seen') != day;
    if (first) prefs.setString('seen', day);
    await post('api/seen', {'app': 1, if (page) 'page': 1, if (first) 'first': 1, if (ads.isNotEmpty) 'ads': ads});
  }

  Future<Pick?> pick(int id) async {
    final j = await get('json/pick/$id', mine: true);
    return j['pick'] is Map ? Pick(obj(j['pick'])) : null;
  }

  Future<(Pick?, String)> vote(int id, int side) async {
    final j = await post('api/pick', {'match': id, 'side': side});
    return j['ok'] == true ? (Pick(obj(j['pick'])), '') : (null, str(j['error']));
  }

  Future<String> fanName(String name) async {
    final j = await post('api/pick', {'name': name.trim()});
    return j['ok'] == true ? '' : str(j['error']);
  }

  Future<Quiz> quiz() async => Quiz(obj((await get('json/quiz', mine: true))['quiz']));
  /// The quiz after an answer, what went wrong, and whether these are the questions of another day.
  Future<(Quiz?, String, bool)> answer(int id, int pick) async {
    final j = await post('api/quiz', {'id': id, 'pick': pick});
    return j['ok'] == true ? (Quiz(obj(j['quiz'])), '', false) : (null, str(j['error']), yes(j['new']));
  }

  Future<Duel> duel(int a, int b) async => Duel(await get('json/compare/$a-$b'));
  Future<(Half, List<Half>)> rivals(int id, String q) async {
    final j = await get('json/compare/$id${q.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(q)}'}');
    return (Half(obj(j['a'])), many(j['with'], Half.new));
  }

  Future<(List<Fan>, Fan, List<Medal>)> leaders(String span) async {
    final j = await get('json/leaders${span.isEmpty ? '' : '/$span'}', mine: true);
    return (many(j['leaders'], Fan.new), Fan(obj(j['me'])), many(j['badges'], Medal.new));
  }

  Future<Versus> versus(int id) async => Versus(await get('json/versus/$id'));
  Future<(List<Rank>, DateTime?, String)> ranking(String board) async {
    final j = await get('json/rankings/$board', keep: true);
    return (many(j['rows'], Rank.new), time(j['at']), str(j['source']));
  }

  Future<Json> get(String path, {bool keep = false, bool mine = false}) async {
    final had = _seen[path];
    try {
      final r = await client.get(Uri.parse('$site/$path'), headers: {'Accept': 'application/json', if (mine) 'X-Device': device, if (had != null && had.tag.isNotEmpty) 'If-None-Match': had.tag}).timeout(const Duration(seconds: 12));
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
      _seen.remove(path); // so the oldest is always first
      // Apache adds -gzip to the tag it sends, and does not know its own tag when it comes back with it
      _seen[path] = (tag: (r.headers['etag'] ?? '').replaceFirst('-gzip"', '"'), body: body);
      if (_seen.length > 30) _seen.remove(_seen.keys.first);
      if (keep && (had == null || had.body != body)) saved.write(path, body);
      return obj(j);
    } on Gone {
      rethrow;
    } catch (_) {
      offline.value = true;
      final old = had?.body ?? saved.read(path);
      if (old != null) {
        try {
          return obj(jsonDecode(old));
        } catch (_) {/* a damaged copy is no copy */}
      }
      throw NoAnswer();
    }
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
