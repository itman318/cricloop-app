import 'dart:convert';
import 'package:flutter/material.dart' hide Badge;
import 'package:http/http.dart' as http;
import 'app.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Stands in for the website in the demo app: made-up matches from a file, some of which move on while they are watched.
class DemoSite extends http.BaseClient {
  static const ball = Duration(seconds: 12); // the time between two balls
  static const rest = 50; // after its last ball a match stays that many balls as it is, then starts again
  final DateTime began;
  final Json _answers;
  final List<Json> _matches;
  final Map<String, dynamic> _full;
  final Map<String, List<Json>> _frames;

  factory DemoSite(String file, [DateTime? now]) {
    final at = now ?? clock();
    final d = obj(jsonDecode(file));
    final made = DateTime.parse(str(d['made']));
    final exact = Duration(minutes: at.difference(made).inMinutes ~/ 30 * 30);
    final a = at.toUtc(), b = made.toUtc();
    final days = DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day));
    // matches keep their hour of the day, only the date moves; what is live began a while ago
    dynamic move(dynamic x) {
      if (x is List) return [for (final v in x) move(v)];
      if (x is! Map) return x;
      final live = x['st'] == 'live' || x['st'] == 'break';
      return <String, dynamic>{for (final e in x.entries) '${e.key}': (e.key == 'start' || e.key == 'at') && e.value is String && e.value != '' ? DateTime.parse(e.value as String).add(e.key == 'at' || live ? exact : days).toUtc().toIso8601String() : move(e.value)};
    }

    return DemoSite._(at, obj(move(d['answers'])), [for (final m in move(d['matches']) as List) obj(m)], obj(move(d['full'])), {
      for (final e in obj(d['frames']).entries)
        // one match from its first ball on the screen to its end, so all of it began at the same time
        e.key: [for (final f in e.value as List) {...obj(move(f)), 'start': DateTime.parse(str((e.value as List).first['start'])).add(exact).toUtc().toIso8601String()}],
    });
  }
  DemoSite._(this.began, this._answers, this._matches, this._full, this._frames);

  Json _frame(String code) {
    final l = _frames[code]!, step = clock().difference(began).inSeconds ~/ ball.inSeconds;
    return l[(step % (l.length + rest)).clamp(0, l.length - 1)];
  }

  Json _line(Json m) => _frames.containsKey(m['code']) ? {for (final k in m.keys) k: _frame(str(m['code']))[k]} : m;
  dynamic _fresh(dynamic x) => x is List
      ? [for (final v in x) _fresh(v)]
      : x is Map
          ? x['t'] is List && _frames.containsKey(x['code']) ? _line(obj(x)) : {for (final e in x.entries) '${e.key}': _fresh(e.value)}
          : x;

  static bool _on(Json m) => m['st'] == 'live' || m['st'] == 'break';
  static bool _of(Json m, Set<int> teams) => (m['t'] as List).any((t) => teams.contains(whole((t as Map)['id'])));
  List<Json> _list(bool Function(Json) want, {bool newest = true}) {
    final l = [for (final m in _matches) _line(m)].where(want).toList();
    l.sort((a, b) => str(newest ? b['start'] : a['start']).compareTo(str(newest ? a['start'] : b['start'])));
    return l;
  }

  Json? answer(Uri u) {
    final p = u.path.replaceFirst(RegExp('^/'), ''), q = u.queryParameters;
    final code = RegExp(r'^data/(\w+)\.app\.json$').firstMatch(p)?[1] ?? RegExp(r'^json/match/([a-z0-9]+)$').firstMatch(p)?[1];
    if (code != null) {
      final byNumber = _matches.where((m) => '${m['id']}' == code).firstOrNull;
      final c = byNumber == null ? code : str(byNumber['code']);
      final m = _frames.containsKey(c) ? _frame(c) : _full[c];
      return m == null ? null : {'match': m};
    }
    if (p == 'json/matches') {
      final local = q['show'] == 'local';
      return {'more': false, 'matches': switch (q['show']) {
        'next' => _list((m) => m['st'] == 'upcoming' && !yes(m['local']), newest: false),
        'results' => _list((m) => m['st'] == 'completed' && !yes(m['local'])),
        _ => _list((m) => local ? yes(m['local']) && m['st'] != 'upcoming' : _on(m)),
      }};
    }
    if (p == 'json/following') {
      Set<int> ids(String k) => {for (final x in (q[k] ?? '').split(',')) int.tryParse(x) ?? 0}..remove(0);
      final teams = {...ids('team'), for (final x in ids('player')) whole(obj(obj(_answers['json/player/$x'])['player'])['team_id'])}..remove(0);
      final series = ids('series'), matches = ids('match');
      bool mine(Json m) => _of(m, teams) || matches.contains(whole(m['id'])) || series.contains(whole(obj(m['series'])['id']));
      return {'matches': [..._list((m) => _on(m) && mine(m)), ..._list((m) => m['st'] == 'upcoming' && mine(m), newest: false).take(4), ..._list((m) => m['st'] == 'completed' && mine(m)).take(4)]};
    }
    if (p == 'json/search') {
      final s = (q['q'] ?? '').trim().toLowerCase();
      bool has(dynamic n) => str(n).toLowerCase().contains(s);
      Iterable<Json> all(String kind) => [for (final e in _answers.entries) if (e.key.startsWith('json/$kind/')) obj(obj(e.value)[kind])];
      if (s.length < 2) return {'teams': <Json>[], 'players': <Json>[], 'series': <Json>[], 'matches': <Json>[]};
      return {
        'teams': [for (final t in all('team')) if (has(t['n'])) {'id': t['id'], 'n': t['n'], 'sub': t['country']}],
        'players': [for (final x in all('player')) if (has(x['n']) && whole(x['team_id']) > 0) {'id': x['id'], 'n': x['n'], 'sub': [str(x['role']), str(x['team'])].where((v) => v.isNotEmpty).join(', ')}].take(20).toList(),
        'series': [for (final x in obj(_answers['json/series'])['series'] as List) if (has((x as Map)['n'])) x],
        'matches': _list((m) => (m['t'] as List).any((t) => has((t as Map)['n']))).take(10).toList(),
      };
    }
    final a = _answers[p];
    if (a == null) return null;
    final j = obj(_fresh(a));
    if (j['live'] is List && j['done'] is List) {
      // a match that ends while it is watched moves to the results
      final live = [for (final m in j['live'] as List) obj(m)];
      j['live'] = live.where(_on).toList();
      j['done'] = [...live.where((m) => !_on(m)), ...j['done'] as List];
    }
    return j;
  }

  /// The team the demo follows from the start, so that the screens for it are not empty.
  Map<String, String> get follows => {for (final e in _answers.entries) if (e.key.startsWith('json/team/') && obj(obj(e.value)['team'])['n'] == 'Pakistan') 'team:${e.key.substring(10)}': 'Pakistan'};

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final a = answer(request.url);
    return http.StreamedResponse(Stream.value(utf8.encode(jsonEncode({'ok': a != null, ...?a}))), a == null ? 404 : 200, request: request);
  }
}

/// Where the real app opens a page of the website. The demo has no website, and says so.
class DemoStop extends StatelessWidget {
  final String path, title;
  const DemoStop(this.path, this.title, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final can = switch (path) {
      'score' => const ['Type two team names and the overs, then tap each ball', 'Undo a ball, change the batter or the bowler', 'Keep scoring when the internet drops', 'Send one link that everyone can follow'],
      'tournaments' => const ['Type the team names, and the fixtures are made for you', 'Points table with net run rate', 'Knockout up to the final'],
      _ => const ['Your matches and tournaments', 'Your club and its players', 'Your own player record'],
    };
    return Scaffold(
      appBar: PineBar(title),
      body: PullList(children: [
        const SizedBox(height: 26),
        Icon(Icons.language, size: 54, color: p.mu),
        const SizedBox(height: 14),
        Text('This part needs your website', style: big(27), textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('The demo shows sample matches and has no website behind it, so this cannot be tried here. In the real app this button opens it.', textAlign: TextAlign.center, style: st(16, c: p.mu, h: 1.4))),
        const Head('What you do here in the real app'),
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final x in can) Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.check, size: 20, color: p.dark ? gold : pine), const SizedBox(width: 12), Expanded(child: Text(x, style: st(16)))])),
        ])),
      ]),
    );
  }
}
