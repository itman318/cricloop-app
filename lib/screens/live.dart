import 'dart:math' as math;
import 'package:flutter/material.dart' hide Badge;
import '../app.dart';
import '../models.dart';
import '../theme.dart';
import '../moment.dart';
import '../widgets.dart';
import 'figures.dart';

/// The matches on now, each as wide as the screen. A swipe to the side brings the next one.
class LiveCards extends StatefulWidget {
  final List<Match> live;
  const LiveCards(this.live, {super.key});
  @override
  State<LiveCards> createState() => _LiveCardsState();
}

class _LiveCardsState extends State<LiveCards> {
  final at = ScrollController(keepScrollOffset: false);
  /// The site puts the match that changed last first. Here every match keeps its place, or the cards would trade places under the finger.
  final order = <String>[];
  /// The cards that have been open or next to an open one. Only these ask for the batters and the over.
  final met = <String>{};
  int page = 0;
  double wide = 0;

  @override
  void initState() {
    super.initState();
    at.addListener(moved);
    sort();
  }

  @override
  void didUpdateWidget(LiveCards old) {
    super.didUpdateWidget(old);
    final open = order.isEmpty ? '' : order[page];
    final was = page;
    sort();
    final i = order.indexOf(open);
    page = i < 0 ? math.max(0, math.min(page, order.length - 1)) : i;
    if (page != was) settle();
    meet();
  }

  @override
  void dispose() {
    at.dispose();
    super.dispose();
  }

  void sort() {
    final now = {for (final m in widget.live) m.code};
    order.removeWhere((c) => !now.contains(c));
    for (final m in widget.live) {
      if (!order.contains(m.code)) order.add(m.code);
    }
    meet();
  }

  void meet() {
    for (var i = math.max(0, page - 1); i <= page + 1 && i < order.length; i++) {
      met.add(order[i]);
    }
  }

  void moved() {
    if (wide <= 0 || order.isEmpty) return;
    final i = (at.offset / wide).round().clamp(0, order.length - 1);
    if (i != page) setState(() { page = i; meet(); });
  }

  /// A match ended before the open one, or the phone was turned: the open match stays open.
  void settle() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && at.hasClients) at.jumpTo(math.min(page * wide, at.position.maxScrollExtent));
      });

  @override
  Widget build(BuildContext context) {
    final by = {for (final m in widget.live) m.code: m};
    return LayoutBuilder(builder: (c, box) {
      if (wide != box.maxWidth) {
        if (wide > 0) settle();
        wide = box.maxWidth;
      }
      final side = math.max(12.0, (wide - 560) / 2);
      return Column(children: [
        SingleChildScrollView(
          controller: at, scrollDirection: Axis.horizontal, physics: const PageScrollPhysics(parent: ClampingScrollPhysics()),
          child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, code) in order.indexed)
              SizedBox(key: ValueKey(code), width: wide, child: Padding(padding: EdgeInsets.symmetric(horizontal: side), child: TickerMode(enabled: i == page, child: LiveCard(by[code]!, more: met.contains(code))))),
          ])),
        ),
        if (order.length > 1) Padding(padding: const EdgeInsets.only(top: 14), child: Semantics(
          label: 'Live match ${page + 1} of ${order.length}', excludeSemantics: true,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (order.length <= 10) for (var i = 0; i < order.length; i++) AnimatedContainer(
              duration: const Duration(milliseconds: 220), width: i == page ? 24 : 8, height: 8, margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(color: i == page ? gold : const Color(0xFF4F746B), borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(width: 10),
            Text('${page + 1} of ${order.length} live', style: st(14, b: true, c: mist)),
          ]),
        )),
      ]);
    });
  }
}

/// One live match, big: the score first, then the over and the players in the middle.
class LiveCard extends StatelessWidget {
  final Match m;
  /// Ask for the players and the over too.
  final bool more;
  const LiveCard(this.m, {super.key, this.more = true});
  @override
  Widget build(BuildContext context) => Semantics(container: true, button: true, child: Material(
        color: const Color(0xF20B2621), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF2F5F55))), clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: () => openMatch(context, m.code), child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: !more ? face(context, null) : Load<FullMatch>(
            tag: m.version, get: () => app.match(m.code), wait: face(context, null), without: face(context, null, room: false),
            every: (f) => f.live ? Duration(seconds: f.status == 'live' ? 8 : 20) : null, // over: the list of matches says so in a moment
            show: (c, f, _) => Moment(f, round: BorderRadius.circular(10), child: face(c, f)),
          ),
        )),
      ));

  /// With [room] the card already has its full height while the players are on their way.
  Widget face(BuildContext context, FullMatch? f, {bool room = true}) {
    final x = f != null && f.version >= m.version ? f : m; // whichever is newer
    final n = f?.now;
    final bat = n != null && identical(x, f) ? n.team : x.a.batting ? 0 : x.b.batting ? 1 : -1;
    final size = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text([if (x.series != null) x.series!.short, x.where].where((s) => s.isNotEmpty).join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: st(14.5, c: mist))),
        const SizedBox(width: 10), Tag(x),
      ]),
      const SizedBox(height: 16),
      if (bat < 0) ...[
        for (final t in [x.a, x.b]) other(t, t.score.isEmpty ? '' : t.score, big: true),
        const SizedBox(height: 10),
        Text(matchNote(x), style: st(18, b: true, c: gold)),
      ] else ...[
        ...score(x, bat, f, room),
        if (n != null || f == null && room) ...[
          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Divider(height: 1, color: Color(0xFF2F5F55))),
          SizedBox(height: 36, child: n == null ? null : Seam(n)),
          const SizedBox(height: 12),
          SizedBox(height: 120 * math.max(1, size), child: n == null ? null : Column(children: players(f!, n))),
        ],
      ],
    ]);
  }

  List<Widget> score(Match x, int bat, FullMatch? f, bool room) {
    final t = x.side(bat), o = x.side(1 - bat);
    final n = f?.now;
    final extra = n != null && n.superOver; // the site's scores are those of the match, the over in the middle is its own
    final i = extra ? f!.innings.last : null;
    Widget num(String k, String v) => Text.rich(TextSpan(text: '$k ', style: st(15, c: mist), children: [TextSpan(text: v, style: st(15, b: true, c: Colors.white))]));
    return [
      Row(children: [Badge(t, size: 46), const SizedBox(width: 13), Expanded(child: Text(extra ? '${t.name}, super over' : t.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: st(21, b: true, c: Colors.white, h: 1.15)))]),
      const SizedBox(height: 4),
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1, child: Pop(i?.score ?? (t.score.isEmpty ? '0/0' : t.score), big(80, c: Colors.white))))),
        const SizedBox(width: 14),
        if ((i?.overs ?? t.overs).isNotEmpty) Text('${i?.overs ?? t.overs} overs', style: st(17, c: mist)),
      ]),
      const SizedBox(height: 2),
      Text(matchNote(x), maxLines: 2, overflow: TextOverflow.ellipsis, style: st(18, b: true, c: gold)),
      const SizedBox(height: 14),
      other(o, o.score.isEmpty ? 'Yet to bat' : o.score),
      if (n != null || f == null && room) const SizedBox(height: 8),
      if (n != null || f == null && room) Wrap(spacing: 22, runSpacing: 4, children: [num('CRR', n == null || n.rate.isEmpty ? '–' : n.rate), if (n != null && n.need.isNotEmpty) num('RRR', n.need), if (n != null && f!.innings.isNotEmpty && onCourse(f.innings.last).isNotEmpty) num('On course for', onCourse(f.innings.last)) else if (n != null && n.stand.isNotEmpty) num('Partnership', n.stand)]),
    ];
  }

  Widget other(Team t, String says, {bool big = false}) => Padding(padding: EdgeInsets.symmetric(vertical: big ? 6 : 0), child: Row(children: [
        Badge(t, size: big ? 46 : 30), SizedBox(width: big ? 13 : 11),
        Expanded(child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: st(big ? 20 : 17, b: true, c: Colors.white))),
        const SizedBox(width: 8),
        Text(says, style: t.score.isEmpty ? st(15, c: mist) : bigger(big ? 32 : 24)),
      ]));

  static TextStyle bigger(double s) => big(s, c: Colors.white);

  /// The two batters and the bowler, with their photos where the site has them.
  List<Widget> players(FullMatch f, LiveNow n) {
    Widget row(int id, String name, bool on, String strong, String soft) => Expanded(child: Row(children: [
          Face(name, f.photos[id] ?? '', size: 32, onPine: true), const SizedBox(width: 11),
          Expanded(child: Text(on ? '$name *' : name, maxLines: 1, overflow: TextOverflow.ellipsis, style: st(16, b: on, c: Colors.white))),
          const SizedBox(width: 8),
          Text.rich(TextSpan(text: strong, style: st(17, b: true, c: Colors.white), children: [TextSpan(text: ' $soft', style: st(14, c: mist))])),
        ]));
    final b = [for (final x in n.bowl) if (x.on) x, for (final x in n.bowl) if (!x.on) x];
    return [
      for (final x in n.bat.take(2)) row(x.id, x.name, x.on, '${x.runs}', '(${x.balls})'),
      for (final x in b.take(1)) row(x.id, x.name, false, '${x.wickets}/${x.runs}', '(${x.overs})'),
    ];
  }
}
