import 'dart:math' as math;
import 'package:flutter/material.dart' hide Badge;
import 'package:flutter/services.dart';
import '../ads.dart';
import '../app.dart';
import '../chance.dart';
import '../models.dart';
import '../theme.dart';
import '../pin.dart';
import '../when.dart';
import '../widgets.dart';
import '../moment.dart';
import 'fans.dart';
import 'figures.dart';
import 'picture.dart';
import 'series.dart' show Framed;

/// Old links carry the match number: find its code, then show the match.
class MatchByNumber extends StatefulWidget {
  final int id;
  const MatchByNumber(this.id, {super.key});
  @override
  State<MatchByNumber> createState() => _MatchByNumberState();
}

class _MatchByNumberState extends State<MatchByNumber> {
  String code = '';
  @override
  Widget build(BuildContext context) => _MatchPage(() async {
        if (code.isEmpty) code = str(obj((await app.get('json/match/${widget.id}'))['match'])['code']);
        return app.match(code);
      });
}

class MatchScreen extends StatelessWidget {
  final String code;
  const MatchScreen(this.code, {super.key});
  @override
  Widget build(BuildContext context) => _MatchPage(() => app.match(code));
}

class _MatchPage extends StatelessWidget {
  final Future<FullMatch> Function() get;
  const _MatchPage(this.get);
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Load<FullMatch>(
          get: get,
          every: (m) => Duration(seconds: m.status == 'live' ? 8 : m.status == 'break' ? 20 : m.over ? 300 : 60),
          goneText: 'The match was removed, or the link is old.',
          show: (c, m, again) => Material(color: Pal.of(c).bg, child: MatchView(m, again)),
        ).framed(),
      );
}

String shareText(FullMatch m) => [m.name, for (final t in [m.a, m.b]) if (t.score.isNotEmpty) '${t.name} ${t.score}${t.overs.isEmpty ? '' : ' (${t.overs})'}', matchNote(m), m.share].where((s) => s.isNotEmpty).join('\n');

class MatchView extends StatefulWidget {
  final FullMatch m;
  final Future<void> Function() again;
  const MatchView(this.m, this.again, {super.key});
  @override
  State<MatchView> createState() => _MatchViewState();
}

class _MatchViewState extends State<MatchView> with TickerProviderStateMixin, KeptTabs {
  bool lit = false;
  /// The screen does not go dark while a live match is open.
  void light(bool on) {
    if (on != lit) Pin.awake(lit = on);
  }

  @override
  void initState() {
    super.initState();
    light(widget.m.live && app.awake);
  }

  @override
  void dispose() {
    light(false);
    super.dispose();
  }

  /// A wicket while the match is on the screen: a short tap in the hand.
  @override
  void didUpdateWidget(MatchView old) {
    super.didUpdateWidget(old);
    light(widget.m.live && app.awake);
    final a = old.m.innings, b = widget.m.innings;
    if (widget.m.live && a.isNotEmpty && a.length == b.length && b.last.wickets > a.last.wickets) HapticFeedback.mediumImpact();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final played = m.innings.isNotEmpty;
    final list = <(String, Widget)>[
      if (played) ('Commentary', Commentary(m)) else ('Details', PullList(id: 'info', children: facts(context, m))),
      if (played) ('Scorecard', Scorecard(m)),
      if (played && m.innings.any((i) => i.byOver.isNotEmpty)) ('Overs', OversView(m)),
      if (played) ('Details', PullList(id: 'info', children: facts(context, m))),
      ('Squads', SquadsView(m)),
      if (app.config.value.on && !m.local && m.id > 0) ('Head to head', VersusView(m)),
      if (m.series != null) ('Table', SeriesTable(m)),
    ];
    final c = control([for (final t in list) t.$1]);
    return NestedScrollView(
      headerSliverBuilder: (_, _) => [
        SliverAppBar(
          pinned: true, backgroundColor: pine, foregroundColor: Colors.white, surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0, titleSpacing: Navigator.canPop(context) ? 0 : 16,
          title: Text(m.live && m.now != null ? '${m.side(m.now!.team).short} ${m.now!.superOver ? m.innings.last.score : m.side(m.now!.team).score}  v ${m.side(1 - m.now!.team).short}' : m.shortName, style: st(18, b: true, c: Colors.white)),
          actions: [if (m.live && Pin.can) PinButton(m), if (m.id > 0) FollowButton('match', m.id, m.name, code: m.code), IconButton(tooltip: 'Share', color: Colors.white, icon: const Icon(Icons.share_outlined), onPressed: () => sharePicture(context, m, shareText(m))), const SizedBox(width: 4)],
        ),
        SliverToBoxAdapter(child: Moment(m, child: ScoreHead(m))),
        SliverPersistentHeader(pinned: true, delegate: PinnedTabs(pineTabs(names, c), names.join())),
      ],
      body: RefreshIndicator(onRefresh: widget.again, notificationPredicate: (n) => n.depth <= 2, child: TabBarView(controller: c, children: [for (final t in list) t.$2])),
    );
  }
}

/* ---------- the score at the top ---------- */
class ScoreHead extends StatelessWidget {
  final FullMatch m;
  const ScoreHead(this.m, {super.key});
  @override
  Widget build(BuildContext context) => Ground(
        padding: EdgeInsets.fromLTRB(edge(context) + 4, 6, edge(context) + 4, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Tag(m), const SizedBox(width: 10),
            Expanded(child: Text([if (m.series != null) m.series!.name, m.where].where((s) => s.isNotEmpty).join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: st(14.5, c: mist))),
          ]),
          PresentedBy(m.sponsor),
          const SizedBox(height: 12),
          if (m.now != null) ..._live(m.now!, ChanceBar.room(context)) else if (m.upcoming) _before() else ..._both(context),
        ]),
      );

  List<Widget> _live(LiveNow n, bool room) {
    final t = m.side(n.team), o = m.side(1 - n.team);
    final i = m.innings.last;
    // in a super over the other side has its super over score, or none when it still has to bat
    final other = !n.superOver ? o.score : i.target > 0 && m.innings.length > 1 ? m.innings[m.innings.length - 2].score : '';
    Widget num(String k, String v) => Text.rich(TextSpan(text: '$k ', style: st(15, c: mist), children: [TextSpan(text: v, style: st(15, b: true, c: Colors.white))]));
    return [
      Row(children: [Badge(t, size: 32), const SizedBox(width: 11), Expanded(child: Text(n.superOver ? '${t.name}, super over' : t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: st(20, b: true, c: Colors.white)))]),
      const SizedBox(height: 4),
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Pop(n.superOver ? i.score : t.score, big(68, c: Colors.white)))),
        const SizedBox(width: 14),
        Text('${i.overs} overs', style: st(17, c: mist)),
      ]),
      if (m.note.isNotEmpty) Text(m.note, style: st(18, b: true, c: gold)),
      const SizedBox(height: 16),
      Row(children: [
        Badge(o, size: 26), const SizedBox(width: 11),
        Expanded(child: Text(o.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: st(17, b: true, c: Colors.white))),
        other.isEmpty ? Text('Bowling', style: st(15, c: mist)) : Text(other, style: big(23, c: Colors.white)),
      ]),
      if (Chase.fits(i)) ...[const SizedBox(height: 8), Chase(i)],
      const SizedBox(height: 12),
      Wrap(spacing: 24, runSpacing: 4, children: [num('CRR', n.rate), if (n.need.isNotEmpty) num('RRR', n.need), if (onCourse(i).isNotEmpty) num('On course for', onCourse(i))]),
      if (room && m.chance?.now != null) ...[const SizedBox(height: 14), ChanceBar(m, m.chance!.now!)],
      const SizedBox(height: 14),
      Seam(n),
      if (n.free) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Free hit', style: st(15, b: true, c: gold))),
    ];
  }

  Widget _before() => Column(children: [
        Row(children: [
          for (final t in [m.a, m.b]) Expanded(child: Column(children: [Badge(t, size: 64), const SizedBox(height: 8), Text(t.name, textAlign: TextAlign.center, style: st(17, b: true, c: Colors.white)), const SizedBox(height: 7), Form5(m.form[identical(t, m.a) ? 0 : 1])])),
        ]),
        const SizedBox(height: 14),
        Center(child: Text(starts(m.start), style: st(17, b: true, c: gold))),
        Center(child: Countdown(m.start, big(30, c: Colors.white), before: 'Starts in ')),
      ]);

  List<Widget> _both(BuildContext context) => [
        for (final t in [m.a, m.b])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              Badge(t, size: 34), const SizedBox(width: 12),
              Expanded(child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: st(18, b: true, c: t.lost ? mist : Colors.white))),
              if (t.overs.isNotEmpty) Text('(${t.overs})  ', style: st(14, c: mist)),
              Text(t.score.isEmpty && m.live ? 'Yet to bat' : t.score, style: t.score.isEmpty ? st(14.5, c: mist) : big(30, c: t.lost ? mist : Colors.white)),
            ]),
          ),
        if (m.superText.isNotEmpty) Text('Super over: ${m.superText}', style: st(15, c: mist)),
        const SizedBox(height: 6),
        if (m.note.isNotEmpty) Text(m.note, style: st(17, b: true, c: gold)),
      ];
}

/* ---------- commentary ---------- */
class Commentary extends StatefulWidget {
  final FullMatch m;
  const Commentary(this.m, {super.key});
  @override
  State<Commentary> createState() => _CommentaryState();
}

class _CommentaryState extends State<Commentary> {
  String only = '';

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final p = Pal.of(context);
    final rows = <Object>[]; // an over bar, a ball, or the end of an innings
    for (final i in m.innings.reversed) {
      if (only.isEmpty ? i.closed.isNotEmpty : i.balls.any((b) => b.dot.kind == only)) rows.add(i);
      final overs = {for (final o in i.byOver) o.no: o};
      int? at;
      for (final b in i.balls.reversed) {
        if (only.isEmpty && b.over != at) {
          at = b.over;
          final o = overs[b.over + 1];
          if (o != null) rows.add((i, o));
        }
        if (only.isEmpty || b.dot.kind == only) rows.add(b);
      }
    }
    final n = m.now;
    final top = <Widget>[
      if (n != null && (n.bat.isNotEmpty || n.bowl.isNotEmpty)) ...[
        if (n.bat.isNotEmpty)
          Grid('Batting', const [('R', 40), ('B', 40), ('4s', 30), ('6s', 30), ('SR', 52)], [for (final b in n.bat) GridLine(b.on ? '${b.name}\u00a0*' : b.name, ['${b.runs}', '${b.balls}', '${b.fours}', '${b.sixes}', b.rate], lead: Face(b.name, m.photos[b.id] ?? '', size: 30), onTap: () => openPlayer(context, b.id))]),
        const SizedBox(height: 10),
        if (n.bowl.isNotEmpty) bowling(context, n.bowl, m.photos),
        if (n.stand.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: Text.rich(TextSpan(text: 'Partnership ', style: st(15, c: p.mu), children: [TextSpan(text: n.stand, style: st(15, b: true, c: p.tx))]))),
      ],
      if (m.best != null) BestPlayer(m.best!),
      if (m.over) Stars(m),
      const AdPlace('side'),
      Padding(padding: const EdgeInsets.only(top: 10), child: PickBox(m)),
      ...talk(context, m),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final f in const [('', 'All balls'), ('w', 'Wickets'), ('g', 'Fours and sixes')])
          WordChip(f.$2, only == f.$1, () => setState(() => only = f.$1)),
      ]),
      const SizedBox(height: 12),
      if (rows.whereType<BallLine>().isEmpty) Note(only.isNotEmpty ? 'None so far.' : m.innings.any((i) => i.legal > 0) ? 'There is no ball by ball for this match. The scorecard has every number.' : 'The first ball is on its way.'),
    ];
    return ListView.builder(
      key: const PageStorageKey('comm'),
      padding: EdgeInsets.fromLTRB(edge(context), 14, edge(context), 24 + MediaQuery.paddingOf(context).bottom),
      itemCount: rows.length + 1,
      itemBuilder: (c, k) {
        if (k == 0) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: top);
        final r = rows[k - 1];
        if (r is BallLine) return _ball(r, p);
        if (r is Innings) return only.isEmpty ? _bar(p, r.superOver ? 'End of super over' : 'End of innings', '${m.side(r.team).name} ${r.score} (${r.overs})', '', true) : _bar(p, m.side(r.team).name, '${r.score} (${r.overs})', r.superOver ? 'super over' : m.innings.length > 2 ? 'innings ${r.no}' : '', true);
        final (i, o) = r as (Innings, OverLine);
        return _bar(p, 'End of over ${o.no}', '${m.side(i.team).short} ${o.total}/${o.down}', count(o.runs, 'run') + (o.wickets > 0 ? ', ${count(o.wickets, 'wicket')}' : ''), false);
      },
    );
  }

  Widget _bar(Pal p, String a, String b, String mid, bool strong) => Container(
        margin: const EdgeInsets.symmetric(vertical: 6), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        foregroundDecoration: const BoxDecoration(border: Border(left: BorderSide(color: gold, width: 4))),
        decoration: BoxDecoration(color: strong ? field : p.soft, borderRadius: const BorderRadius.horizontal(right: Radius.circular(10))),
        child: Row(children: [
          Expanded(child: Text.rich(TextSpan(text: a, style: st(15, b: true, c: strong ? Colors.white : p.tx), children: [if (mid.isNotEmpty) TextSpan(text: '   $mid', style: st(14))]))),
          const SizedBox(width: 8),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 190), child: Text(b, textAlign: TextAlign.right, style: st(15, b: true, c: strong ? gold : p.tx))),
        ]),
      );

  Widget _ball(BallLine b, Pal p) => Container(
        decoration: BoxDecoration(color: b.dot.kind == 'w' ? p.outBg : p.card, border: Border.all(color: p.line, width: .5)),
        padding: EdgeInsets.fromLTRB(12, b.dot.kind.isEmpty ? 9 : 13, 14, b.dot.kind.isEmpty ? 9 : 13),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 44, child: Column(children: [DotView(b.dot), const SizedBox(height: 4), Text('${b.over}.${b.ball}', style: st(13, c: p.mu))])),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${b.head}${b.dot.kind == 'w' ? ', OUT' : b.dot.mark == '4' ? ', FOUR' : b.dot.mark == '6' ? ', SIX' : ''}', style: st(15.5, b: true)),
            if (!b.plain) const SizedBox(height: 2),
            if (!b.plain) Text(b.text, style: st(15.5, c: b.dot.kind == 'w' ? p.tx : p.mu, h: 1.35)),
          ])),
        ]),
      );
}

class BestPlayer extends StatelessWidget {
  final Person b;
  const BestPlayer(this.b, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Panel(onTap: () => openPlayer(context, b.id), child: Row(children: [
          Face(b.name, b.image, size: 54), const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Player of the match', style: st(13.5, c: Pal.of(context).mu)), Text(b.name, style: st(17.5, b: true)), if (b.did.isNotEmpty) Text(b.did, style: st(15))])),
          const Icon(Icons.star_rounded, color: gold, size: 30),
        ])),
      );
}

Widget bowling(BuildContext c, List<Bowl> l, [Map<int, String>? photos]) => Grid('Bowling', const [('O', 40), ('M', 28), ('R', 36), ('W', 30), ('Econ', 52)], strong: 3, [
      for (final b in l) GridLine(b.on ? '${b.name}\u00a0*' : b.name, [b.overs, '${b.maidens}', '${b.runs}', '${b.wickets}', b.economy], lead: photos == null ? null : Face(b.name, photos[b.id] ?? '', size: 30), onTap: () => openPlayer(c, b.id)),
    ]);

/* ---------- scorecard ---------- */
class Scorecard extends StatelessWidget {
  final FullMatch m;
  const Scorecard(this.m, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    Widget small(String k, String v) => Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: Text.rich(TextSpan(text: '$k  ', style: st(15, b: true), children: [TextSpan(text: v, style: st(15, c: p.mu))])));
    return PullList(id: 'card', children: [
      for (final i in m.innings.reversed) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
          child: Row(children: [
            Badge(m.side(i.team), size: 26), const SizedBox(width: 10),
            Expanded(child: Text('${m.side(i.team).name}${i.superOver ? ', super over' : m.innings.length > 2 && !m.innings.any((x) => x.superOver) ? ', innings ${i.no}' : ''}', style: st(19, b: true))),
            Text('(${i.overs})  ', style: st(14.5, c: p.mu)), Text(i.score, style: big(23, c: p.tx)),
          ]),
        ),
        Grid('Batter', const [('R', 34), ('B', 34), ('4s', 27), ('6s', 27), ('SR', 50)], [
          for (final b in i.bat) GridLine(b.name, ['${b.runs}', '${b.balls}', '${b.fours}', '${b.sixes}', b.rate], sub: b.how, lit: b.on, onTap: () => openPlayer(context, b.id)),
        ]),
        small('Extras', '${i.extras}${i.extraText.isEmpty ? '' : ' (${i.extraText})'}'),
        if (i.yet.isNotEmpty) small(i.closed.isEmpty ? 'Yet to bat' : 'Did not bat', i.yet.join(', ')),
        const SizedBox(height: 12),
        if (i.bowl.isNotEmpty) bowling(context, i.bowl),
        if (i.falls.isNotEmpty) ...[
          const SizedBox(height: 10),
          Grid('Fall of wickets', const [('Score', 70), ('Over', 54)], [for (final f in i.falls) GridLine(f.name, [f.score, f.over], bold: false)]),
          Stands(i),
        ],
        const SizedBox(height: 14),
      ],
    ]);
  }
}

/* ---------- overs ---------- */
class OversView extends StatelessWidget {
  final FullMatch m;
  const OversView(this.m, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final l = m.innings.where((i) => !i.superOver && i.byOver.isNotEmpty).toList();
    final two = l.length > 2 ? l.sublist(l.length - 2) : l;
    return PullList(id: 'overs', children: [
      if (two.isNotEmpty)
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Runs by over', style: st(17, b: true)),
          const SizedBox(height: 8),
          Wrap(spacing: 18, children: [for (var k = 0; k < two.length; k++) Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 16, height: 4, color: lineColor(p, k, two.length)), const SizedBox(width: 7), Text('${m.side(two[k].team).name} ${two[k].score}', style: st(14.5))])]),
          const SizedBox(height: 12),
          Semantics(label: [for (final i in two) '${m.side(i.team).name} ${i.runs} after ${i.overs} overs'].join('. '), child: SizedBox(height: 210, width: double.infinity, child: CustomPaint(painter: Worm(two, p, MediaQuery.textScalerOf(context).scale(12.5))))),
        ])),
      if (OverBars.fits(two)) Padding(padding: const EdgeInsets.only(top: 10), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Runs in each over', style: st(17, b: true)),
        Text('A dot is a wicket', style: st(13.5, c: p.mu)),
        const SizedBox(height: 8),
        Semantics(label: [for (final i in two) '${m.side(i.team).name}, best over ${i.byOver.map((o) => o.runs).reduce(math.max)} runs'].join('. '), child: SizedBox(height: 180, width: double.infinity, child: CustomPaint(painter: OverBars(two, p, MediaQuery.textScalerOf(context).scale(12.5))))),
      ]))),
      if ((m.chance?.line.length ?? 0) > 3) Padding(padding: const EdgeInsets.only(top: 10), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Chance of winning', style: st(17, b: true)),
        Text('${m.a.name} above the middle, ${m.b.name} below', style: st(13.5, c: p.mu)),
        const SizedBox(height: 8),
        Semantics(label: m.chance!.now == null ? 'The chance over by over' : 'Now ${m.a.name} ${m.chance!.now} percent, ${m.b.name} ${100 - m.chance!.now!} percent', child: SizedBox(height: 180, width: double.infinity, child: CustomPaint(painter: ChanceLine(m.chance!, p, MediaQuery.textScalerOf(context).scale(12.5))))),
        if (m.chance!.turn.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(m.chance!.turn, style: st(14.5))),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('An estimate from runs, wickets and balls left.', style: st(13.5, c: p.mu))),
      ]))),
      for (final i in l.reversed) ...[
        Head('${m.side(i.team).name}${l.length > 2 ? ', innings ${i.no}' : ''}, over by over'),
        for (final o in i.byOver.reversed) _over(p, i, o),
      ],
    ]);
  }

  Widget _over(Pal p, Innings i, OverLine o) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 62, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Over ${o.no}', style: st(14.5, b: true)), Text(count(o.runs, 'run'), style: st(13.5, c: p.mu))])),
            const SizedBox(width: 6),
            Expanded(child: Wrap(spacing: 5, runSpacing: 5, children: [for (final b in i.balls) if (b.over == o.no - 1) DotView(b.dot, size: 28)])),
            const SizedBox(width: 8),
            Text('${o.total}/${o.down}', style: big(18, c: p.tx)),
          ]),
        ),
      );
}

class Worm extends CustomPainter {
  final List<Innings> l;
  final Pal p;
  final double text;
  Worm(this.l, this.p, this.text);
  @override
  void paint(Canvas canvas, Size s) {
    var top = 10, overs = 1;
    for (final i in l) {
      top = math.max(top, math.max(i.runs, i.target));
      overs = math.max(overs, math.max(i.limit, (i.legal / 6).ceil()));
    }
    final step = [10, 20, 50, 100, 200].firstWhere((x) => top / x <= 5, orElse: () => 200);
    top = (top / step).ceil() * step;
    void label(String t, Offset at, {bool right = false}) {
      final tp = TextPainter(text: TextSpan(text: t, style: st(text, c: p.mu)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, right ? at - Offset(tp.width, tp.height / 2) : at - Offset(tp.width / 2, 0));
    }
    const left = 34.0;
    final w = s.width - left - 8, h = s.height - 26 - 8;
    double x(num o) => left + w * o / overs;
    double y(num r) => 8 + h - h * r / top;
    for (var r = 0; r <= top; r += step) {
      canvas.drawLine(Offset(left, y(r)), Offset(s.width, y(r)), Paint()..color = p.line);
      label('$r', Offset(left - 7, y(r)), right: true);
    }
    final os = math.max(1, (overs / 5).ceil());
    for (var o = 0; o <= overs; o += os) {
      label('$o', Offset(x(o), s.height - 18));
    }
    for (var k = 0; k < l.length; k++) {
      final i = l[k], c = lineColor(p, k, l.length);
      final path = Path()..moveTo(x(0), y(0));
      for (final o in i.byOver) {
        path.lineTo(x(o.no), y(o.total));
      }
      final end = Offset(x(i.legal / 6), y(i.runs));
      if (i.legal % 6 != 0) path.lineTo(end.dx, end.dy);
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round..color = c);
      var before = 0;
      for (final o in i.byOver) {
        if (o.wickets > 0) canvas.drawCircle(Offset(x(o.no), y(o.total)), 4.2, Paint()..color = c);
        before = o.total;
      }
      if (before != i.runs || k == l.length - 1) canvas.drawCircle(end, 5.5, Paint()..color = c);
    }
  }
  @override
  bool shouldRepaint(Worm old) => old.l != l || old.p != p;
}

/* ---------- squads, details, table ---------- */
class SquadsView extends StatelessWidget {
  final FullMatch m;
  const SquadsView(this.m, {super.key});
  @override
  Widget build(BuildContext context) => PullList(id: 'squads', children: [
        for (var n = 0; n < 2; n++) ...[
          Padding(padding: EdgeInsets.fromLTRB(4, n == 0 ? 6 : 20, 4, 10), child: Row(children: [Badge(m.side(n)), const SizedBox(width: 10), Expanded(child: Text(m.side(n).name, style: st(19, b: true)))])),
          if (m.squads[n].isEmpty) const Panel(child: Text('The squad has not been announced.')) else people(context, m.squads[n], (q) => [if (q.captain) 'Captain', if (q.keeper) 'Wicketkeeper'].join(', ')),
        ],
      ]);
}

Widget people(BuildContext context, List<Person> l, String Function(Person) sub) {
  final p = Pal.of(context);
  return Panel(padding: EdgeInsets.zero, child: Column(children: [
    for (final q in l)
      InkWell(onTap: q.id > 0 ? () => openPlayer(context, q.id) : null, child: Container(
        constraints: const BoxConstraints(minHeight: 50), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(border: identical(q, l.first) ? null : Border(top: BorderSide(color: p.line))),
        child: Row(children: [Face(q.name, q.image), const SizedBox(width: 12), Expanded(child: Text(q.name, style: st(16, b: true))), Text(sub(q), style: st(14, c: p.mu)), if (q.id > 0) Icon(Icons.chevron_right, size: 20, color: p.mu)]),
      )),
  ]));
}

/// The way to the comments of the fans: the site has them, and this opens them inside the app.
List<Widget> talk(BuildContext c, FullMatch m) => !app.config.value.comments || m.local || m.id == 0 ? const [] : [
      sheet([InkWell(onTap: () => openWeb(c, 'm/${m.code}/comments', 'Comments'), child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [Icon(Icons.chat_bubble_outline, color: Pal.of(c).dark ? gold : pine), const SizedBox(width: 12), Expanded(child: Text('Fan comments', style: st(16.5, b: true))), Icon(Icons.chevron_right, color: Pal.of(c).mu)])))]),
    ];

/// Keeps the score in the notification bar while other apps are open.
class PinButton extends StatelessWidget {
  final FullMatch m;
  const PinButton(this.m, {super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: Pin.code, builder: (c, code, _) {
        final on = code == m.code;
        return IconButton(tooltip: on ? 'Take the score out of the notification bar' : 'Keep the score in the notification bar', isSelected: on, icon: Icon(on ? Icons.push_pin : Icons.push_pin_outlined, color: on ? gold : Colors.white), onPressed: () async {
          final ok = await Pin.set(m.code, !on);
          if (c.mounted) tell(c, !ok ? 'Allow notifications for CricLoop in the settings of the phone first.' : on ? 'The score is out of the notification bar.' : 'The score stays in the notification bar until the match ends.');
        });
      });
}

List<Widget> facts(BuildContext context, FullMatch m) {
  final l = <(String, String, VoidCallback?)>[
    if (m.series != null) ('Series', m.series!.name, () => openSeries(context, m.series!.id)),
    if (m.title.isNotEmpty) ('Match', m.title, null),
    if (m.formatText.isNotEmpty) ('Format', m.formatText, null),
    ('Starts', starts(m.start), null),
    if (m.venue.isNotEmpty) ('Ground', m.venue, null),
    if (m.toss.isNotEmpty) ('Toss', m.toss, null),
    if (m.over && m.note.isNotEmpty) ('Result', m.note, null),
  ];
  return [if (m.innings.isEmpty) PickBox(m), factPanel(context, l), const SizedBox(height: 10), if (m.innings.isEmpty) ...[...talk(context, m), const AdPlace('side')], sheet([for (final t in [m.a, m.b]) if (t.id > 0) InkWell(onTap: () => openTeam(context, t.id), child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [Badge(t), const SizedBox(width: 12), Expanded(child: Text(t.name, style: st(16.5, b: true))), Icon(Icons.chevron_right, color: Pal.of(context).mu)])))])];
}

Widget factPanel(BuildContext context, List<(String, String, VoidCallback?)> l) {
  final p = Pal.of(context);
  return Panel(padding: EdgeInsets.zero, child: Column(children: [
    for (final (k, f) in l.indexed)
      InkWell(onTap: f.$3, child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), decoration: BoxDecoration(border: k == 0 ? null : Border(top: BorderSide(color: p.line))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 100, child: Text(f.$1, style: st(15, c: p.mu))), const SizedBox(width: 10), Expanded(child: Text(f.$2, style: st(15.5, b: true))), if (f.$3 != null) Icon(Icons.chevron_right, size: 20, color: p.mu)]),
      )),
  ]));
}

class SeriesTable extends StatelessWidget {
  final Match m;
  const SeriesTable(this.m, {super.key});
  @override
  Widget build(BuildContext context) => Load<SeriesData>(
        get: () => app.series(m.series!.id),
        every: (d) => Duration(seconds: d.live.isEmpty ? 120 : 30),
        show: (c, d, _) => PullList(id: 'table', children: [
          Padding(padding: const EdgeInsets.fromLTRB(4, 6, 0, 10), child: Text(d.series.name, style: st(19, b: true))),
          if (d.table.isEmpty) const Note('This series has no points table.') else ...tableView(c, d.table, mark: {m.a.id, m.b.id}),
          Center(child: Pill('Open the series', line: true, onTap: () => openSeries(c, d.series.id))),
        ]),
      );
}
