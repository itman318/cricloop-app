import 'dart:math' as math;
import 'package:flutter/material.dart' hide Badge;
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../when.dart';

/// Where a first innings is heading at the present pace. Empty when it is too early, or there is a target or no limit.
String onCourse(Innings i) => i.target > 0 || i.limit == 0 || i.superOver || i.closed.isNotEmpty || i.legal < 18 || i.legal >= i.limit * 6 || i.wickets >= 10 ? '' : '${(i.runs * i.limit * 6 / i.legal).round()}';

Color lineColor(Pal p, int k, int n) => k == n - 1 ? (p.dark ? gold : red) : (p.dark ? const Color(0xFF8FB5AA) : const Color(0xFF3F7568));

/// The runs of every over as bars, the two innings side by side, with a dot for each wicket.
class OverBars extends CustomPainter {
  final List<Innings> l;
  final Pal p;
  final double text;
  OverBars(this.l, this.p, this.text);
  static bool fits(List<Innings> l) => l.isNotEmpty && l.every((i) => i.byOver.length <= 50);
  @override
  void paint(Canvas canvas, Size s) {
    var top = 12, overs = 5;
    for (final i in l) {
      overs = math.max(overs, math.max(i.limit, i.byOver.length));
      for (final o in i.byOver) {
        top = math.max(top, o.runs);
      }
    }
    final step = top <= 12 ? 4 : top <= 24 ? 6 : 12;
    top = (top / step).ceil() * step;
    void label(String t, Offset at, {bool right = false}) {
      final tp = TextPainter(text: TextSpan(text: t, style: st(text, c: p.mu)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, right ? at - Offset(tp.width, tp.height / 2) : at - Offset(tp.width / 2, 0));
    }
    const left = 34.0, head = 14.0; // the head has room for the wickets of the highest over
    final w = s.width - left - 4, h = s.height - 26 - head;
    double y(num r) => head + h - h * r / top;
    for (var r = 0; r <= top; r += step) {
      canvas.drawLine(Offset(left, y(r)), Offset(s.width, y(r)), Paint()..color = p.line);
      label('$r', Offset(left - 7, y(r)), right: true);
    }
    final each = w / overs, one = math.min(11.0, each * .78 / l.length);
    final every = math.max(1, (overs / 5).ceil());
    for (var o = every; o <= overs; o += every) {
      label('$o', Offset(left + each * (o - .5), s.height - 18));
    }
    for (var k = 0; k < l.length; k++) {
      final c = Paint()..color = lineColor(p, k, l.length);
      for (final o in l[k].byOver) {
        final x = left + each * (o.no - .5) - one * l.length / 2 + one * k;
        final r = Rect.fromLTRB(x + .5, y(o.runs), x + one - .5, y(0));
        if (o.runs > 0) canvas.drawRRect(RRect.fromRectAndCorners(r, topLeft: const Radius.circular(2), topRight: const Radius.circular(2)), c);
        for (var n = 0; n < o.wickets; n++) {
          canvas.drawCircle(Offset(x + one / 2, y(o.runs) - 5 - 7.0 * n), math.min(3, one / 2), c);
        }
      }
    }
  }
  @override
  bool shouldRepaint(OverBars old) => old.l != l || old.p != p || old.text != text;
}

/// The runs between two wickets. The last one may still be on.
List<(int, bool)> stands(Innings i) {
  final out = <(int, bool)>[];
  var was = 0;
  for (final f in i.falls) {
    final r = int.tryParse(f.score.split('/').first);
    if (r == null || r < was) return const [];
    out.add((r - was, false));
    was = r;
  }
  if (i.wickets < 10 && i.runs >= was && i.falls.length == i.wickets && (i.runs > was || i.closed.isEmpty)) out.add((i.runs - was, true));
  return out;
}

String nth(int n) => '$n${n % 100 ~/ 10 == 1 ? 'th' : const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th'}';

class Stands extends StatelessWidget {
  final Innings i;
  const Stands(this.i, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = stands(i), p = Pal.of(context);
    if (l.length < 2) return const SizedBox.shrink();
    final best = math.max(1, l.map((x) => x.$1).reduce(math.max));
    final k = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Padding(padding: const EdgeInsets.only(top: 10), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Partnerships', style: st(17, b: true)),
      const SizedBox(height: 8),
      for (final (n, x) in l.indexed)
        Semantics(label: '${nth(n + 1)} wicket, ${count(x.$1, 'run')}${x.$2 ? ', not out' : ''}', excludeSemantics: true, child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
          SizedBox(width: 40 * k, child: Text(nth(n + 1), style: st(14.5, c: p.mu))),
          Expanded(child: LayoutBuilder(builder: (_, box) => Align(alignment: Alignment.centerLeft, child: Container(width: math.max(4, box.maxWidth * x.$1 / best), height: 14, decoration: BoxDecoration(color: x.$1 == best ? (p.dark ? gold : pine) : p.dark ? const Color(0xFF4A756C) : const Color(0xFF8FB0A6), borderRadius: BorderRadius.circular(4)))))),
          SizedBox(width: 48 * k, child: Text('${x.$1}${x.$2 ? '*' : ''}', textAlign: TextAlign.right, style: st(15.5, b: true))),
        ]))),
    ])));
  }
}

/// The best batter and the best bowler of both teams.
List<(Team, int, String, String)> stars(FullMatch m) {
  final out = <(Team, int, String, String)>[];
  final l = m.innings.where((i) => !i.superOver);
  for (var n = 0; n < 2; n++) {
    Bat? bat;
    Bowl? bowl;
    for (final i in l) {
      if (i.team == n) {
        for (final b in i.bat) {
          if (bat == null || b.runs > bat.runs || b.runs == bat.runs && b.balls < bat.balls) bat = b;
        }
      } else {
        for (final b in i.bowl) {
          if (bowl == null || b.wickets > bowl.wickets || b.wickets == bowl.wickets && b.runs < bowl.runs) bowl = b;
        }
      }
    }
    if (bat != null && bat.runs > 0) {
      // wickets of the same player go beside the runs
      Bowl? also;
      for (final i in l) {
        for (final b in i.bowl) {
          if (i.team != n && b.id > 0 && b.id == bat.id && b.wickets > (also?.wickets ?? 0)) also = b;
        }
      }
      out.add((m.side(n), bat.id, bat.name, ['${bat.runs} (${bat.balls})', if (also != null) '${also.wickets}/${also.runs}'].join(', ')));
    }
    if (bowl != null && bowl.wickets > 0 && (bowl.id == 0 || bowl.id != bat?.id)) out.add((m.side(n), bowl.id, bowl.name, '${bowl.wickets}/${bowl.runs} (${bowl.overs})'));
  }
  return out;
}

class Stars extends StatelessWidget {
  final FullMatch m;
  const Stars(this.m, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = stars(m), p = Pal.of(context);
    if (l.length < 2) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Head('Best of the match'),
      Panel(padding: EdgeInsets.zero, child: Column(children: [
        for (final (k, x) in l.indexed)
          InkWell(onTap: () => openPlayer(context, x.$2), child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9), decoration: BoxDecoration(border: k == 0 ? null : Border(top: BorderSide(color: p.line))),
            child: Row(children: [
              Face(x.$3, m.photos[x.$2] ?? '', size: 40), const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(x.$3, style: st(16, b: true)), Text(x.$1.name, style: st(13.5, c: p.mu))])),
              const SizedBox(width: 8),
              Text(x.$4, style: st(16, b: true)),
            ]),
          )),
      ])),
    ]);
  }
}

/// The last innings of a player as bars, the newest at the right. Only when every one of them is a batting score.
class Recent extends StatelessWidget {
  final List<Knock> l;
  const Recent(this.l, {super.key});
  static int? runs(Knock k) => int.tryParse(RegExp(r'^(\d+)\*? \(\d+\)$').firstMatch(k.score)?.group(1) ?? '');
  static bool fits(List<Knock> l) => l.length > 2 && l.every((k) => runs(k) != null);
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final now = l.take(10).toList().reversed.toList();
    final top = math.max(20, now.map((k) => runs(k)!).reduce(math.max));
    return Semantics(label: 'Runs in the last innings: ${now.map((k) => runs(k)).join(', ')}', excludeSemantics: true, child: Panel(child: SizedBox(height: 120, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final k in now) Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
        Text('${runs(k)}', maxLines: 1, textScaler: TextScaler.noScaling, style: st(13.5, b: true)),
        const SizedBox(height: 4),
        Container(height: math.max(3, 88 * runs(k)! / top), constraints: const BoxConstraints(maxWidth: 34), decoration: BoxDecoration(color: runs(k)! >= 50 ? gold : p.dark ? const Color(0xFF4A756C) : pine, borderRadius: const BorderRadius.vertical(top: Radius.circular(5)))),
      ]))),
    ]))));
  }
}
