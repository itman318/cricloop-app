import 'dart:convert';
import 'dart:io';
import 'package:cricloop/app.dart';
import 'package:cricloop/demo.dart';
import 'package:cricloop/main.dart';
import 'package:cricloop/models.dart';
import 'package:cricloop/reminders.dart';
import 'package:cricloop/screens/match.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The demo app: flutter test --dart-define=DEMO=true test/demo_test.dart
void main() {
  final file = File('demo/sample.json').readAsStringSync();
  final start = DateTime(2027, 2, 9, 21, 10);
  setUp(() => clock = () => start);
  setUpAll(() async {
    Future<ByteData> f(String p) async => ByteData.sublistView(await File(p).readAsBytes());
    await (FontLoader('DM Sans')..addFont(f('assets/fonts/DMSans-400.ttf'))..addFont(f('assets/fonts/DMSans-700.ttf'))).load();
    await (FontLoader('Anton')..addFont(f('assets/fonts/Anton.ttf'))).load();
  });
  Json ask(DemoSite s, String path) => s.answer(Uri.parse('https://demo.invalid/$path')) ?? (throw StateError('no answer: $path'));
  List<Match> list(DemoSite s, String path) => many(ask(s, path)['matches'], Match.new);

  test('this is the demo', () {
    expect(demo, isTrue);
    expect(builtSite, isNotEmpty);
  });

  test('every list has something, and days are near today', () {
    final s = DemoSite(file);
    expect(list(s, 'json/matches?show=live').length, 3);
    for (final m in list(s, 'json/matches?show=next')) expect(m.start!.isAfter(start), isTrue, reason: m.name);
    for (final m in list(s, 'json/matches?show=results')) expect(m.start!.isBefore(start), isTrue, reason: m.name);
    for (final m in list(s, 'json/matches?show=live')) expect(start.difference(m.start!).inMinutes, inInclusiveRange(0, 300), reason: m.name);
    expect(list(s, 'json/matches?show=next').first.start!.difference(start).inHours, lessThan(48));
    expect(list(s, 'json/matches?show=local'), isNotEmpty);
    expect(HomeData(ask(s, 'json/home')).sample, isTrue);
  });

  test('everything that can be tapped opens', () {
    final s = DemoSite(file);
    var n = 0;
    void open(String p) { n++; ask(s, p); }
    final d = obj(jsonDecode(file));
    final seen = [for (final e in obj(d['answers']).keys) ask(s, e), for (final m in d['matches'] as List) ask(s, 'data/${m['code']}.app.json')];
    void walk(dynamic x, String key) {
      if (x is List) { for (final v in x) walk(v, key); }
      if (x is! Map) return;
      if (x['code'] is String && x['code'] != '') open('data/${x['code']}.app.json');
      if (key == 'series' && x['id'] is int) open('json/series/${x['id']}');
      if ((key == 't' && x['s'] is String || key == 'rows') && x['id'] is int && x['id'] > 0) open('json/team/${x['id']}');
      if (const ['bat', 'bowl', 'squads', 'players', 'awards', 'runs', 'wkts', 'potm'].contains(key) && x['id'] is int && x['id'] > 0) open('json/player/${x['id']}');
      if (key == 'news' && x['id'] is int) open('json/news/${x['id']}');
      for (final e in x.entries) walk(e.value, '${e.key}');
    }
    for (final a in seen) walk(a, '');
    expect(n, greaterThan(1000));
    expect(file, isNot(contains('127.0.0.1')));
  });

  test('a live match moves on, ends, goes to the results and starts again', () {
    final s = DemoSite(file);
    final first = list(s, 'json/matches?show=live').firstWhere((m) => m.a.name == 'New Zealand' || m.b.name == 'New Zealand');
    FullMatch now() => FullMatch(obj(ask(s, 'data/${first.code}.app.json')['match']));
    final a = now();
    expect(a.live, isTrue);
    clock = () => start.add(DemoSite.ball * 3);
    final b = now();
    expect(b.innings.last.balls.length, greaterThan(a.innings.last.balls.length));
    expect(list(s, 'json/matches?show=live').firstWhere((m) => m.code == first.code).b.score, b.b.score);
    clock = () => start.add(DemoSite.ball * 40);
    expect(now().over, isTrue);
    expect(list(s, 'json/matches?show=live').any((m) => m.code == first.code), isFalse);
    expect(list(s, 'json/matches?show=results').first.code, first.code);
    final series = SeriesData(ask(s, 'json/series/${first.series!.id}'));
    expect([series.live.length, series.done.first.code], [0, first.code]);
    clock = () => start.add(DemoSite.ball * 71);
    expect(now().live, isTrue);
    expect(now().start, a.start);
  });

  test('search and following', () {
    final s = DemoSite(file);
    final f = Found(ask(s, 'json/search?q=mum'));
    expect([f.teams.single.name, f.matches.isNotEmpty], ['Mumbai', true]);
    expect(Found(ask(s, 'json/search?q=zzzz')).empty, isTrue);
    expect(Found(ask(s, 'json/search?q=league')).series, isNotEmpty);
    final team = s.follows.keys.single.split(':')[1];
    final l = list(s, 'json/following?team=$team');
    expect(l.first.live, isTrue);
    expect(l.every((m) => m.a.name == 'Pakistan' || m.b.name == 'Pakistan'), isTrue);
    expect(s.answer(Uri.parse('https://demo.invalid/json/team/99999')), isNull);
  });

  test('what leaves the app says that it is a sample', () {
    final s = DemoSite(file);
    final m = list(s, 'json/matches?show=next').first;
    expect(Reminders.words(m), startsWith('Sample match.'));
    expect(shareText(FullMatch(obj(ask(s, 'data/${m.code}.app.json')['match']))), contains('not a real score'));
  });

  for (final (phone, size, text) in const [('a usual phone', Size(780, 1688), 1.0), ('a small phone with large text', Size(640, 1280), 1.35)]) testWidgets('every screen opens without an address, $phone', (t) async {
    t.view..physicalSize = size..devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({'theme': 1});
    final prefs = await SharedPreferences.getInstance();
    final site = DemoSite(file);
    await prefs.setString('follows', jsonEncode(site.follows));
    app = AppState(prefs, client: site, saved: Saved(Directory.systemTemp.createTempSync()));
    Future<void> settle() async { for (var i = 0; i < 8; i++) await t.pump(const Duration(milliseconds: 100)); }
    await t.pumpWidget(const CricLoop());
    await settle();
    expect(find.textContaining('Where is your'), findsNothing);
    expect(find.textContaining('Sample data.'), findsOneWidget);
    final d = obj(jsonDecode(file));
    final paths = [for (final m in d['matches'] as List) '/m/${m['code']}', for (final k in obj(d['answers']).keys) if (RegExp(r'^json/(series|team|player|news|page)/').hasMatch(k)) '/${k.substring(5)}', '/news', '/following', '/search'];
    for (final p in paths) {
      navigator.currentState!.pushNamed(p);
      await settle();
      expect(t.takeException(), isNull, reason: p);
      expect(find.text('Not here any more'), findsNothing, reason: p);
      expect(find.byType(CircularProgressIndicator), findsNothing, reason: p);
      navigator.currentState!.pop();
      await settle();
    }
    for (final (p, title) in const [('score', 'Score a match'), ('tournaments', 'Run a tournament'), ('account', 'My account')]) {
      navigator.currentState!.pushNamed('/web', arguments: (p, title));
      await settle();
      expect(t.takeException(), isNull);
      expect(find.text('This part needs your website'), findsOneWidget);
      navigator.currentState!.pop();
      await settle();
    }
    for (final s in ['Matches', 'Score', 'Series', 'More']) {
      await t.tap(find.text(s).last, warnIfMissed: false);
      await settle();
      expect(t.takeException(), isNull, reason: s);
    }
    await t.drag(find.byType(ListView).last, const Offset(0, -900));
    await settle();
    expect(find.textContaining('CricLoop demo', skipOffstage: false), findsOneWidget);
    expect(find.text('Website address', skipOffstage: false), findsNothing);
    await t.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(minutes: 4)));
}
