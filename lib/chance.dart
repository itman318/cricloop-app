import 'dart:math' as math;
import 'package:flutter/material.dart' hide Badge;
import 'models.dart';
import 'theme.dart';

/// The chance of winning, as the site works it out after every over.
class Chance {
  /// The chance of the first team in percent. Null when the match is over.
  final int? now;
  /// Overs since the start of the match, the chance of the first team, and the innings.
  final List<(double, double, int)> line;
  final int full;
  final String turn;
  Chance(Json j)
      : now = j['p'] is num ? whole(j['p']) : null, full = whole(j['full']), turn = str(j['turn']),
        line = [for (final x in j['line'] is List ? j['line'] as List : const []) if (x is List && x.length > 2 && x[0] is num && x[1] is num) ((x[0] as num).toDouble(), (x[1] as num).toDouble(), whole(x[2]))];
}

/// Both chances under the score of a live match.
class ChanceBar extends StatelessWidget {
  final Match m;
  final int p;
  const ChanceBar(this.m, this.p, {super.key});
  /// On a small phone with large letters the tabs would leave the screen: there it stands only among the overs.
  static bool room(BuildContext c) => MediaQuery.sizeOf(c).height > 700 || MediaQuery.textScalerOf(c).scale(10) < 12;
  @override
  Widget build(BuildContext context) {
    Widget one(String n, int v, bool left) => Text.rich(TextSpan(style: st(15, c: Colors.white), children: left ? [TextSpan(text: '$n '), TextSpan(text: '$v%', style: st(17, b: true))] : [TextSpan(text: '$v%', style: st(17, b: true)), TextSpan(text: ' $n')]));
    return Semantics(label: 'Chance of winning: ${m.a.name} $p percent, ${m.b.name} ${100 - p} percent', excludeSemantics: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [one(m.a.short, p, true), Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: FittedBox(fit: BoxFit.scaleDown, child: Text('Chance of winning', style: st(13.5, c: mist))))), one(m.b.short, 100 - p, false)]),
      const SizedBox(height: 7),
      ClipRRect(borderRadius: BorderRadius.circular(4), child: SizedBox(height: 8, child: LayoutBuilder(builder: (_, box) => Stack(children: [
        const Positioned.fill(child: ColoredBox(color: Color(0xFFF4F1E8))),
        AnimatedContainer(duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 600), curve: Curves.easeOut, width: box.maxWidth * p / 100, decoration: const BoxDecoration(color: gold, border: Border(right: BorderSide(color: pine, width: 2)))),
      ])))),
    ]));
  }
}

/// How the chance moved: the first team above the middle, the second below.
class ChanceLine extends CustomPainter {
  final Chance c;
  final Pal p;
  final double text;
  ChanceLine(this.c, this.p, this.text);
  @override
  void paint(Canvas canvas, Size s) {
    if (c.line.length < 2) return;
    const left = 46.0;
    final w = s.width - left - 8, h = s.height - 26 - 8;
    final last = c.line.last, full = math.max(1.0, c.now == null ? last.$1 : math.max(last.$1, c.full.toDouble()));
    Offset at(double o, double v) => Offset(left + w * o / full, 8 + h * (1 - v / 100));
    void label(String t, Offset to, {bool right = false}) {
      final tp = TextPainter(text: TextSpan(text: t, style: st(text, c: p.mu)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, right ? to - Offset(tp.width, tp.height / 2) : to - Offset(tp.width / 2, 0));
    }
    for (final (v, t) in const [(100.0, '100%'), (50.0, '50%'), (0.0, '100%')]) {
      canvas.drawLine(Offset(left, at(0, v).dy), Offset(s.width, at(0, v).dy), Paint()..color = v == 50 ? p.mu : p.line);
      label(t, Offset(left - 7, at(0, v).dy), right: true);
    }
    var cut = 0.0; // where the second innings began
    for (final x in c.line) {
      if (x.$3 == 1) cut = x.$1;
    }
    if (c.line.any((x) => x.$3 > 1)) {
      for (var y = 8.0; y < 8 + h; y += 8) {
        canvas.drawLine(Offset(at(cut, 0).dx, y), Offset(at(cut, 0).dx, y + 4), Paint()..color = p.mu);
      }
    }
    final step = full > 60 ? 20 : full > 20 ? 10 : 5;
    for (var o = 0; o <= full; o += step) {
      label('$o', Offset(at(o.toDouble(), 0).dx, s.height - 18));
    }
    final path = Path()..moveTo(at(c.line.first.$1, c.line.first.$2).dx, at(c.line.first.$1, c.line.first.$2).dy);
    for (final x in c.line.skip(1)) {
      path.lineTo(at(x.$1, x.$2).dx, at(x.$1, x.$2).dy);
    }
    final color = p.dark ? gold : red;
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round..color = color);
    canvas.drawCircle(at(last.$1, last.$2), 5.5, Paint()..color = color);
  }
  @override
  bool shouldRepaint(ChanceLine old) => old.c != c || old.p != p || old.text != text;
}

/// One of the last matches of a player.
class Outing {
  final String code, against, name;
  final int? runs, wickets;
  final int given;
  final bool notOut;
  Outing(Json j) : code = str(j['code']), against = str(j['vs']), name = str(j['n']), runs = j['r'] is num ? whole(j['r']) : null, wickets = j['w'] is num ? whole(j['w']) : null, given = whole(j['c']), notOut = yes(j['no']);
}

/// The last innings of a player as bars, the newest at the right.
class FormBars extends CustomPainter {
  final List<Outing> l;
  final bool bat;
  final Pal p;
  final double text;
  FormBars(List<Outing> all, this.bat, this.p, this.text) : l = part(all, bat);
  static List<Outing> part(List<Outing> all, bool bat) => [for (final x in all) if ((bat ? x.runs : x.wickets) != null) x];
  static bool fits(List<Outing> all, bool bat) {
    final l = part(all, bat);
    return l.length > 1 && (bat || l.any((x) => x.wickets! > 0));
  }
  static String words(List<Outing> all, bool bat) => part(all, bat).map((x) => '${bat ? '${x.runs}${x.notOut ? ' not out' : ''}' : x.wickets} against ${x.against}').join(', ');
  @override
  void paint(Canvas canvas, Size s) {
    if (l.isEmpty) return;
    final top = l.fold(bat ? 20 : 3, (t, x) => math.max(t, bat ? x.runs! : x.wickets!));
    final line = text * 1.5, h = s.height - 2 * line, each = math.min(64.0, s.width / l.length), one = math.min(34.0, each * .62);
    void label(String t, Offset at, {bool b = false}) {
      final tp = TextPainter(text: TextSpan(text: t, style: st(b ? text + 1 : text, b: b, c: b ? p.tx : p.mu)), textDirection: TextDirection.ltr, maxLines: 1)..layout();
      if (!b && tp.width > each - 2) { // a long name in a narrow place: smaller, never over its neighbour
        canvas.save();
        canvas.translate(at.dx - (each - 2) / 2, at.dy);
        canvas.scale((each - 2) / tp.width);
        tp.paint(canvas, Offset.zero);
        canvas.restore();
      } else {
        tp.paint(canvas, at - Offset(tp.width / 2, 0));
      }
    }
    canvas.drawLine(Offset(0, s.height - line), Offset(s.width, s.height - line), Paint()..color = p.line);
    for (var i = 0; i < l.length; i++) {
      final v = bat ? l[i].runs! : l[i].wickets!, x = each * (i + .5), y = s.height - line - math.max(3.0, h * v / top);
      canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTRB(x - one / 2, y, x + one / 2, s.height - line), topLeft: const Radius.circular(4), topRight: const Radius.circular(4)), Paint()..color = i == l.length - 1 ? (p.dark ? gold : red) : (p.dark ? const Color(0xFF6E958A) : const Color(0xFF7E918B)));
      label('$v${bat && l[i].notOut ? '*' : ''}', Offset(x, y - line), b: true);
      label(l[i].against, Offset(x, s.height - line + 4));
    }
  }
  @override
  bool shouldRepaint(FormBars old) => old.l != l || old.p != p || old.text != text;
}

/// The bars with a line of words over them.
class FormPanel extends StatelessWidget {
  final String title;
  final List<Outing> l;
  final bool bat;
  const FormPanel(this.title, this.l, this.bat, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: st(15, c: p.mu)), const SizedBox(height: 6),
      Semantics(label: '$title: ${FormBars.words(l, bat)}', child: SizedBox(height: 150, width: double.infinity, child: CustomPaint(painter: FormBars(l, bat, p, MediaQuery.textScalerOf(context).scale(12.5))))),
    ]);
  }
}
