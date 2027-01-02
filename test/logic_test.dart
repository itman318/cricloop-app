import 'package:cricloop/chance.dart';
import 'package:cricloop/screens/play.dart';
import 'package:cricloop/moment.dart';
import 'package:cricloop/screens/figures.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cricloop/app.dart';
import 'package:cricloop/main.dart';
import 'package:cricloop/fans.dart';
import 'package:cricloop/models.dart';
import 'package:cricloop/push.dart';
import 'package:cricloop/reminders.dart';
import 'package:cricloop/screens/browse.dart';
import 'package:cricloop/screens/match.dart';
import 'package:cricloop/screens/more.dart' show appVersion;
import 'package:cricloop/when.dart';
import 'package:flutter/widgets.dart' show RouteSettings;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Json file(String n) => obj(jsonDecode(File('test/data/$n.json').readAsStringSync()));

void main() {
  test('addresses', () {
    expect(AppState.cleanSite('cricloop.com/'), 'https://cricloop.com');
    expect(AppState.cleanSite(' https://a.b.com/cric/ '), 'https://a.b.com/cric');
    expect(AppState.cleanSite('http://cricloop.com/'), 'https://cricloop.com');
    expect(AppState.sameHost('www.cricloop.com', 'cricloop.com'), isTrue);
    expect(AppState.sameHost('cricloop.com', 'cricloop.com.evil.test'), isFalse);
    for (final bad in ['', 'hello', 'http://cricloop.com:8080', 'ftp://a.com', 'https://me:pw@a.com', 'a b.com']) {
      expect(AppState.cleanSite(bad), isNull, reason: bad);
    }
  });
  test('links open screens', () {
    expect(screenFor(['m', 'abc123']), isA<MatchScreen>());
    expect(screenFor(['match', '14-pakistan-v-new-zealand', 'scorecard']), isA<MatchByNumber>());
    expect(screenFor(['news']), isA<NewsScreen>());
    for (final bad in [['m', '../x'], ['series', 'x'], ['admin'], ['web', 'x']]) {
      expect(screenFor(bad), isNull, reason: '$bad');
    }
  });
  test('a full match is read whole', () {
    for (final n in ['live', 'done', 'test']) {
      final j = obj(file(n)['match']);
      final m = FullMatch(j);
      expect(m.a.name, isNotEmpty);
      for (final (k, i) in m.innings.indexed) {
        final raw = (j['inn'] as List)[k] as Map;
        expect(i.bat.length, (raw['bat'] as List).length);
        expect(i.balls.length, (raw['comm'] as List).length);
        expect(i.runs, i.bat.fold(0, (s, b) => s + b.runs) + i.extras, reason: '$n innings $k');
        if (i.byOver.isNotEmpty && i.legal % 6 == 0) expect(i.byOver.last.total, i.runs);
      }
    }
    expect(FullMatch(obj(file('live')['match'])).now, isNotNull);
  });
  test('odd answers do not break', () {
    final m = FullMatch(const {'code': 'x', 't': 'nothing', 'inn': [1, {'bat': null, 'comm': [[1]]}], 'live': [], 'start': 'soon'});
    expect(m.innings.length, 1);
    expect(m.a.name, '');
    expect(HomeData(const {}).matches, isEmpty);
    expect(SeriesData(const {'series': null}).table, isEmpty);
  });
  test('times', () {
    clock = () => DateTime(2026, 12, 30, 15);
    expect(starts(DateTime(2026, 12, 30, 19, 30)), 'Today, 7:30 PM');
    expect(starts(DateTime(2026, 12, 31, 0, 5)), 'Tomorrow, 12:05 AM');
    expect(starts(DateTime(2027, 1, 3, 12)), 'Sun, 3 Jan 2027, 12:00 PM');
    expect(ago(DateTime(2026, 12, 30, 13, 50)), '1 hour ago');
    expect(count(1, 'wicket'), '1 wicket');
  });
  test('saved scores without a connection, and small answers when nothing changed', () async {
    SharedPreferences.setMockInitialValues({'site': 'https://x.test'});
    final prefs = await SharedPreferences.getInstance();
    var mode = 'ok';
    final asked = <http.Request>[];
    final body = File('test/data/live.json').readAsStringSync();
    http.Client c() => MockClient((r) async {
          asked.add(r);
          if (mode == 'down') throw const SocketException('down');
          if (r.headers['If-None-Match'] == '"1"') return http.Response('', 304);
          return http.Response.bytes(utf8.encode(body), 200, headers: {'etag': '"1"'});
        });
    final saved = Saved(Directory.systemTemp.createTempSync());
    var a = AppState(prefs, client: c(), saved: saved);
    final code = (await a.match('abcdef')).code;
    expect(asked.last.url.toString(), 'https://x.test/data/abcdef.app.json');
    await a.match('abcdef');
    expect(asked.last.headers['If-None-Match'], '"1"');
    mode = 'down';
    a = AppState(prefs, client: c(), saved: saved); // the app was closed and opened again
    expect((await a.match('abcdef')).code, code);
    expect(a.offline.value, isTrue);
    expect(() => a.match('other1'), throwsA(isA<NoAnswer>()));
  });
  test('saved answers: the newest stay, damaged ones do not matter', () {
    final d = Directory.systemTemp.createTempSync();
    final s = Saved(d);
    for (var i = 0; i < Saved.most + 5; i++) {
      s.write('json/x?n=$i', '{"n":$i}');
    }
    expect(d.listSync().length, lessThanOrEqualTo(Saved.most));
    s.write('data/a.app.json', 'x' * 900000);
    expect(s.read('data/a.app.json')!.length, 900000);
    expect(s.read('nothing'), isNull);
    s.clear();
    expect(s.read('data/a.app.json'), isNull);
    Saved(Directory('/proc/none')).write('a', 'b'); // a place that cannot be written
  });
  test('an Apache tag is sent back without its ending', () async {
    SharedPreferences.setMockInitialValues({'site': 'https://x.test'});
    String? sent;
    final a = AppState(await SharedPreferences.getInstance(), saved: Saved(Directory.systemTemp.createTempSync()), client: MockClient((r) async {
      sent = r.headers['If-None-Match'];
      return http.Response('{"ok":true}', 200, headers: {'etag': '"5a-6b-gzip"'});
    }));
    await a.get('json/home');
    await a.get('json/home');
    expect(sent, '"5a-6b"');
  });
  test('reminders: only matches still to come', () {
    final now = DateTime.utc(2026, 12, 30, 10);
    Match m(String code, String st, String? start) => Match({'code': code, 'st': st, 'start': start});
    final l = Reminders.wanted([m('a', 'upcoming', '2026-12-30T10:30:00Z'), m('b', 'upcoming', '2026-12-30T10:05:00Z'), m('c', 'live', '2026-12-30T12:00:00Z'), m('d', 'upcoming', null), m('e', 'upcoming', '2027-01-02T10:00:00Z')], now);
    expect([for (final x in l) x.code], ['a', 'e']);
    expect(Reminders.number('abc123'), isNot(Reminders.number('abc124')));
  });
  test('a reminder says the time, because it can come a little late', () {
    final m = Match({'code': 'a', 'st': 'upcoming', 'start': DateTime(2026, 12, 30, 19, 30).toUtc().toIso8601String(), 'series': {'id': 1, 'n': 'Cup'}});
    expect(Reminders.words(m), 'Starts at 7:30 PM. Cup');
  });
  test('a site that sends its visitors on', () async {
    final server = await HttpServer.bind('127.0.0.1', 0);
    final base = 'http://127.0.0.1:${server.port}';
    server.listen((r) {
      if (r.uri.path == '/json/home') {
        r.response..statusCode = 301..headers.set('location', '$base/cric/json/home');
      } else {
        r.response.write(r.uri.path == '/cric/json/home' ? '{"ok":true}' : '<html>');
      }
      r.response.close();
    });
    SharedPreferences.setMockInitialValues({});
    final a = AppState(await SharedPreferences.getInstance());
    expect(await a.findSite(base), '$base/cric');
    expect(await a.findSite('$base/cric'), '$base/cric');
    expect(await a.findSite('$base/shop'), isNull);
    await server.close(force: true);
  });
  test('the version is the same everywhere', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('\nversion: $appVersion+'));
  });
  test('a site in a folder', () async {
    SharedPreferences.setMockInitialValues({'site': 'https://x.test/cric'});
    app = AppState(await SharedPreferences.getInstance());
    expect(route(const RouteSettings(name: 'https://x.test/cric/m/abc123')), isNotNull);
    expect(route(const RouteSettings(name: '/m/abc123')), isNotNull);
    expect(app.at('/cric/uploads/a.webp'), 'https://x.test/cric/uploads/a.webp');
    app.follow('team', 1, 'Pakistan', true);
    app.setSite('https://x.test/cric');
    expect(app.follows, isNotEmpty);
    app.setSite('https://y.test');
    expect(app.follows, isEmpty);
  });
  test('following', () async {
    SharedPreferences.setMockInitialValues({'site': 'https://x.test'});
    final a = AppState(await SharedPreferences.getInstance());
    a..follow('team', 1, 'Pakistan', true)..follow('team', 2, 'New Zealand', true)..follow('series', 5, 'Cup', true);
    expect(a.followQuery, 'team=1,2&series=5');
    a.follow('team', 1, '', false);
    expect(a.isFollowed('team', 1), isFalse);
    a..follow('match', 14, 'A v B', true, code: 'ks8nu9')..follow('match', 15, 'C v D', true);
    expect(a.followQuery, 'team=2&series=5&match=14,15&code=ks8nu9');
    expect([a.placeOf('match:14'), a.placeOf('match:15'), a.placeOf('team:2')], ['/m/ks8nu9', '/match/15', '/team/2']);
    a.follow('match', 14, '', false);
    expect(a.followQuery, 'team=2&series=5&match=15');
  });

  test('how long until a match', () {
    final now = DateTime(2026, 12, 31, 12);
    final was = clock;
    clock = () => now;
    addTearDown(() => clock = was);
    String in_(Duration d) => until(now.add(d));
    expect(in_(const Duration(seconds: 20)), 'a moment');
    expect(in_(const Duration(minutes: 9, seconds: 5)), '9 min');
    expect(in_(const Duration(minutes: 125)), '2h 05m');
    expect(in_(const Duration(hours: 24)), '1 day');
    expect(in_(const Duration(hours: 47)), '1 day 23h');
    expect(in_(const Duration(hours: 49)), '');
    expect(in_(const Duration(minutes: -1)), '');
    expect(until(null), '');
  });

  test('a ball that needs one line, and a side that is all out', () {
    bool plain(String t) => BallLine([1, 2, '1', '', 'A to B', t]).plain;
    expect([plain('No run.'), plain('1 run.'), plain('3 runs.')], [true, true, true]);
    expect([plain('Wide.'), plain('Free hit. No run.'), plain('Driven to cover, 1 run.'), plain('')], [false, false, false, false]);
    expect(Innings({'r': 112, 'w': 10, 'closed': 'allout'}).score, '112 all out');
    expect(Innings({'r': 195, 'w': 7, 'closed': 'overs'}).score, '195/7');
  });

  test('the short ground in lists, the whole one in the details', () {
    final m = Match({'title': '17th Match', 'venue': 'Perth Stadium, Perth, Western Australia', 'vs': 'Perth Stadium'});
    expect(m.where, '17th Match, Perth Stadium');
    expect(m.venue, 'Perth Stadium, Perth, Western Australia');
    expect(Match({'title': 'Final', 'venue': 'Main Ground'}).where, 'Final, Main Ground');
  });

  test('the topics of what is followed', () {
    expect(Push.topics(['team:1', 'match:22', 'player:7', 'club:3'], {'wkt', 'res'}), {'news', 't1.wkt', 't1.res', 'm22.wkt', 'm22.res', 'p7.wkt', 'p7.res'});
    expect(Push.topics(['team:1'], {'wkt'}, on: false), isEmpty);
  });

  test('topics settle on the newest wish, also when a round is slow', () async {
    SharedPreferences.setMockInitialValues({'topics': ['news', 't9.wkt']});
    app = AppState(await SharedPreferences.getInstance());
    final old = Push.carry, at = <String>{'news', 't9.wkt'};
    addTearDown(() => Push.carry = old);
    final gate = Completer<void>();
    Push.carry = (t, join) async {
      await gate.future;
      join ? at.add(t) : at.remove(t);
    };
    var want = {'news', 't1.wkt', 't2.wkt'};
    final first = Push.settle(() => want);
    want = {'news', 't2.wkt'}; // team 1 is unfollowed while the phone is still on its way to Google
    final second = Push.settle(() => want);
    gate.complete();
    await Future.wait([first, second]);
    expect(at, want);
    expect(app.prefs.getStringList('topics')!.toSet(), want);
    Push.carry = (t, join) async => throw const FormatException('no connection');
    await Push.settle(() => {'news', 't5.wkt'});
    expect(app.prefs.getStringList('topics')!.toSet(), want, reason: 'nothing was joined, so nothing is written down');
  });

  test('the new parts: odd answers do not break, and an older site has none of them', () {
    final old = Config(const {'picks': true});
    expect(old.quiz, isFalse);
    expect(old.compare, isFalse);
    final c = Chance(const {'p': '50', 'line': [[1, 50, 1], 'x', [2], ['a', 'b', 1], [1.3, 61.0, 2]], 'full': null});
    expect(c.now, isNull);
    expect(c.line.length, 2);
    expect(Chance(const {}).line, isEmpty);
    final q = Quiz(const {'q': [{'id': '4', 'q': 'x', 'o': ['a', 'b'], 'pick': null}], 'done': 0});
    expect(q.list.first.pick, isNull);
    expect(q.over, isFalse);
    expect(Duel(const {'rows': [['Runs', 5, null, 1], ['x']]}).rows, [('Runs', '5', '', 1)]);
    expect(FormBars.fits([Outing(const {'r': 0}), Outing(const {'r': null, 'w': 0})], true), isFalse);
    expect(FormBars.fits([Outing(const {'w': 0}), Outing(const {'w': 0})], false), isFalse);
    expect(FormBars.fits([Outing(const {'r': 0}), Outing(const {'r': 9})], true), isTrue);
  });
  test('which ad comes where', () {
    final p = AdPlan({'on': true, 'slots': ['feed', 'list'], 'every': 1, 'own': [{'id': 1, 'w': 10, 'slots': ['feed']}, {'id': 2, 'w': 1, 'slots': ['feed']}], 'admob': {'banner': 'b', 'list': ''}});
    final n = {1: 0, 2: 0};
    for (var i = 0; i < 110; i++) {
      final a = p.pick('feed', i)!;
      n[a.id] = n[a.id]! + 1;
    }
    expect(n, {1: 100, 2: 10});
    // shares that add up to 7 or 21: every sponsor still gets its turn
    for (final w in const [[5, 1, 1], [10, 10, 1], [10, 5, 5, 1], [1], [5, 5]]) {
      final q = AdPlan({'on': true, 'slots': ['feed'], 'own': [for (var i = 0; i < w.length; i++) {'id': i + 1, 'w': w[i], 'slots': ['feed']}]}), sum = w.fold(0, (a, b) => a + b);
      final got = [for (final _ in w) 0];
      for (var i = 0; i < sum * 10; i++) {
        got[q.pick('feed', i)!.id - 1]++;
      }
      expect(got, [for (final x in w) x * 10]);
    }
    expect(p.pick('list', 0), isNull);
    expect(p.pick('side', 0), isNull);
    expect([p.unit('list'), p.unit('side'), p.every], ['b', '', 6]);
    expect(const AdPlan.none().unit('feed'), '');
    expect(AdPlan({'on': false, 'slots': ['feed'], 'own': [{'id': 1, 'w': 1, 'slots': ['feed']}]}).pick('feed', 0), isNull);
  });

  group('figures', () {
    FullMatch m(String n) => FullMatch(obj(obj(jsonDecode(File('test/data/$n.json').readAsStringSync()))['match']));
    Json inn(Map<String, Object> x) => {'t': 0, 'no': 1, 'r': 90, 'w': 2, 'o': '10', 'balls': 60, 'limit': 20, 'target': 0, 'closed': '', 'fow': [{'s': '30/1', 'n': 'A', 'o': '4'}, {'s': '30/2', 'n': 'B', 'o': '4.1'}], ...x};
    test('partnerships add up to the score', () {
      for (final n in ['live', 'done', 'test']) {
        for (final i in m(n).innings) {
          final l = stands(i);
          if (l.isNotEmpty && l.last.$2) expect(l.fold(0, (s, x) => s + x.$1), i.runs, reason: n);
          expect(l.length, lessThanOrEqualTo(10));
        }
      }
      expect(stands(Innings(inn({}))), [(30, false), (0, false), (60, true)]);
      expect(stands(Innings(inn({'fow': [{'s': '', 'n': 'A', 'o': '4'}]}))), isEmpty);
      expect([1, 2, 3, 4, 10, 11].map(nth), ['1st', '2nd', '3rd', '4th', '10th', '11th']);
    });
    test('a first innings is on course for a total, a chase and a Test are not', () {
      expect(onCourse(Innings(inn({}))), '180');
      expect(onCourse(Innings(inn({'target': 200}))), '');
      expect(onCourse(Innings(inn({'limit': 0}))), '');
      expect(onCourse(Innings(inn({'balls': 12}))), '');
      expect(onCourse(Innings(inn({'closed': 'overs'}))), '');
    });
    test('the best of a match are from both teams', () {
      final l = stars(m('done'));
      expect(l.length, 4);
      expect({for (final x in l) x.$1.name}.length, 2);
      expect(stars(m('next')), isEmpty);
      final both = FullMatch({'code': 'a1b2', 'st': 'completed', 'inn': [inn({'bat': [{'id': 5, 'n': 'Y', 'r': 59, 'b': 46}]}), {...inn({'bowl': [{'id': 5, 'n': 'Y', 'o': '4', 'r': 28, 'w': 3}, {'id': 6, 'n': 'Z', 'o': '4', 'r': 30, 'w': 2}]}), 't': 1}]});
      expect([for (final x in stars(both)) x.$4], ['59 (46), 3/28']);
    });
    test('big moments', () {
      FullMatch at(Map<String, Object> x, [String st = 'live']) => FullMatch({'code': 'a1b2', 'st': st, 'inn': [inn(x)]});
      const ball = [9, 6, '1', '', 'X to Y', ''];
      final a = at({'comm': [ball], 'bat': [{'id': 5, 'n': 'Y', 'r': 44, 'b': 30}]});
      expect(bigMoment(a, a), isNull);
      expect(bigMoment(a, at({'r': 96, 'balls': 61, 'comm': [ball, [10, 1, '6', 'g', 'X to Y', '']], 'bat': [{'id': 5, 'n': 'Y', 'r': 49, 'b': 31}]}))?.$1, 'SIX');
      expect(bigMoment(a, at({'r': 96, 'balls': 61, 'comm': [ball, [10, 1, '6', 'g', 'X to Y', '']], 'bat': [{'id': 5, 'n': 'Y', 'r': 50, 'b': 31}]}))?.$1, '50');
      expect(bigMoment(a, at({'w': 3, 'balls': 61, 'comm': [ball, [10, 1, 'W', 'w', 'X to Y', '']]}))?.$1, 'WICKET');
      expect(bigMoment(a, at({'r': 180, 'w': 5, 'balls': 110})), isNull, reason: 'a long time without a look');
      expect(bigMoment(a, at({'r': 80, 'balls': 59})), isNull, reason: 'a ball taken back');
      expect(bigMoment(a, at({'w': 3, 'balls': 61}, 'completed')), isNull);
    });
  });
}
