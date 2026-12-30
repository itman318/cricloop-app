import 'dart:convert';
import 'dart:io';
import 'package:cricloop/app.dart';
import 'package:cricloop/main.dart';
import 'package:cricloop/models.dart';
import 'package:cricloop/screens/browse.dart';
import 'package:cricloop/screens/match.dart';
import 'package:cricloop/when.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Json file(String n) => obj(jsonDecode(File('test/data/$n.json').readAsStringSync()));

void main() {
  test('addresses', () {
    expect(AppState.cleanSite('cricloop.com/'), 'https://cricloop.com');
    expect(AppState.cleanSite(' https://a.b.com/cric/ '), 'https://a.b.com/cric');
    for (final bad in ['', 'hello', 'http://cricloop.com', 'ftp://a.com', 'https://me:pw@a.com', 'a b.com']) {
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
    var a = AppState(prefs, client: c());
    final code = (await a.match('abcdef')).code;
    expect(asked.last.url.toString(), 'https://x.test/data/abcdef.app.json');
    await a.match('abcdef');
    expect(asked.last.headers['If-None-Match'], '"1"');
    mode = 'down';
    a = AppState(prefs, client: c()); // the app was closed and opened again
    expect((await a.match('abcdef')).code, code);
    expect(a.offline.value, isTrue);
    expect(() => a.match('other1'), throwsA(isA<NoAnswer>()));
  });
  test('following', () async {
    SharedPreferences.setMockInitialValues({'site': 'https://x.test'});
    final a = AppState(await SharedPreferences.getInstance());
    a..follow('team', 1, 'Pakistan', true)..follow('team', 2, 'New Zealand', true)..follow('series', 5, 'Cup', true);
    expect(a.followQuery, 'team=1,2&series=5');
    a.follow('team', 1, '', false);
    expect(a.isFollowed('team', 1), isFalse);
  });
}
