import 'chance.dart';
import 'fans.dart' show Sponsor;

/// What the site sends, read with care: a missing or odd value never stops a screen.
typedef Json = Map<String, dynamic>;

String str(dynamic v) => v == null ? '' : '$v';
int whole(dynamic v) => v is int ? v : v is num ? v.toInt() : int.tryParse('$v') ?? 0;
bool yes(dynamic v) => v == true || v == 1 || v == '1';
Json obj(dynamic v) => v is Map ? v.map((k, x) => MapEntry('$k', x)) : const {};
List<T> many<T>(dynamic v, T Function(Json) f) => v is List ? [for (final x in v) if (x is Map) f(obj(x))] : [];
List<String> words(dynamic v) => v is List ? [for (final x in v) str(x)] : [];
DateTime? time(dynamic v) => v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toLocal() : null;

class Team {
  final int id, color;
  final String name, short, logo, score, overs;
  final bool batting, won, lost;
  Team(Json j)
      : id = whole(j['id']), name = str(j['n']), short = str(j['s']), logo = str(j['logo']), score = str(j['score']), overs = str(j['ov']),
        batting = yes(j['bat']), won = yes(j['won']), lost = yes(j['lost']),
        color = 0xFF000000 | (int.tryParse(str(j['c']).replaceFirst('#', ''), radix: 16) ?? 0x0B2B26);
}

class Ref {
  final int id;
  final String name, short, sub;
  Ref(Json j) : id = whole(j['id']), name = str(j['n']), short = str(j['s'] ?? j['n']), sub = str(j['sub']);
}

class Match {
  final int id, version;
  final String code, status, title, venue, ground, format, note;
  final DateTime? start;
  final Ref? series;
  final bool local;
  final Team a, b;
  Match(Json j)
      : id = whole(j['id']), version = whole(j['v']), code = str(j['code']), status = str(j['st']), title = str(j['title']), venue = str(j['venue']), ground = str(j['vs'] ?? j['venue']), format = str(j['fmt']), note = str(j['note']),
        start = time(j['start']), series = j['series'] is Map ? Ref(obj(j['series'])) : null, local = yes(j['local']),
        a = Team(_team(j, 0)), b = Team(_team(j, 1));
  static Json _team(Json j, int i) => j['t'] is List && (j['t'] as List).length > i ? obj((j['t'] as List)[i]) : const {};
  bool get live => status == 'live' || status == 'break';
  bool get over => status == 'completed';
  bool get upcoming => status == 'upcoming';
  String get name => '${a.name} v ${b.name}';
  String get shortName => '${a.short} v ${b.short}';
  String get where => [title, ground].where((s) => s.isNotEmpty).join(', ');
  Team side(int i) => i == 0 ? a : b;
}

class Bat {
  final int id, runs, balls, fours, sixes;
  final String name, how, rate;
  final bool on;
  Bat(Json j) : id = whole(j['id']), name = str(j['n']), how = str(j['how']), on = yes(j['on']), runs = whole(j['r']), balls = whole(j['b']), fours = whole(j['f']), sixes = whole(j['s']), rate = str(j['sr']);
}

class Bowl {
  final int id, maidens, runs, wickets;
  final String name, overs, economy;
  final bool on;
  Bowl(Json j) : id = whole(j['id']), name = str(j['n']), on = yes(j['on']), overs = str(j['o']), maidens = whole(j['m']), runs = whole(j['r']), wickets = whole(j['w']), economy = str(j['e']);
}

/// One dot of the over: its mark and its kind (w wicket, g four or six).
class Dot {
  final String mark, kind;
  const Dot(this.mark, this.kind);
  Dot.from(Json j) : mark = str(j['m']), kind = str(j['k']);
}

class BallLine {
  final int over, ball;
  final Dot dot;
  final String head, text;
  /// The mark says it all: "No run." under it would only take room.
  bool get plain => RegExp(r'^(No run|\d+ runs?)\.$').hasMatch(text);
  BallLine(List v) : over = whole(v[0]), ball = whole(v[1]), dot = Dot(str(v[2]), str(v[3])), head = str(v[4]), text = str(v[5]);
}

class OverLine {
  final int no, runs, wickets, total, down;
  OverLine(List v) : no = whole(v[0]), runs = whole(v[1]), wickets = whole(v[2]), total = whole(v[3]), down = whole(v[4]);
}

class Fall {
  final String score, name, over;
  Fall(Json j) : score = str(j['s']), name = str(j['n']), over = str(j['o']);
}

class Innings {
  final int team, no, runs, wickets, legal, target, limit, extras;
  final String overs, closed, extraText;
  final bool superOver;
  final List<Bat> bat;
  final List<Bowl> bowl;
  final List<String> yet;
  final List<Fall> falls;
  final List<OverLine> byOver;
  final List<BallLine> balls;
  Innings(Json j)
      : team = whole(j['t']).clamp(0, 1), no = whole(j['no']), superOver = yes(j['sup']), runs = whole(j['r']), wickets = whole(j['w']), overs = str(j['o']), legal = whole(j['balls']), target = whole(j['target']), limit = whole(j['limit']),
        closed = str(j['closed']), extras = whole(j['ex']), extraText = str(j['exd']), bat = many(j['bat'], Bat.new), bowl = many(j['bowl'], Bowl.new), yet = words(j['yet']), falls = many(j['fow'], Fall.new),
        byOver = [for (final v in j['ov'] is List ? j['ov'] as List : const []) if (v is List && v.length > 4) OverLine(v)],
        balls = [for (final v in j['comm'] is List ? j['comm'] as List : const []) if (v is List && v.length > 5) BallLine(v)];
  String get score => closed == 'allout' ? '$runs all out' : '$runs/$wickets';
}

class LiveNow {
  final int team, left;
  final bool superOver, free, last;
  final String rate, need, stand;
  final List<Dot> seam;
  final List<Bat> bat;
  final List<Bowl> bowl;
  LiveNow(Json j)
      : team = whole(j['t']).clamp(0, 1), left = whole(j['left']), superOver = yes(j['sup']), free = yes(j['free']), last = yes(j['last']), rate = str(j['crr']), need = str(j['rrr']), stand = str(j['ship']),
        seam = many(j['seam'], Dot.from), bat = many(j['bat'], Bat.new), bowl = many(j['bowl'], Bowl.new);
}

class Person {
  final int id;
  final String name, did, role, image;
  final bool captain, keeper;
  Person(Json j) : id = whole(j['id']), name = str(j['n']), did = str(j['did']), role = str(j['role']), image = str(j['img']), captain = yes(j['cap']), keeper = yes(j['wk']);
}

class FullMatch extends Match {
  final String mode, toss, superText, formatText, share;
  final List<Innings> innings;
  final LiveNow? now;
  final Person? best;
  final List<List<Person>> squads;
  /// The last results of both teams before a match that has not started: W, L, T or N.
  final List<List<String>> form;
  final Sponsor? sponsor;
  final Chance? chance;
  /// The photos of the players, by their number.
  late final Map<int, String> photos = {for (final l in squads) for (final p in l) if (p.id > 0 && p.image.isNotEmpty) p.id: p.image};
  FullMatch(super.j)
      : sponsor = j['sponsor'] is Map ? Sponsor(obj(j['sponsor'])) : null, chance = j['chance'] is Map ? Chance(obj(j['chance'])) : null, mode = str(j['mode']), toss = str(j['toss']), superText = str(j['so']), formatText = str(j['format']), share = str(j['share']), innings = many(j['inn'], Innings.new),
        now = j['live'] is Map && j['inn'] is List && (j['inn'] as List).any((i) => i is Map) ? LiveNow(obj(j['live'])) : null, best = j['potm'] is Map ? Person(obj(j['potm'])) : null,
        squads = [for (var i = 0; i < 2; i++) j['squads'] is List && (j['squads'] as List).length > i ? many((j['squads'] as List)[i], Person.new) : <Person>[]],
        form = [for (var i = 0; i < 2; i++) j['form'] is List && (j['form'] as List).length > i ? words((j['form'] as List)[i]) : <String>[]];
}

class Story {
  final int id;
  final String title, category, image, summary, by, share;
  final DateTime? at;
  final List<Block> body;
  /// The match that a report is about.
  final Match? match;
  Story(Json j) : match = j['match'] is Map ? Match(obj(j['match'])) : null, id = whole(j['id']), title = str(j['title']), category = str(j['cat']), image = str(j['img']), at = time(j['at']), summary = str(j['summary']), by = str(j['by']), share = str(j['share']), body = blocks(j['body']);
}

/// A paragraph (p), heading (h) or list line (li) of a story.
class Block {
  final String kind, text;
  const Block(this.kind, this.text);
}

List<Block> blocks(dynamic v) => [for (final x in v is List ? v : const []) if (x is List && x.length > 1) Block(str(x[0]), str(x[1]))];

class TableRowData {
  final Team team;
  final int played, won, lost, points;
  final String rate;
  TableRowData(Json j) : team = Team(j), played = whole(j['m']), won = whole(j['w']), lost = whole(j['l']), points = whole(j['pts']), rate = str(j['nrr']);
}

class Group {
  final String name;
  final List<TableRowData> rows;
  Group(Json j) : name = str(j['g']), rows = many(j['rows'], TableRowData.new);
}

class HomeData {
  final String site;
  final bool sample;
  final List<Match> matches, local, next;
  final List<Story> news;
  final List<Ref> series;
  final Ref? tableOf;
  final List<Group> table;
  HomeData(Json j)
      : site = str(j['name']), sample = yes(j['sample']), matches = many(j['matches'], Match.new), local = many(j['local'], Match.new), next = many(j['next'], Match.new), news = many(j['news'], Story.new), series = many(j['series'], Ref.new),
        tableOf = j['table'] is Map ? Ref(obj(j['table'])) : null, table = many(obj(j['table'])['groups'], Group.new);
}

class SlotSide {
  final String name, score;
  final bool known, lost;
  SlotSide(Json j) : name = str(j['n']), score = str(j['score']), known = yes(j['known']), lost = yes(j['lost']);
}

class Slot {
  final int round;
  final String label, code, status, note;
  final bool bye;
  final DateTime? start;
  final List<SlotSide> sides;
  Slot(Json j) : round = whole(j['round']), label = str(j['label']), bye = yes(j['bye']), code = str(j['code']), status = str(j['st']), note = str(j['note']), start = time(j['start']), sides = many(j['t'], SlotSide.new);
}

class Award {
  final String title, name, team, did, image;
  final int id;
  Award(Json j) : title = str(j['title']), id = whole(j['id']), name = str(j['n']), team = str(j['team']), did = str(j['did']), image = str(j['img']);
}

class Leader {
  final int id, matches, count;
  final String name;
  Leader(Json j) : id = whole(j['id']), name = str(j['n']), matches = whole(j['m']), count = whole(j['x']);
}

class SeriesData {
  final Sponsor? sponsor;
  final Ref series;
  final String about, share;
  final List<Group> table;
  final List<Match> live, next, done;
  final List<Slot> knockout;
  final List<Award> awards;
  final List<Leader> runs, wickets;
  SeriesData(Json j)
      : sponsor = obj(j['series'])['sponsor'] is Map ? Sponsor(obj(obj(j['series'])['sponsor'])) : null, series = Ref(obj(j['series'])), about = str(obj(j['series'])['about']), share = str(obj(j['series'])['share']), table = many(j['table'], Group.new), live = many(j['live'], Match.new), next = many(j['next'], Match.new), done = many(j['done'], Match.new),
        knockout = many(j['knockout'], Slot.new), awards = many(j['awards'], Award.new), runs = many(j['runs'], Leader.new), wickets = many(j['wkts'], Leader.new);
}

class TeamData {
  final Team team;
  final String country;
  final int played, won, lost;
  /// The last results, oldest first: W L T D, or N for no result.
  final List<String> form;
  final List<Match> matches;
  final List<Person> players;
  TeamData(Json j) : played = whole(obj(j['form'])['played']), won = whole(obj(j['form'])['won']), lost = whole(obj(j['form'])['lost']), form = words(obj(j['form'])['last']), team = Team(obj(j['team'])), country = str(obj(j['team'])['country']), matches = many(j['matches'], Match.new), players = many(j['players'], Person.new);
}

class Knock {
  final String code, name, score;
  Knock(Json j) : code = str(j['code']), name = str(j['n']), score = str(j['x']);
}

class PlayerData {
  final int id, teamId, best;
  final String name, image, team, role, bat, bowl, country, born;
  final List<Block> bio;
  final List<List<String>> batting, bowling;
  final List<Knock> recent;
  final List<Outing> form;
  final Map<String, String> sum;
  PlayerData(Json r) : this._(obj(r['player']), r);
  PlayerData._(Json j, Json r)
      : id = whole(j['id']), teamId = whole(j['team_id']), best = whole(j['pom']), name = str(j['n']), image = str(j['img']), team = str(j['team']), role = str(j['role']), bat = str(j['bat']), bowl = str(j['bowl']), country = str(j['country']), born = str(j['dob']), bio = blocks(j['bio']),
        batting = [for (final x in r['batting'] is List ? r['batting'] as List : const []) words(x)], bowling = [for (final x in r['bowling'] is List ? r['bowling'] as List : const []) words(x)], recent = many(r['recent'], Knock.new), form = many(r['form'], Outing.new), sum = obj(r['sum']).map((k, v) => MapEntry(k, str(v)));
}

class Found {
  final List<Ref> teams, players, series;
  final List<Match> matches;
  Found(Json j) : teams = many(j['teams'], Ref.new), players = many(j['players'], Ref.new), series = many(j['series'], Ref.new), matches = many(j['matches'], Match.new);
  bool get empty => teams.isEmpty && players.isEmpty && series.isEmpty && matches.isEmpty;
}
