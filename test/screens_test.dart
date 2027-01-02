import 'dart:convert';
import 'dart:io';
import 'package:cricloop/app.dart';
import 'package:cricloop/main.dart';
import 'package:cricloop/models.dart';
import 'package:cricloop/screens/browse.dart';
import 'package:cricloop/screens/fans.dart';
import 'package:cricloop/screens/live.dart';
import 'package:cricloop/screens/match.dart';
import 'package:cricloop/screens/more.dart';
import 'package:cricloop/screens/play.dart';
import 'package:cricloop/screens/series.dart';
import 'package:cricloop/screens/start.dart';
import 'package:cricloop/widgets.dart' show PullList, WordChip, groundPicture, tableView;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every screen is drawn at a phone's size with real answers of the site, checked for overflow and saved as a picture.
String read(String n) => File('test/data/$n.json').readAsStringSync();

http.Client site({bool down = false}) => MockClient((r) async {
      if (down) throw const SocketException('down');
      final p = r.url.path.replaceFirst(RegExp('^/'), '');
      final show = r.url.queryParameters['show'];
      final n = switch (p) {
        'json/home' => 'home', 'json/matches' => 'matches-$show', 'json/series' => 'series', 'json/series/2' || 'json/series/1' => 'series-2', 'json/series/9' => 'series-cup', 'json/news' => 'news', 'json/news/1' => 'story',
        'json/team/1' => 'team', 'json/player/1' => 'player', 'json/search' => 'search', 'json/following' => 'following', 'json/page/about' => 'page', 'json/config' => 'config', 'json/leaders' => 'leaders', 'json/rankings/men-t20i-team' => 'rankings', 'json/quiz' => 'quiz', 'api/quiz' => 'quizzed', 'json/compare/1-2' => 'compare', 'json/compare/1' => 'rivals',
        _ when p.startsWith('json/pick/') => 'pick', _ when p.startsWith('json/versus/') => 'versus', _ when p == 'api/pick' => 'voted',
        _ => p.startsWith('data/') ? p.substring(5).replaceAll('.app.json', '') : 'none',
      };
      final f = File('test/data/$n.json');
      return f.existsSync() ? http.Response.bytes(f.readAsBytesSync(), 200) : http.Response('{"ok":false}', 404);
    });

/// A busy day: [n] live matches at the top of the home screen, each with its players and its over.
Json busy(int n) {
  final h = Json.of(obj(jsonDecode(read('home'))));
  final l = [for (final x in h['matches'] as List) obj(x)];
  final base = l.firstWhere((m) => m['st'] == 'live');
  const names = [['Adelaide Strikers', 'AS', '#1B6FB5'], ['Melbourne Stars', 'MLS', '#2E9A47'], ['Brisbane Heat', 'BH', '#18A3A3'], ['Hobart Hurricanes', 'HH', '#5B3A99'], ['Sydney Sixers', 'SYS', '#C2268E'], ['Perth Scorchers', 'PS', '#E87722']];
  final more = [for (var i = 1; i < n; i++) {...base, 'id': 900 + i, 'code': 'busy$i', 'note': 'Need ${40 + i} from 30 balls', 't': [for (var s = 0; s < 2; s++) {...obj((base['t'] as List)[s]), 'n': names[(i * 2 + s) % 6][0], 's': names[(i * 2 + s) % 6][1], 'c': names[(i * 2 + s) % 6][2]}]}];
  return {...h, 'matches': [base, ...more, ...l.where((m) => m['st'] != 'live')]};
}

/// The whole match that belongs to a card of [busy].
Json? whole1(Json home, String code) {
  for (final x in home['matches'] as List) {
    final m = obj(x);
    if (m['code'] == code) return {'ok': true, 'match': {...obj(obj(jsonDecode(read('live')))['match']), ...m}};
  }
  return null;
}

http.Client busySite(int n, {bool full = true}) {
  final rest = site(), h = busy(n);
  return MockClient((r) async {
    if (r.url.path == '/json/home') return http.Response.bytes(utf8.encode(jsonEncode(h)), 200);
    final code = r.url.path.replaceFirst('/data/', '').replaceFirst('.app.json', '');
    final m = full ? whole1(h, code) : null;
    if (m != null) return http.Response.bytes(utf8.encode(jsonEncode(m)), 200);
    return http.Response.fromStream(await rest.send(http.Request('GET', r.url)));
  });
}

void main() {
  setUpAll(() async {
    Future<ByteData> f(String p) async => ByteData.sublistView(await File(p).readAsBytes());
    await (FontLoader('DM Sans')..addFont(f('assets/fonts/DMSans-400.ttf'))..addFont(f('assets/fonts/DMSans-700.ttf'))).load();
    await (FontLoader('Anton')..addFont(f('assets/fonts/Anton.ttf'))).load();
    final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(f(icons.path))).load();
  });
  final made = DateTime.parse(obj(jsonDecode(read('made')))['at'] as String);
  setUp(() => clock = () => made);

  Future<void> shot(WidgetTester t, String name, Widget home, {Size size = const Size(390, 844), bool dark = false, double text = 1, bool down = false, bool set = true, http.Client? client, Map<String, String> follows = const {}, bool config = false, Future<void> Function(WidgetTester)? act}) async {
    SharedPreferences.setMockInitialValues({if (set) 'site': 'https://x.test', 'theme': dark ? 2 : 1, 'follows': jsonEncode(follows)});
    t.view..physicalSize = size * 2..devicePixelRatio = 2..padding = const FakeViewPadding(top: 60, bottom: 40)..viewPadding = const FakeViewPadding(top: 60, bottom: 40);
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    app = AppState(await SharedPreferences.getInstance(), client: client ?? site(down: down), saved: Saved(Directory.systemTemp.createTempSync()));
    if (config) await app.readConfig();
    await t.pumpWidget(CricLoop(home: home));
    await t.runAsync(() => precacheImage(groundPicture, t.element(find.byType(MaterialApp))));
    Future<void> settle() async { for (var i = 0; i < 10; i++) await t.pump(const Duration(milliseconds: 60)); }
    await settle();
    if (act != null) { await act(t); await settle(); }
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
    await t.pumpWidget(const SizedBox());
  }

  Future<void> tab(WidgetTester t, String s) async { await t.tap(find.widgetWithText(Tab, s)); await t.pump(const Duration(milliseconds: 400)); await t.pump(const Duration(milliseconds: 400)); }

  testWidgets('home', (t) => shot(t, '01-home', const Shell()));
  testWidgets('home, four live matches', (t) => shot(t, '51-live-first', const Shell(), client: busySite(4)));
  testWidgets('home, the next live match', (t) => shot(t, '52-live-second', const Shell(), client: busySite(4), act: (t) async { await t.fling(find.byType(LiveCard).first, const Offset(-220, 0), 900); await t.pump(const Duration(seconds: 1)); expect(find.text('2 of 4 live'), findsOneWidget); }));
  testWidgets('home, a live match without its players yet', (t) => shot(t, '53-live-bare', const Shell(), client: busySite(2, full: false)));
  testWidgets('home, the players are on their way', (t) => shot(t, '58-live-waiting', const Shell(), act: (_) async {}, client: MockClient((r) async {
        if (r.url.path.startsWith('/data/')) await Future<void>.delayed(const Duration(seconds: 5));
        return http.Response.fromStream(await busySite(2).send(http.Request('GET', r.url)));
      })).then((_) => t.pump(const Duration(seconds: 20))));
  testWidgets('home, one live match, dark', (t) => shot(t, '54-live-one', const Shell(), dark: true, client: busySite(1)));
  testWidgets('home, live on a small phone with large text', (t) => shot(t, '55-live-small', const Shell(), client: busySite(3), size: const Size(320, 640), text: 1.35));
  testWidgets('home, live on a turned phone and a tablet', (t) async {
    await shot(t, '56-live-turned', const Shell(), client: busySite(3), size: const Size(844, 390));
    await shot(t, '57-live-tablet', const Shell(), client: busySite(3), size: const Size(1000, 1300));
  });
  http.Client quiet() {
    final rest = site();
    final h = Json.of(obj(jsonDecode(read('home'))));
    h['matches'] = [for (final x in h['matches'] as List) if (obj(x)['st'] != 'live') x];
    return MockClient((r) async => r.url.path == '/json/home' ? http.Response.bytes(utf8.encode(jsonEncode(h)), 200)
        : r.url.path == '/json/matches' && r.url.queryParameters['show'] == 'live' ? http.Response('{"ok":true,"matches":[],"more":false}', 200)
        : http.Response.fromStream(await rest.send(http.Request('GET', r.url))));
  }
  testWidgets('home, nothing live', (t) => shot(t, '60-home-next', const Shell(), client: quiet()));
  testWidgets('home, choose teams', (t) => shot(t, '61-home-teams', const Shell(), client: quiet(), act: (t) async {
        await t.tap(find.text('Remind me'));
        await t.pump();
        expect(find.text('You will be reminded'), findsOneWidget);
        await t.drag(find.byType(ListView).first, const Offset(0, -420));
        await t.pump();
        await t.tap(find.descendant(of: find.byType(TeamChoice), matching: find.text('Pakistan')));
        for (var i = 0; i < 6; i++) await t.pump(const Duration(milliseconds: 100));
        expect(app.isFollowed('team', 1), isTrue);
        expect(find.text('Done'), findsOneWidget);
      }));
  testWidgets('home, nothing live, small phone with large text, and dark', (t) async {
    await shot(t, '62-next-small', const Shell(), client: quiet(), size: const Size(320, 640), text: 1.35);
    await shot(t, '63-next-small-teams', const Shell(), client: quiet(), size: const Size(320, 640), text: 1.35, act: (t) => t.drag(find.byType(ListView).first, const Offset(0, -620)));
    await shot(t, '64-next-dark', const Shell(), client: quiet(), dark: true);
  });
  testWidgets('matches, nothing live', (t) => shot(t, '65-no-live', const Shell(start: 1), client: quiet()));
  testWidgets('results of one series', (t) => shot(t, '66-one-series', const Shell(start: 1), act: (t) async { await tab(t, 'Results'); for (var i = 0; i < 6; i++) await t.pump(const Duration(milliseconds: 100)); await t.tap(find.widgetWithText(WordChip, 'CUP')); await t.pump(); expect(find.text('New Zealand'), findsNothing); expect(find.text('Islamabad'), findsWidgets); }));
  testWidgets('the score as a picture', (t) async {
    for (final (n, c) in const [('live', 'live'), ('done', 'done'), ('next', 'next'), ('test', 'test')]) {
      await shot(t, '67-picture-$n', MatchScreen(c), act: (t) async { await t.tap(find.byTooltip('Share')); await t.pump(const Duration(milliseconds: 500)); await t.pump(const Duration(milliseconds: 500)); expect(find.text('Share the picture'), findsOneWidget); });
    }
    await shot(t, '68-picture-small', const MatchScreen('done'), size: const Size(320, 640), text: 1.35, act: (t) async { await t.tap(find.byTooltip('Share')); await t.pump(const Duration(milliseconds: 500)); await t.pump(const Duration(milliseconds: 500)); });
  });
  testWidgets('overs and partnerships further down', (t) async {
    await shot(t, '69-bars', const MatchScreen('live'), act: (t) async { await tab(t, 'Overs'); await t.drag(find.byType(NestedScrollView), const Offset(0, -420)); });
    await shot(t, '70-stands', const MatchScreen('done'), act: (t) async { await tab(t, 'Scorecard'); await t.drag(find.byType(NestedScrollView), const Offset(0, -900)); });
    await shot(t, '71-stands-dark-small', const MatchScreen('done'), dark: true, size: const Size(320, 640), text: 1.35, act: (t) async { await t.ensureVisible(find.widgetWithText(Tab, 'Scorecard')); await t.pump(); await tab(t, 'Scorecard'); await t.drag(find.byType(NestedScrollView), const Offset(0, -1500)); });
  });
  testWidgets('a wicket, a six and a fifty light up', (t) async {
    for (final (n, mark, kind) in const [('wicket', 'W', 'w'), ('six', '6', 'g'), ('fifty', '4', 'g')]) {
      final j = obj(obj(jsonDecode(read('live')))['match']);
      var later = false;
      final c = MockClient((r) async {
        final m = Json.of(j), l = [for (final i in m['inn'] as List) Json.of(obj(i))];
        if (later) {
          final i = l.last;
          i['comm'] = [...i['comm'] as List, [16, 3, mark, kind, 'Toby Wells to Bilal Butt', 'Big.']];
          i['balls'] = whole(i['balls']) + 1;
          if (kind == 'w') { i['w'] = whole(i['w']) + 1; i['fow'] = [...i['fow'] as List, {'s': '160/3', 'n': 'Bilal Butt', 'o': '16.3'}]; }
          if (n == 'six') i['r'] = whole(i['r']) + 6;
          if (n == 'fifty') i['bat'] = [for (final b in i['bat'] as List) {...obj(b), if (obj(b)['n'] == 'Bilal Butt') 'r': 51}];
        }
        return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, 'match': {...m, 'inn': l}})), 200);
      });
      await shot(t, '72-moment-$n', const MatchScreen('live'), client: c, act: (t) async {
        later = true;
        await t.pump(const Duration(seconds: 9));
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expect(find.text(const {'wicket': 'WICKET', 'six': 'SIX', 'fifty': '50'}[n]!), findsOneWidget);
      });
    }
  });
  testWidgets('home below', (t) => shot(t, '02-home-below', const Shell(), act: (t) => t.drag(find.byType(ListView).first, const Offset(0, -620))));
  testWidgets('home dark, following', (t) => shot(t, '03-home-dark', const Shell(), dark: true, follows: {'team:1': 'Pakistan'}));
  testWidgets('matches', (t) => shot(t, '04-matches', const Shell(start: 1)));
  testWidgets('results', (t) => shot(t, '05-results', const Shell(start: 1), act: (t) => tab(t, 'Results')));
  testWidgets('live match', (t) => shot(t, '06-live', const MatchScreen('live')));
  testWidgets('live match, scrolled', (t) => shot(t, '07-live-scrolled', const MatchScreen('live'), act: (t) => t.drag(find.byType(NestedScrollView), const Offset(0, -700))));
  testWidgets('wickets only', (t) => shot(t, '08-wickets', const MatchScreen('live'), act: (t) async { await t.drag(find.byType(NestedScrollView), const Offset(0, -420)); await t.pump(); await t.tap(find.text('Wickets')); }));
  testWidgets('scorecard', (t) => shot(t, '09-scorecard', const MatchScreen('live'), act: (t) => tab(t, 'Scorecard')));
  testWidgets('overs', (t) => shot(t, '10-overs', const MatchScreen('live'), act: (t) => tab(t, 'Overs')));
  testWidgets('squads dark', (t) => shot(t, '11-squads-dark', const MatchScreen('live'), dark: true, act: (t) async { await t.ensureVisible(find.widgetWithText(Tab, 'Squads')); await t.pump(); await tab(t, 'Squads'); }));
  testWidgets('finished match', (t) => shot(t, '12-finished', const MatchScreen('done')));
  testWidgets('test match dark', (t) => shot(t, '13-test-dark', const MatchScreen('test'), dark: true, act: (t) => tab(t, 'Scorecard')));
  testWidgets('match to come', (t) => shot(t, '14-upcoming', const MatchScreen('next')));
  testWidgets('series list', (t) => shot(t, '15-series-list', const Shell(start: 3)));
  testWidgets('series table', (t) => shot(t, '16-series-table', const SeriesScreen(2), act: (t) => tab(t, 'Table')));
  testWidgets('series stats', (t) => shot(t, '17-series-stats', const SeriesScreen(2), act: (t) => tab(t, 'Stats')));
  testWidgets('knockout', (t) => shot(t, '18-knockout', const SeriesScreen(9), act: (t) => tab(t, 'Knockout')));
  testWidgets('team', (t) => shot(t, '19-team', const TeamScreen(1)));
  testWidgets('player', (t) => shot(t, '20-player', const PlayerScreen(1)));
  testWidgets('story', (t) => shot(t, '21-story', const StoryScreen(1)));
  testWidgets('search', (t) => shot(t, '22-search', const SearchScreen(), act: (t) async { await t.enterText(find.byType(TextField), 'pak'); await t.pump(const Duration(milliseconds: 500)); }));
  testWidgets('following', (t) => shot(t, '23-following', const FollowingScreen(), follows: {'team:1': 'Pakistan', 'series:2': 'Pakistan Super League'}));
  testWidgets('following nothing', (t) => shot(t, '24-following-none', const FollowingScreen()));
  testWidgets('score', (t) => shot(t, '25-score', const Shell(start: 2)));
  testWidgets('more', (t) => shot(t, '26-more', const Shell(start: 4)));
  testWidgets('address', (t) => shot(t, '27-address', const Start(), set: false, act: (t) async { await t.enterText(find.byType(TextField), 'hello'); await t.tap(find.text('Open CricLoop')); }));
  testWidgets('no connection', (t) => shot(t, '28-offline', const Shell(), down: true));
  testWidgets('small phone, large text: home', (t) => shot(t, '30-small-home', const Shell(), size: const Size(320, 640), text: 1.35));
  testWidgets('small phone, large text: match', (t) => shot(t, '31-small-match', const MatchScreen('live'), size: const Size(320, 640), text: 1.35));
  testWidgets('small phone, large text: scorecard', (t) => shot(t, '32-small-card', const MatchScreen('live'), size: const Size(320, 640), text: 1.35, act: (t) async { await t.ensureVisible(find.widgetWithText(Tab, 'Scorecard')); await t.pump(); await tab(t, 'Scorecard'); await t.drag(find.byType(NestedScrollView), const Offset(0, -330)); }));
  testWidgets('home with a sponsor', (t) => shot(t, '40-home-ad', const Shell(), config: true, act: (t) => t.drag(find.byType(ListView).first, const Offset(0, -260))));
  testWidgets('results with a sponsor', (t) => shot(t, '41-list-ad', const Shell(start: 1), config: true, act: (t) async { await tab(t, 'Results'); await t.drag(find.byType(ListView).last, const Offset(0, -500)); }));
  testWidgets('vote before the match', (t) => shot(t, '42-pick', const MatchScreen('next'), config: true, act: (t) async { await t.tap(find.text(Match(obj(obj(jsonDecode(read('next')))['match'])).b.short).last); await t.pump(const Duration(milliseconds: 300)); expect(find.textContaining('%'), findsNWidgets(2)); }));
  testWidgets('head to head', (t) => shot(t, '43-versus', const MatchScreen('next'), config: true, act: (t) async { await t.ensureVisible(find.widgetWithText(Tab, 'Head to head')); await t.pump(); await tab(t, 'Head to head'); }));
  testWidgets('leaderboard', (t) => shot(t, '44-leaders', const LeadersScreen(), config: true));
  testWidgets('rankings dark', (t) => shot(t, '45-rankings-dark', const RankingsScreen(), config: true, dark: true));
  testWidgets('more with every part on', (t) => shot(t, '46-more-all', const Shell(start: 4), config: true));
  testWidgets('live match with every part on', (t) => shot(t, '47-live-all', const MatchScreen('live'), config: true));
  testWidgets('small phone, large text: vote, table, ranks', (t) async {
    const s = Size(320, 640);
    await shot(t, '48-small-pick', const MatchScreen('next'), config: true, size: s, text: 1.35);
    await shot(t, '49-small-leaders', const LeadersScreen(), config: true, size: s, text: 1.35);
    await shot(t, '50-small-rankings', const RankingsScreen(), config: true, size: s, text: 1.35);
  });

  testWidgets('the daily quiz', (t) async {
    await shot(t, '80-quiz', const QuizScreen(), config: true);
    await shot(t, '81-quiz-answered', const QuizScreen(), config: true, act: (t) async {
      final q = obj(obj(jsonDecode(read('quiz')))['quiz']);
      await t.tap(find.text(words(obj((q['q'] as List).first)['o']).first));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('of 5 answered'), findsOneWidget);
      expect(find.text('Right'), findsWidgets);
    });
    await shot(t, '82-quiz-small-dark', const QuizScreen(), config: true, dark: true, size: const Size(320, 640), text: 1.35);
  });
  testWidgets('a quiz that is closed says so', (t) => shot(t, '83-quiz-closed', const QuizScreen(), client: MockClient((r) async => http.Response('{"ok":false}', 404)), act: (t) async => expect(find.text('The quiz is closed at the moment.'), findsOneWidget)));
  testWidgets('two players', (t) async {
    await shot(t, '84-duel', const DuelScreen(1, 2), config: true);
    await shot(t, '85-duel-small', const DuelScreen(1, 2), config: true, size: const Size(320, 640), text: 1.35, act: (t) => t.drag(find.byType(ListView).first, const Offset(0, -700)));
    await shot(t, '86-rivals', const RivalScreen(1), config: true);
    await shot(t, '87-duel-dark-below', const DuelScreen(1, 2), config: true, dark: true, act: (t) => t.drag(find.byType(ListView).first, const Offset(0, -620)));
  });
  testWidgets('choosing the second player opens the two', (t) => shot(t, '88-chosen', const RivalScreen(1), config: true, act: (t) async {
        final w = obj((obj(jsonDecode(read('rivals')))['with'] as List).first);
        await t.tap(find.text('${w['n']}').first);
        for (var i = 0; i < 8; i++) await t.pump(const Duration(milliseconds: 100));
        expect(find.byType(DuelScreen), findsOneWidget);
      }));
  testWidgets('chance of winning', (t) async {
    await shot(t, '89-chance', const MatchScreen('live'), act: (t) async { expect(find.text('Chance of winning'), findsOneWidget); await tab(t, 'Overs'); await t.drag(find.byType(NestedScrollView), const Offset(0, -760)); });
    await shot(t, '90-chance-done-dark', const MatchScreen('done'), dark: true, act: (t) async { await tab(t, 'Overs'); await t.drag(find.byType(NestedScrollView), const Offset(0, -560)); });
  });
  testWidgets('form of a player', (t) => shot(t, '91-form', const PlayerScreen(1), config: true, act: (t) => t.drag(find.byType(ListView).first, const Offset(0, -200))));
  testWidgets('badges, and the quiz on the home screen', (t) async {
    await shot(t, '92-badges', const LeadersScreen(), config: true, act: (t) => t.drag(find.byType(ListView).first, const Offset(0, -700)));
    await shot(t, '93-home-quiz', const Shell(), config: true, act: (t) => t.drag(find.byType(ListView).first, const Offset(0, -520)));
  });
  testWidgets('a report and its match', (t) => shot(t, '94-report', const StoryScreen(1), act: (t) => t.drag(find.byType(ListView).first, const Offset(0, -500))));

  testWidgets('the open tab stays open when a new tab appears', (t) async {
    final j = obj(jsonDecode(read('live')));
    var first = true;
    final c = MockClient((r) async {
      final m = Map<String, dynamic>.of(obj(j['match']));
      if (first) m['inn'] = [for (final i in m['inn'] as List) {...obj(i), 'ov': <Object>[]}]; // before the first over is done
      return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, 'match': m})), 200);
    });
    await shot(t, '35-tabs', const MatchScreen('live'), client: c, act: (t) async {
      expect(find.widgetWithText(Tab, 'Overs'), findsNothing);
      await tab(t, 'Details');
      first = false;
      await t.pump(const Duration(seconds: 9));
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.widgetWithText(Tab, 'Overs'), findsOneWidget);
      expect(find.text('Ground').hitTestable(), findsOneWidget);
    });
  });
  testWidgets('scores come back by themselves after the signal does', (t) async {
    var down = true;
    final good = site();
    final c = MockClient((r) async => down ? throw const SocketException('down') : http.Response.fromStream(await good.send(http.Request('GET', r.url))));
    await shot(t, '36-back', const PlayerScreen(1), client: c, act: (t) async {
      expect(find.text('No connection'), findsOneWidget);
      down = false;
      await t.pump(const Duration(seconds: 11));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Kashif Shah'), findsOneWidget);
    });
  });
  testWidgets('a turned phone and a tablet', (t) async {
    for (final (n, w) in <(String, Widget)>[('home', const Shell()), ('match', const MatchScreen('live')), ('player', const PlayerScreen(1)), ('series', const SeriesScreen(2))]) {
      await shot(t, '37-turned-$n', w, size: const Size(844, 390));
      await shot(t, '38-tablet-$n', w, size: const Size(1000, 1300));
    }
  });
  testWidgets('titles stay below the status bar', (t) async {
    for (final w in <Widget>[const MatchScreen('live'), const SeriesScreen(2), const TeamScreen(1), const PlayerScreen(1), const StoryScreen(1), const PageScreen('about')]) {
      await shot(t, '34-bar', w, act: (t) async => expect(t.getCenter(find.byType(AppBar).last).dy, greaterThan(40), reason: '$w'));
    }
  });
  testWidgets('more screens fit a small phone', (t) async {
    for (final (n, w) in <(String, Widget)>[('table', const SeriesScreen(2)), ('team', const TeamScreen(1)), ('player', const PlayerScreen(1)), ('more', const Shell(start: 4)), ('score', const Shell(start: 2)), ('finished', const MatchScreen('done')), ('next', const MatchScreen('next')), ('address', const SiteScreen()), ('news', const NewsScreen()), ('series-table', const SeriesTableOnly())]) {
      await shot(t, '33-small-$n', w, size: const Size(320, 640), text: 1.35);
    }
  });
}

/// The table on a small phone with large text.
class SeriesTableOnly extends StatelessWidget {
  const SeriesTableOnly({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(body: SafeArea(child: PullList(children: tableView(context, SeriesData(obj(jsonDecode(read('series-2')))).table))));
}
