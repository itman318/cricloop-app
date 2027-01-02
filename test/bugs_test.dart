import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cricloop/ads.dart';
import 'package:cricloop/app.dart';
import 'package:cricloop/fans.dart';
import 'package:cricloop/main.dart';
import 'package:cricloop/models.dart';
import 'package:cricloop/moment.dart';
import 'package:cricloop/screens/browse.dart';
import 'package:cricloop/screens/live.dart';
import 'package:cricloop/screens/match.dart';
import 'package:cricloop/screens/series.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens_test.dart' show busy, read, site, whole1;

/// Things that once went wrong on the phone, each tried the way a person would meet it.
void main() {
  final made = DateTime.parse(obj(jsonDecode(read('made')))['at'] as String);
  setUp(() => clock = () => made);
  setUpAll(() async { // the letters of the app: the test letters are all as wide as an M
    Future<ByteData> f(String p) async => ByteData.sublistView(await File(p).readAsBytes());
    await (FontLoader('DM Sans')..addFont(f('assets/fonts/DMSans-400.ttf'))..addFont(f('assets/fonts/DMSans-700.ttf'))).load();
    await (FontLoader('Anton')..addFont(f('assets/fonts/Anton.ttf'))).load();
  });

  http.Response answer(Object j) => http.Response.bytes(utf8.encode(j is String ? j : jsonEncode(j)), 200);
  Json live() => Json.of(obj(obj(jsonDecode(read('live')))['match']));

  Future<List<Uri>> open(WidgetTester t, Widget home, FutureOr<http.Response?> Function(Uri u) says, {Map<String, String> follows = const {}}) async {
    SharedPreferences.setMockInitialValues({'site': 'https://x.test', 'theme': 1, 'follows': jsonEncode(follows)});
    t.view..physicalSize = const Size(780, 1688)..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final asked = <Uri>[];
    final rest = site();
    app = AppState(await SharedPreferences.getInstance(), saved: Saved(Directory.systemTemp.createTempSync()), client: MockClient((r) async {
      asked.add(r.url);
      return await says(r.url) ?? await http.Response.fromStream(await rest.send(http.Request('GET', r.url)));
    }));
    await t.pumpWidget(CricLoop(home: home));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 500));
    return asked;
  }

  Future<void> wait(WidgetTester t, int seconds) async {
    for (var i = 0; i < seconds * 2; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> tab(WidgetTester t, String s) async {
    await t.ensureVisible(find.widgetWithText(Tab, s));
    await t.pump();
    await t.tap(find.widgetWithText(Tab, s));
    await wait(t, 1);
  }

  Future<void> close(WidgetTester t) => t.pumpWidget(const SizedBox());

  testWidgets('a match opened from a link before the site said what is on still gets its vote box and its ad', (t) async {
    await open(t, const MatchScreen('next'), (_) => null);
    expect(find.text('Who will win?'), findsNothing);
    await app.readConfig();
    await wait(t, 1);
    expect(find.text('Who will win?', skipOffstage: false), findsOneWidget);
    expect(find.byType(SponsorCard, skipOffstage: false), findsWidgets);
    await wait(t, 2);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('the screen stays on only while a live match is open', (t) async {
    final calls = <String>[];
    const phone = MethodChannel('cricloop/score');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, (c) async { if (c.method == 'awake') calls.add(str(obj(c.arguments)['on'])); return true; });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, null));
    await open(t, const MatchScreen('live'), (_) => null);
    expect(calls, ['1']);
    await wait(t, 20);
    expect(calls, ['1']);
    await close(t);
    expect(calls, ['1', '']);
    await open(t, const MatchScreen('done'), (_) => null);
    await close(t);
    expect(calls, ['1', '']);
  });

  testWidgets('words that found something come back in an empty search', (t) async {
    await open(t, Builder(builder: (c) => Center(child: TextButton(onPressed: () => Navigator.pushNamed(c, '/search'), child: const Text('go')))), (_) => null);
    await t.tap(find.text('go'));
    await wait(t, 1);
    await t.enterText(find.byType(TextField), 'paki');
    await wait(t, 2);
    Navigator.pop(t.element(find.byType(TextField)));
    await wait(t, 1);
    expect(app.sought, ['paki']);
    await t.tap(find.text('go'));
    await wait(t, 1);
    await t.tap(find.text('paki'));
    await wait(t, 1);
    expect(find.text('Teams'), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('live cards keep their place, the open one stays open, and only the near ones are asked for', (t) async {
    var h = busy(4);
    final asked = await open(t, const Shell(), (u) {
      if (u.path == '/json/home') return answer(h);
      final m = whole1(h, u.path.replaceFirst('/data/', '').replaceFirst('.app.json', ''));
      return m == null ? null : answer(m);
    });
    bool got(String c) => asked.any((u) => u.path == '/data/$c.app.json');
    await wait(t, 1);
    expect(got('busy1'), isTrue);
    expect(got('busy2'), isFalse);
    await t.fling(find.byType(LiveCard).first, const Offset(-220, 0), 900);
    await wait(t, 1);
    expect(find.text('2 of 4 live'), findsOneWidget);
    expect(got('busy2'), isTrue);
    expect(got('busy3'), isFalse);
    final l = h['matches'] as List; // the site now has the last one first
    h = {...h, 'matches': [l[3], l[2], l[0], l[1], ...l.skip(4)]};
    await wait(t, 13);
    expect(find.text('2 of 4 live'), findsOneWidget);
    expect(find.text('Need 41 from 30 balls').hitTestable(), findsOneWidget);
    h = {...h, 'matches': [l[3], l[2], l[1], ...l.skip(4)]}; // the first match is over
    await wait(t, 13);
    expect(find.text('1 of 3 live'), findsOneWidget);
    expect(find.text('Need 41 from 30 balls').hitTestable(), findsOneWidget);
    h = {...h, 'matches': [...l.skip(4)]};
    await wait(t, 13);
    expect(find.byType(LiveCard), findsNothing);
    await wait(t, 2);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('a turned phone keeps the open live match, and a tap opens it', (t) async {
    final h = busy(3);
    await open(t, const Shell(), (u) {
      if (u.path == '/json/home') return answer(h);
      final m = whole1(h, u.path.replaceFirst('/data/', '').replaceFirst('.app.json', ''));
      return m == null ? null : answer(m);
    });
    await wait(t, 1);
    await t.fling(find.byType(LiveCard).first, const Offset(-220, 0), 900);
    await wait(t, 1);
    t.view.physicalSize = const Size(1688, 780);
    await wait(t, 2);
    expect(find.text('2 of 3 live', skipOffstage: false), findsOneWidget);
    t.view.physicalSize = const Size(780, 1688);
    await wait(t, 2);
    expect(find.text('2 of 3 live'), findsOneWidget);
    await t.tap(find.text('Need 41 from 30 balls').hitTestable());
    await wait(t, 2);
    expect(find.byType(MatchView), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('the app rests while it is not on the screen', (t) async {
    Completer<void>? slow;
    final asked = await open(t, const MatchScreen('live'), (_) async {
      await slow?.future;
      return null;
    });
    slow = Completer();
    await wait(t, 9);
    final before = asked.length;
    expect(before, 2, reason: 'the second question is on its way');
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    slow.complete();
    slow = null;
    await wait(t, 60);
    final rested = asked.length;
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await wait(t, 1);
    final woke = asked.length;
    await close(t);
    expect(rested, before);
    expect(woke, before + 1);
  });

  testWidgets('a series: the table stays open when another tab appears', (t) async {
    var first = true;
    await open(t, const SeriesScreen(2), (u) => u.path == '/json/series/2' && first ? answer({...obj(jsonDecode(read('series-2'))), 'runs': <Object>[], 'wkts': <Object>[]}) : null);
    await tab(t, 'Table');
    expect(find.text('NRR').hitTestable(), findsWidgets);
    first = false;
    await wait(t, 122);
    expect(find.widgetWithText(Tab, 'Stats'), findsOneWidget);
    expect(find.text('NRR').hitTestable(), findsWidgets);
    await close(t);
  });

  testWidgets('the table inside a match follows the other matches', (t) async {
    final asked = await open(t, const MatchScreen('live'), (_) => null);
    await tab(t, 'Table');
    await wait(t, 130);
    await close(t);
    expect(asked.where((u) => u.path == '/json/series/1').length, greaterThan(1));
  });

  testWidgets('a match opened by its number says once that there is no connection', (t) async {
    var down = false;
    await open(t, const MatchByNumber(14), (u) => down ? throw const SocketException('down') : u.path == '/json/match/14' || u.path == '/data/f4wk4q.app.json' ? answer(read('live')) : null);
    await wait(t, 1);
    down = true;
    await wait(t, 9);
    expect(find.text('No connection. Scores may be old.'), findsOneWidget);
    await close(t);
  });

  testWidgets('a match shared only by its link can be followed', (t) async {
    final asked = await open(t, const MatchScreen('f4wk4q'), (u) => u.path == '/data/f4wk4q.app.json' ? answer(read('live')) : u.path == '/json/following' ? answer({'ok': true, 'matches': <Object>[]}) : null);
    await t.tap(find.byTooltip('Follow'));
    await wait(t, 3);
    navigator.currentState!.pushNamed('/following');
    await wait(t, 2);
    final q = asked.lastWhere((u) => u.path == '/json/following').queryParameters;
    expect(q['match'], '14');
    expect(q['code'], 'f4wk4q');
    final name = find.text(FullMatch(live()).name).last;
    asked.clear();
    await t.tap(name);
    await wait(t, 1);
    expect(asked.first.path, '/data/f4wk4q.app.json');
    await close(t);
  });

  testWidgets('the look that was chosen is shown', (t) async {
    await open(t, const Shell(start: 4), (_) => null);
    Color? of(String s) => t.widget<Material>(find.ancestor(of: find.text(s), matching: find.byType(Material)).first).color;
    expect(of('Light'), isNot(Colors.transparent));
    await t.tap(find.text('Phone'));
    await wait(t, 1);
    expect(app.theme, ThemeMode.system);
    expect(of('Phone'), isNot(Colors.transparent));
    expect(of('Light'), Colors.transparent);
    await close(t);
  });

  test('someone who follows a lot keeps the saved scores too', () {
    final s = Saved(Directory.systemTemp.createTempSync());
    final path = 'json/following?team=${[for (var i = 1000; i < 1100; i++) i].join(',')}';
    s.write(path, 'x');
    expect(s.read(path), 'x');
  });

  testWidgets('super over: the other side shows its super over score', (t) async {
    final m = live();
    final over = {'sup': true, 'no': 1, 'limit': 1, 'bat': <Object>[], 'bowl': <Object>[], 'ov': <Object>[], 'comm': <Object>[]};
    m['inn'] = [...m['inn'] as List, {...over, 't': 1, 'r': 12, 'w': 1, 'o': '1', 'balls': 6, 'closed': 'overs'}, {...over, 't': 0, 'r': 5, 'w': 0, 'o': '0.3', 'balls': 3, 'target': 13, 'closed': ''}];
    m['live'] = {...obj(m['live']), 't': 0, 'sup': true};
    await open(t, const MatchScreen('live'), (u) => u.path == '/data/live.app.json' ? answer({'ok': true, 'match': m}) : null);
    Finder head(String s) => find.descendant(of: find.byType(ScoreHead), matching: find.textContaining(s, findRichText: true));
    expect(head('5/0'), findsWidgets);
    expect(head('12/1'), findsWidgets);
    expect(head('160/2'), findsNothing);
    await close(t);
  });

  testWidgets('search: clearing the box stops the question', (t) async {
    final asked = await open(t, const SearchScreen(), (_) => null);
    await t.enterText(find.byType(TextField), 'pak');
    await wait(t, 1);
    await t.enterText(find.byType(TextField), 'paki');
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.byTooltip('Clear'));
    await wait(t, 1);
    expect(asked.where((u) => u.queryParameters['q'] == 'paki'), isEmpty);
    expect(find.text('Search for a team, a player or a series.'), findsOneWidget);
    await close(t);
  });

  testWidgets('a player whose name starts with a picture', (t) async {
    final j = obj(jsonDecode(read('player')));
    await open(t, const PlayerScreen(1), (u) => u.path == '/json/player/1' ? answer({...j, 'player': {...obj(j['player']), 'n': '\u{1F525} Ali'}}) : null);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('news: a story is shown once, also when a new one pushed it to the next page', (t) async {
    Json story(int i) => {'id': i, 'title': 'Story $i', 'cat': 'News', 'at': '2026-12-30T07:59:04Z', 'img': ''};
    await open(t, const NewsScreen(), (u) => u.path != '/json/news' ? null : answer({'ok': true, 'news': u.queryParameters['page'] == '2' ? [story(2), story(1)] : [story(3), story(2)], 'more': u.queryParameters['page'] != '2'}));
    await t.tap(find.text('Show more'));
    await wait(t, 1);
    expect(find.text('Story 2'), findsOneWidget);
    expect(find.text('Story 1'), findsOneWidget);
    await close(t);
  });

  testWidgets('only the open list of matches is kept fresh', (t) async {
    final asked = await open(t, const Shell(start: 1), (_) => null);
    await tab(t, 'Results');
    asked.clear();
    await wait(t, 60);
    expect(asked.where((u) => u.queryParameters['show'] == 'live'), isEmpty);
    await tab(t, 'Live');
    await wait(t, 1);
    expect(asked.where((u) => u.queryParameters['show'] == 'live'), isNotEmpty);
    await close(t);
  });

  testWidgets('a live match without an innings yet', (t) async {
    final m = live()..['inn'] = <Object>[];
    await open(t, const MatchScreen('live'), (u) => u.path == '/data/live.app.json' ? answer({'ok': true, 'match': m}) : null);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('a Test match: each innings has its own name in Overs', (t) async {
    await open(t, const MatchScreen('test'), (_) => null);
    await tab(t, 'Overs');
    expect(find.text('New Zealand, innings 4, over by over'), findsOneWidget);
    await close(t);
  });

  testWidgets('with animations off on the phone a wicket still stays long enough to read', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    FullMatch at(int w, int balls) => FullMatch({'code': 'a1b2', 'st': 'live', 'inn': [{'t': 0, 'no': 1, 'r': 90, 'w': w, 'o': '10', 'balls': balls, 'limit': 20}]});
    Widget on(FullMatch m) => MaterialApp(home: Scaffold(body: Moment(m, child: const SizedBox(width: 400, height: 300))));
    await t.pumpWidget(on(at(2, 60)));
    expect(find.text('WICKET'), findsNothing);
    await t.pumpWidget(on(at(3, 61)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 1800));
    expect(find.text('WICKET'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('WICKET'), findsNothing);
  });

  testWidgets('the first start without a signal: the vote comes when the site answers', (t) async {
    var signal = false, asked = 0;
    await open(t, const MatchScreen('next'), (u) {
      if (!signal) throw const SocketException('no signal');
      if (u.path == '/json/config') asked++;
      return null;
    });
    watchConfig();
    await app.readConfig();
    await wait(t, 2);
    expect(app.config.value.on, isFalse);
    signal = true;
    await app.home();
    await wait(t, 2);
    expect(app.config.value.picks, isTrue);
    expect(asked, 1);
    var moved = 0;
    app.config.addListener(() => moved++);
    await app.readConfig();
    expect(moved, 0, reason: 'the same answer changes nothing');
  });

  testWidgets('a sponsor with a picture and a line under it, but no headline', (t) async {
    await open(t, Scaffold(body: SponsorCard(OwnAd({'id': 1, 'name': 'Shop', 'text': 'Bats from Sialkot', 'url': 'https://x.test/go/1'}))), (u) => null);
    expect(find.text('Bats from Sialkot'), findsOneWidget);
  });
}
