import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart' hide Badge;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'app.dart';
import 'models.dart';
import 'reminders.dart';
import 'theme.dart';
import 'when.dart';

/* ---------- loading ---------- */

/// Loads something, shows it, and loads it again while the screen is in front.
class Load<T> extends StatefulWidget {
  final Future<T> Function() get;
  final Widget Function(BuildContext c, T data, Future<void> Function() again) show;
  final Duration? Function(T data)? every;
  final String goneText;
  /// When this changes the data is asked for again, and the old data stays until the new is here.
  final Object? tag;
  /// Shown before the first answer, instead of the grey shapes.
  final Widget? wait;
  /// For a part of a page: shown when there is no answer, instead of words about the connection.
  final Widget? without;
  const Load({super.key, required this.get, required this.show, this.every, this.tag, this.wait, this.without, this.goneText = 'This is no longer on the site.'});
  @override
  State<Load<T>> createState() => _LoadState<T>();
}

class _LoadState<T> extends State<Load<T>> {
  T? data;
  Object? error;
  Timer? timer;
  bool busy = false, twice = false, away = false, due = false;
  late final AppLifecycleListener life;

  @override
  void initState() {
    super.initState();
    life = AppLifecycleListener(onResume: () { away = false; again(); }, onPause: () { away = true; timer?.cancel(); });
    again();
  }

  /// Back in front after its time had passed: ask at once.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (due && front) again();
  }

  @override
  void didUpdateWidget(Load<T> old) {
    super.didUpdateWidget(old);
    if (old.tag != widget.tag) again();
  }

  @override
  void dispose() {
    timer?.cancel();
    life.dispose();
    super.dispose();
  }

  bool get front => TickerMode.of(context) && (ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> again() async {
    if (busy) {
      twice = true; // asked for something new while the old answer was on its way
      return;
    }
    busy = true;
    due = false;
    timer?.cancel();
    try {
      final d = await widget.get();
      if (mounted) setState(() { data = d; error = null; });
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      busy = false;
      if (mounted) {
        if (twice) {
          twice = false;
          again();
        } else {
          plan();
        }
      }
    }
  }

  void plan() {
    if (away) return; // the answer came after the app was closed: the next question waits until it is open again
    final d = data;
    var wait = d == null ? const Duration(seconds: 10) : widget.every?.call(d);
    // without a connection old scores are on the screen: look again soon, whatever the screen is
    if (app.offline.value && (wait == null || wait > const Duration(seconds: 10))) wait = const Duration(seconds: 10);
    if (wait == null || error is Gone) return;
    timer = Timer(wait, () {
      if (!mounted) return;
      if (front) {
        again();
      } else {
        due = true;
        plan();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d != null) return InFrame(false, child: Builder(builder: (c) => widget.show(c, d, again)));
    if (error == null) return widget.wait ?? const Skeleton();
    if (widget.without != null) return widget.without!;
    final gone = error is Gone;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(gone ? 'Not here any more' : 'No connection', style: big(26), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(gone ? widget.goneText : 'Check your internet. The scores come back by themselves.', style: st(16, c: Pal.of(context).mu), textAlign: TextAlign.center),
          if (!gone) ...[const SizedBox(height: 20), Pill('Try again', onTap: () { setState(() => error = null); again(); })],
        ]),
      ),
    );
  }
}

/// Whether the pine bar of [Framed] stands above: a screen that is still loading starts under it.
class InFrame extends InheritedWidget {
  final bool on;
  const InFrame(this.on, {super.key, required super.child});
  static bool of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<InFrame>()?.on ?? false;
  @override
  bool updateShouldNotify(InFrame old) => old.on != on;
}

/// The shape of the screen while its first answer is on the way.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key});
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final light = AnimationController(vsync: this, duration: const Duration(milliseconds: 850));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      light.stop();
    } else if (!light.isAnimating) {
      light.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    Widget bar(double w, double h, [double r = 6]) => Container(width: w, height: h, decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(r)));
    Widget side(double w) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [bar(30, 30, 9), const SizedBox(width: 12), bar(w, 14), const Spacer(), bar(46, 14)]));
    final top = InFrame.of(context) ? 68 + MediaQuery.paddingOf(context).top : 12.0;
    Widget card(int i) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Container(
          padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(12)),
          child: FadeTransition(opacity: Tween(begin: 1.0, end: .45).animate(CurvedAnimation(parent: light, curve: Curves.easeInOut)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [bar(170, 11), const SizedBox(height: 8), side(i.isEven ? 140 : 110), side(i.isEven ? 105 : 150), const SizedBox(height: 6), bar(125, 11)])),
        ));
    return Semantics(label: 'Loading', child: ExcludeSemantics(child: LayoutBuilder(builder: (c, box) => box.hasBoundedHeight
        ? ListView(physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.fromLTRB(edge(context), top, edge(context), 0), children: [for (var i = 0; i < 6; i++) card(i)])
        : Padding(padding: const EdgeInsets.only(top: 12), child: Column(children: [card(0), card(1)]))))); // inside a page that scrolls by itself
  }
}

/// Counts down to the start of a match. Nothing when it is more than two days away.
class Countdown extends StatefulWidget {
  final DateTime? to;
  final TextStyle style;
  final String before;
  const Countdown(this.to, this.style, {super.key, this.before = 'in '});
  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  late final Timer tick = Timer.periodic(const Duration(seconds: 15), (_) => setState(() {}));
  @override
  void initState() {
    super.initState();
    tick;
  }

  @override
  void dispose() {
    tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = until(widget.to);
    return s.isEmpty ? const SizedBox.shrink() : Text('${widget.before}$s', style: widget.style);
  }
}

/// Where the picture of the ground goes: to the right, and larger than the part that shows.
class _Rope extends SingleChildLayoutDelegate {
  static Size of(Size s) {
    final rx = math.max(s.width * .62, 270.0);
    return Size(rx * 2, rx * 1.08);
  }

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints.tight(of(c.biggest));
  @override
  Offset getPositionForChild(Size s, Size child) => Offset(math.max(s.width * .78, s.width - 210) - child.width / 2, (s.height - child.height) / 2);
  @override
  bool shouldRelayout(_Rope old) => false;
}

/// The ground from above, as one ready picture. Drawing its lines again for every frame of a scroll was too much for weak phones.
const groundPicture = AssetImage('assets/img/ground.webp');

/// A green part of a screen, with the ground behind it.
class Ground extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const Ground({super.key, required this.child, required this.padding});
  @override
  Widget build(BuildContext context) => ColoredBox(
        color: pine,
        child: Stack(children: [
          Positioned.fill(child: ClipRect(child: CustomSingleChildLayout(delegate: _Rope(), child: const Image(image: groundPicture, fit: BoxFit.fill, filterQuality: FilterQuality.medium, excludeFromSemantics: true, gaplessPlayback: true)))),
          Container(width: double.infinity, padding: padding, child: child),
        ]),
      );
}

/// The two rows of stitches of a ball.
class StitchPainter extends CustomPainter {
  const StitchPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = Colors.white.withValues(alpha: .6)..strokeWidth = 2..strokeCap = StrokeCap.round;
    for (var x = 4.0; x < s.width; x += 12) {
      canvas.drawLine(Offset(x, 5), Offset(x + 7, 12), p);
      canvas.drawLine(Offset(x, s.height - 5), Offset(x + 7, s.height - 12), p);
    }
    canvas.drawLine(Offset(0, s.height / 2), Offset(s.width, s.height / 2), Paint()..color = Colors.white.withValues(alpha: .3)..strokeWidth = 1.4);
  }
  @override
  bool shouldRepaint(StitchPainter old) => false;
}

/// A score that lights up for a moment when it changes.
class Pop extends StatefulWidget {
  final String text;
  final TextStyle style;
  const Pop(this.text, this.style, {super.key});
  @override
  State<Pop> createState() => _PopState();
}

class _PopState extends State<Pop> with SingleTickerProviderStateMixin {
  late final AnimationController glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400), value: 1);
  @override
  void didUpdateWidget(Pop old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) glow.forward(from: 0);
  }

  @override
  void dispose() {
    glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: glow, builder: (_, _) => Text(widget.text, style: widget.style.copyWith(color: Color.lerp(gold, widget.style.color, Curves.easeIn.transform(glow.value)))));
}

/// How far a chase has come: runs filled in, and a mark where an even pace would be.
class Chase extends StatelessWidget {
  final Innings i;
  const Chase(this.i, {super.key});
  static bool fits(Innings i) => i.target > 0 && i.limit > 0;
  @override
  Widget build(BuildContext context) {
    final all = i.limit * 6;
    Widget key(double w, double h, Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [Container(width: w, height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))), const SizedBox(width: 7), Text(t, style: st(14, c: mist))]);
    return Semantics(
      label: '${i.runs} of ${i.target} runs from ${i.legal} of $all balls', excludeSemantics: true,
      child: Column(children: [
        SizedBox(height: 18, width: double.infinity, child: CustomPaint(painter: _ChasePainter((i.runs / i.target).clamp(0.0, 1.0), (i.legal / all).clamp(0.0, 1.0)))),
        const SizedBox(height: 5),
        SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [key(12, 4, gold, '${i.runs} of ${i.target} runs'), key(3, 13, Colors.white, '${i.legal} of $all balls')])),
      ]),
    );
  }
}

class _ChasePainter extends CustomPainter {
  final double runs, balls;
  _ChasePainter(this.runs, this.balls);
  @override
  void paint(Canvas canvas, Size s) {
    const r = Radius.circular(5);
    final y = s.height / 2;
    canvas.drawRRect(RRect.fromLTRBR(0, y - 5, s.width, y + 5, r), Paint()..color = const Color(0xFF24524A));
    if (runs > 0) canvas.drawRRect(RRect.fromLTRBR(0, y - 5, math.max(10, s.width * runs), y + 5, r), Paint()..color = gold);
    final x = (s.width * balls).clamp(2.0, s.width - 2);
    canvas.drawRRect(RRect.fromLTRBR(x - 3.5, 0, x + 3.5, s.height, r), Paint()..color = pine);
    canvas.drawRRect(RRect.fromLTRBR(x - 1.5, 0, x + 1.5, s.height, r), Paint()..color = Colors.white);
  }
  @override
  bool shouldRepaint(_ChasePainter old) => old.runs != runs || old.balls != balls;
}

/// A few numbers in a row, for the top of a team or a player.
class Numbers extends StatelessWidget {
  final List<(String, Widget)> list;
  const Numbers(this.list, {super.key});
  static Widget text(String s) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(s, style: big(27, c: Colors.white)));
  static Widget dots(List<String> l) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Row(children: [
        for (final r in l) Container(width: 25, height: 25, margin: const EdgeInsets.only(right: 5), alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: r == 'W' ? gold : r == 'L' ? Colors.transparent : Colors.white, border: r == 'L' ? Border.all(color: const Color(0xFF7FA399), width: 1.6) : null), child: Text(r, textScaler: TextScaler.noScaling, style: st(12, b: true, c: r == 'L' ? Colors.white : ink))),
      ]));
  @override
  Widget build(BuildContext context) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, x) in list.indexed)
          Expanded(
            flex: i == list.length - 1 && list.length > 3 ? 14 : 10,
            child: Container(
              padding: EdgeInsets.only(left: i == 0 ? 0 : 12, right: 6), decoration: i == 0 ? null : const BoxDecoration(border: Border(left: BorderSide(color: Color(0xFF2F5F55)))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(x.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: st(13.5, c: mist)), const SizedBox(height: 2), SizedBox(height: 36, child: Align(alignment: Alignment.centerLeft, child: x.$2))]),
            ),
          ),
      ]));
}

/* ---------- brand ---------- */
class MarkPainter extends CustomPainter {
  const MarkPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / 85;
    canvas.scale(s);
    canvas.translate(-10, -4.8);
    final r = Rect.fromCircle(center: const Offset(49.9994, 49.9983), radius: 33);
    canvas.drawArc(r, 0.6634, 4.5376, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 19..color = Colors.white);
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 9..color = pine;
    for (var a = 0.0; a < 4.2240; a += 8.5 / 33) {
      canvas.drawArc(r, 0.8200 + a, math.min(2.4 / 33, 4.2240 - a), false, p);
    }
    canvas.drawCircle(const Offset(82.15, 42.58), 12.5, Paint()..color = ball);
  }
  @override
  bool shouldRepaint(MarkPainter old) => false;
}

class Logo extends StatelessWidget {
  const Logo({super.key});
  @override
  Widget build(BuildContext context) => Semantics(label: 'CricLoop', excludeSemantics: true, child: Row(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(width: 29, height: 28, child: CustomPaint(painter: MarkPainter())),
        const SizedBox(width: 8),
        Text('CricLoop', style: big(23, c: Colors.white)),
      ]));
}

/* ---------- small pieces ---------- */
class Pill extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final bool goldy, line, onPine;
  final IconData? icon;
  const Pill(this.text, {super.key, this.onTap, this.goldy = false, this.line = false, this.onPine = false, this.icon});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final fg = onPine ? Colors.white : goldy ? ink : line ? p.tx : p.dark ? ink : Colors.white;
    return Semantics(container: true, button: true, child: Material(
      color: onPine ? field : goldy ? gold : line ? Colors.transparent : p.dark ? gold : pine,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: line ? BorderSide(color: p.mu.withValues(alpha: .6)) : BorderSide.none),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10), child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        if (icon != null) ...[Icon(icon, size: 20, color: fg), const SizedBox(width: 8)],
        Flexible(child: Text(text, style: st(16, b: true, c: fg), textAlign: TextAlign.center)),
      ])))),
    ));
  }
}

/// One of a few words to choose from.
class WordChip extends StatelessWidget {
  final String text;
  final bool on;
  final VoidCallback onTap;
  const WordChip(this.text, this.on, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Semantics(selected: on, button: true, child: Material(
      color: on ? (p.dark ? gold : pine) : p.card, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: on ? Colors.transparent : p.line)), clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11), child: Center(widthFactor: 1, heightFactor: 1, child: Text(text, style: st(15, b: true, c: on ? (p.dark ? ink : Colors.white) : p.tx))))),
    ));
  }
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap});
  @override
  Widget build(BuildContext context) => Semantics(container: true, child: Material(
        color: Pal.of(context).card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Pal.of(context).line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: SizedBox(width: double.infinity, child: child))),
      ));
}

class Head extends StatelessWidget {
  final String text, more;
  final VoidCallback? onMore;
  const Head(this.text, {super.key, this.more = '', this.onMore});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 0, 8),
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(text, style: st(20, b: true)))),
          if (onMore != null) TextButton(onPressed: onMore, child: Text(more, style: st(15, b: true, c: Pal.of(context).dark ? gold : pine))),
        ]),
      );
}

class Note extends StatelessWidget {
  final String text;
  const Note(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12), child: Text(text, textAlign: TextAlign.center, style: st(16, c: Pal.of(context).mu)));
}

/// A shield in two shades of the team's colour. Two plain shapes: a gradient with a hard edge costs a texture for every crest.
class _Crest extends Decoration {
  final Color left, right, rim;
  final double line;
  const _Crest(this.left, this.right, this.rim, this.line);
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _CrestPainter(this);
  @override
  bool operator ==(Object other) => other is _Crest && other.left == left && other.right == right && other.rim == rim && other.line == line;
  @override
  int get hashCode => Object.hash(left, right, rim, line);
}

class _CrestPainter extends BoxPainter {
  final _Crest d;
  _CrestPainter(this.d);
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final s = configuration.size!, w = s.width, h = s.height;
    final top = Radius.circular(w * .18), low = Radius.elliptical(w * .5, h * .38);
    final shield = RRect.fromRectAndCorners(offset & s, topLeft: top, topRight: top, bottomLeft: low, bottomRight: low);
    final lean = h * h / (4 * w), c = offset.dx + w / 2, y = offset.dy;
    final half = Path()..addPolygon([Offset(c + lean, y), Offset(offset.dx + w + 1, y), Offset(offset.dx + w + 1, y + h), Offset(c - lean, y + h)], true);
    canvas.drawRRect(shield, Paint()..color = d.left);
    canvas.drawPath(Path.combine(PathOperation.intersect, Path()..addRRect(shield), half), Paint()..color = d.right);
    canvas.drawRRect(shield.deflate(d.line / 2), Paint()..color = d.rim..style = PaintingStyle.stroke..strokeWidth = d.line);
  }
}

/// A team's crest: a shield in its colour, or its own logo.
class Badge extends StatelessWidget {
  final Team t;
  final double size;
  final bool bare;
  const Badge(this.t, {super.key, this.size = 30, this.bare = false});
  @override
  Widget build(BuildContext context) {
    final c = Color(t.color), light = c.computeLuminance() > .22, h = size * 1.1;
    final letters = Container(
      width: size, height: h, alignment: const Alignment(0, -.25), padding: EdgeInsets.symmetric(horizontal: size * .1),
      decoration: _Crest(c, Color.lerp(c, Colors.black, light ? .1 : .2)!, light ? Colors.black26 : Colors.white38, size > 40 ? 2 : 1.2),
      child: bare ? null : FittedBox(fit: BoxFit.scaleDown, child: Text(t.short, textScaler: TextScaler.noScaling, style: st(size * .34, b: true, c: light ? ink : Colors.white))),
    );
    return ExcludeSemantics(
      child: t.logo.isEmpty ? letters : ClipRRect(borderRadius: BorderRadius.circular(size * .2), child: Image.network(app.at(t.logo), width: size, height: size, fit: BoxFit.contain, errorBuilder: (_, _, _) => letters,
        frameBuilder: (_, w, frame, now) => frame == null && !now ? letters : Container(width: size, height: size, color: Colors.white, padding: EdgeInsets.all(size * .09), child: w))),
    );
  }
}

/// A player's photo, or the first letters of the name.
class Face extends StatelessWidget {
  final String name, image;
  final double size;
  final bool onPine, round;
  const Face(this.name, this.image, {super.key, this.size = 38, this.onPine = false, this.round = false});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final w = name.split(' ').where((x) => x.isNotEmpty).toList();
    final letters = Container(
      width: size, height: size, alignment: Alignment.center, color: onPine ? field : p.soft,
      child: Text([if (w.isNotEmpty) w.first.characters.first, if (w.length > 1) w.last.characters.first].join().toUpperCase(), textScaler: TextScaler.noScaling, style: st(size * .34, b: true, c: onPine ? Colors.white : p.tx)),
    );
    return ExcludeSemantics(child: ClipRRect(
      borderRadius: BorderRadius.circular(size > 60 && !round ? size * .24 : size / 2),
      child: image.isEmpty ? letters : Image.network(app.at(image), width: size, height: size, fit: BoxFit.cover, alignment: Alignment.topCenter, errorBuilder: (_, _, _) => letters,
        frameBuilder: (_, w, frame, now) => frame == null && !now ? letters : ColoredBox(color: onPine ? field : p.soft, child: w)),
    ));
  }
}

/// The last results of a team, oldest first.
class Form5 extends StatelessWidget {
  final List<String> l;
  const Form5(this.l, {super.key});
  @override
  Widget build(BuildContext context) => l.isEmpty ? const SizedBox.shrink() : Semantics(
        label: 'Last results: ${l.map((x) => const {'W': 'won', 'L': 'lost', 'T': 'tied'}[x] ?? 'no result').join(', ')}', excludeSemantics: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final x in l) Container(width: 21, height: 21, margin: const EdgeInsets.symmetric(horizontal: 2), alignment: Alignment.center, decoration: BoxDecoration(color: x == 'W' ? const Color(0xFF5FC59A) : x == 'L' ? red : const Color(0xFF4A756C), borderRadius: BorderRadius.circular(6)), child: Text(x, textScaler: TextScaler.noScaling, style: st(12, b: true, c: x == 'W' ? ink : Colors.white))),
        ]),
      );
}

class Tag extends StatelessWidget {
  final Match m;
  const Tag(this.m, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final (text, bg, fg) = m.status == 'live' ? ('Live', red, Colors.white) : m.status == 'break' ? ('Break', gold, ink) : (m.over ? 'Result' : 'Upcoming', p.soft, p.tx);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(5)), child: Row(mainAxisSize: MainAxisSize.min, children: [if (m.status == 'live') Container(width: 7, height: 7, margin: const EdgeInsets.only(right: 6), decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white)), Text(text, style: st(12.5, b: true, c: fg))]));
  }
}

/// One ball, as a dot with its mark.
class DotView extends StatelessWidget {
  final Dot? dot;
  final double size;
  final bool onPine;
  const DotView(this.dot, {super.key, this.size = 34, this.onPine = false});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final d = dot;
    if (d == null) return Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: onPine ? pine : p.bg, border: Border.all(color: onPine ? const Color(0xFF4F746B) : p.line, width: 1.6)));
    final w = d.kind == 'w', g = d.kind == 'g';
    return Container(
      width: size, height: size, alignment: Alignment.center, padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(shape: BoxShape.circle, color: w ? red : g ? gold : onPine ? Colors.white : p.soft),
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(d.mark, style: st(d.mark.length > 1 ? size * .36 : size * .44, b: true, c: w ? Colors.white : g || onPine ? ink : p.tx))),
    );
  }
}

/// The over so far, joined like the seam of a ball.
class Seam extends StatelessWidget {
  final LiveNow now;
  const Seam(this.now, {super.key});
  @override
  Widget build(BuildContext context) {
    final dots = <Dot?>[...now.seam, for (var i = 0; i < now.left; i++) null];
    return Semantics(
      label: '${now.last ? 'Last over' : 'This over'}: ${now.seam.map((d) => d.mark).join(', ')}',
      excludeSemantics: true,
      child: LayoutBuilder(builder: (c, box) {
        final size = math.min(36.0, (box.maxWidth - (dots.length - 1) * 8) / math.max(6, dots.length));
        return SizedBox(height: size, child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: CustomPaint(painter: _Thread())),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (final d in dots) DotView(d, size: size, onPine: true)]),
        ]));
      }),
    );
  }
}

class _Thread extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0xFF4F746B)..strokeWidth = 1.6;
    for (var x = 6.0; x < s.width - 6; x += 8) {
      canvas.drawLine(Offset(x, s.height / 2), Offset(math.min(x + 4.5, s.width), s.height / 2), p);
    }
  }
  @override
  bool shouldRepaint(_Thread old) => false;
}

/* ---------- matches ---------- */
String matchNote(Match m) => m.upcoming ? starts(m.start) : m.note.isNotEmpty ? m.note : m.over ? 'Finished' : 'In progress';

class _Side extends StatelessWidget {
  final Team t;
  final bool card;
  const _Side(this.t, {this.card = false});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = card ? (t.lost ? mist : Colors.white) : (t.lost ? p.mu : p.tx);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: LayoutBuilder(builder: (_, box) {
        // a small phone or large words: the name matters more than the overs
        final room = box.maxWidth / (MediaQuery.textScalerOf(context).scale(14) / 14);
        final tight = room < 290, tiny = room < 250 && t.score.length > 6;
        return Row(children: [
        Badge(t, size: 28),
        const SizedBox(width: 11),
        Expanded(child: Text(tiny ? t.short : t.name, semanticsLabel: t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: st(16.5, b: !t.lost, c: c))),
        if (t.score.isNotEmpty) ...[
          const SizedBox(width: 8),
          if (t.overs.isNotEmpty && !tight) Padding(padding: const EdgeInsets.only(right: 8), child: Text('(${t.overs})', style: st(13.5, c: card ? mist : p.mu))),
          Text(t.score, style: big(card ? 23 : 21, c: c)),
        ],
        ]);
      }),
    );
  }
}

/// A match in a list, or with [card] on the ground at the top of the home screen.
class MatchTile extends StatelessWidget {
  final Match m;
  final bool card, withSeries;
  const MatchTile(this.m, {super.key, this.card = false, this.withSeries = true});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final where = [if (withSeries && m.series != null) m.series!.short, m.where].where((s) => s.isNotEmpty).join(', ');
    final body = InkWell(
      onTap: () => openMatch(context, m.code),
      child: Padding(
        padding: EdgeInsets.fromLTRB(card ? 16 : 14, 13, card ? 16 : 14, 13),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: Text(where.isEmpty ? 'Local match' : where, maxLines: 1, overflow: TextOverflow.ellipsis, style: st(13.5, c: card ? mist : p.mu))),
            if (m.live || card) ...[const SizedBox(width: 8), Tag(m)],
          ]),
          const SizedBox(height: 7),
          _Side(m.a, card: card),
          _Side(m.b, card: card),
          const SizedBox(height: 7),
          Row(children: [
            Flexible(child: Text(matchNote(m), maxLines: card ? 1 : 2, overflow: TextOverflow.ellipsis, style: st(14.5, b: m.live, c: card ? (m.live ? gold : mist) : m.live ? p.hot : p.mu))),
            if (m.upcoming) Padding(padding: const EdgeInsets.only(left: 8), child: Countdown(m.start, st(14.5, b: true, c: card ? gold : p.hot))),
          ]),
        ]),
      ),
    );
    return Semantics(container: true, button: true, child: card
        ? Material(color: const Color(0xF20B2621), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFF2F5F55))), clipBehavior: Clip.antiAlias, child: body)
        : body);
  }
}

/// Rows on one sheet, with a line between them.
Widget sheet(List<Widget> rows) => rows.isEmpty ? const SizedBox() : Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Builder(builder: (c) => Panel(padding: EdgeInsets.zero, child: Column(children: [
        for (final (i, w) in rows.indexed) DecoratedBox(position: DecorationPosition.foreground, decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: Pal.of(c).line))), child: w),
      ]))),
    );

List<Widget> matchList(List<Match> l, {bool withSeries = true}) => l.isEmpty ? const [] : [sheet([for (final m in l) MatchTile(m, withSeries: withSeries)])];

/* ---------- tables ---------- */
class Grid extends StatelessWidget {
  final String first;
  final List<(String, double)> heads;
  final List<GridLine> rows;
  final int strong;
  const Grid(this.first, this.heads, this.rows, {super.key, this.strong = 0});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final k = MediaQuery.textScalerOf(context).scale(14) / 14;
    Widget cell(String s, double w, TextStyle t) => SizedBox(width: w * k, child: Text(s, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, textAlign: TextAlign.right, style: t));
    // large text on a small phone: the name gets its own line and the numbers go under it
    final under = MediaQuery.sizeOf(context).width - 52 - heads.fold(0.0, (s, h) => s + h.$2 * k) < 92;
    Widget line(Widget name, List<Widget> cells) => under
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [name, const SizedBox(height: 2), Row(mainAxisAlignment: MainAxisAlignment.end, children: cells)])
        : Row(children: [Expanded(child: name), ...cells]);
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(children: [
        Container(color: p.head, padding: const EdgeInsets.fromLTRB(14, 10, 14, 9), child: line(Text(first, style: st(13, c: p.mu)), [for (final h in heads) cell(h.$1, h.$2, st(13, c: p.mu))])),
        for (final r in rows)
          InkWell(
            onTap: r.onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line)), color: r.lit ? p.soft.withValues(alpha: .35) : null),
              child: line(
                Row(children: [
                  if (r.lead != null) Padding(padding: const EdgeInsets.only(right: 10), child: r.lead),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(r.name, style: st(15.5, b: r.bold)),
                    if (r.sub.isNotEmpty) Text(r.sub, style: st(13, c: p.mu)),
                  ])),
                ]),
                [for (var i = 0; i < heads.length && i < r.cells.length; i++) cell(r.cells[i], heads[i].$2, st(15, b: i == strong))],
              ),
            ),
          ),
      ]),
    );
  }
}

class GridLine {
  final String name, sub;
  final List<String> cells;
  final VoidCallback? onTap;
  final bool lit, bold;
  final Widget? lead;
  const GridLine(this.name, this.cells, {this.lead, this.sub = '', this.onTap, this.lit = false, this.bold = true});
}

List<Widget> tableView(BuildContext c, List<Group> groups, {Set<int> mark = const {}}) => [
      for (final g in groups)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Grid(g.name.isEmpty ? 'Team' : g.name, const [('M', 28), ('W', 28), ('L', 28), ('NRR', 56), ('Pts', 36)], strong: 4, [
          for (final (i, r) in g.rows.indexed) GridLine(r.team.name, lead: Row(mainAxisSize: MainAxisSize.min, children: [SizedBox(width: 17, child: Text('${i + 1}', textScaler: TextScaler.noScaling, style: st(14, c: Pal.of(c).mu))), Badge(r.team, size: 20, bare: true)]), ['${r.played}', '${r.won}', '${r.lost}', r.rate.replaceFirst('-', '−'), '${r.points}'], lit: mark.contains(r.team.id), onTap: () => openTeam(c, r.team.id)),
        ])),
    ];

/* ---------- stories ---------- */
class StoryTile extends StatelessWidget {
  final Story s;
  const StoryTile(this.s, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Semantics(container: true, button: true, child: InkWell(
      onTap: () => Navigator.pushNamed(context, '/news/${s.id}'),
      child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${s.category}, ${ago(s.at)}', style: st(13.5, c: p.mu)),
          const SizedBox(height: 3),
          Text(s.title, style: st(17, b: true, h: 1.3)),
        ])),
        if (s.image.isNotEmpty) ...[const SizedBox(width: 12), ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(app.at(s.image), width: 96, height: 72, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()))],
      ])),
    ));
  }
}

/// Story text: headings, paragraphs, list lines, **bold** and [links](https://...).
class Blocks extends StatefulWidget {
  final List<Block> body;
  const Blocks(this.body, {super.key});
  @override
  State<Blocks> createState() => _BlocksState();
}

class _BlocksState extends State<Blocks> {
  static final _mark = RegExp(r'\*\*(.+?)\*\*|\[([^\]]+)\]\((https?://[^\s)]+)\)', dotAll: true);
  InlineSpan spans(String s, TextStyle t, Pal p) {
    final out = <InlineSpan>[];
    var at = 0;
    for (final m in _mark.allMatches(s)) {
      if (m.start > at) out.add(TextSpan(text: s.substring(at, m.start)));
      if (m[1] != null) {
        out.add(TextSpan(text: m[1], style: st(17, b: true, h: 1.55)));
      } else {
        out.add(WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: InkWell(onTap: () => outside(m[3]!), child: Text(m[2]!, style: st(17, b: true, c: p.dark ? gold : const Color(0xFF17614F)).copyWith(decoration: TextDecoration.underline)))));
      }
      at = m.end;
    }
    if (at < s.length) out.add(TextSpan(text: s.substring(at)));
    return TextSpan(style: t, children: out);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final b in widget.body)
        if (b.kind == 'h')
          Padding(padding: const EdgeInsets.only(top: 20, bottom: 4), child: Text(b.text, style: st(21, b: true)))
        else if (b.kind == 'li')
          Padding(padding: const EdgeInsets.only(top: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('•  ', style: st(17, h: 1.55)), Expanded(child: Text.rich(spans(b.text, st(17, h: 1.55, c: p.tx), p)))]))
        else
          Padding(padding: const EdgeInsets.only(top: 10), child: Text.rich(spans(b.text, st(17, h: 1.55, c: p.tx), p))),
    ]);
  }
}

/* ---------- actions ---------- */
class FollowButton extends StatelessWidget {
  final String kind, name;
  final int id;
  final bool onPine;
  final String code;
  const FollowButton(this.kind, this.id, this.name, {super.key, this.onPine = true, this.code = ''});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (c, _) {
          final on = app.isFollowed(kind, id);
          return IconButton(
            tooltip: on ? 'Stop following' : 'Follow',
            isSelected: on,
            color: onPine ? Colors.white : null,
            icon: Icon(on ? Icons.favorite : Icons.favorite_border, color: on ? ball : onPine ? Colors.white : null),
            onPressed: () {
              HapticFeedback.selectionClick();
              app.follow(kind, id, name, !on, code: code);
              if (!on) Reminders.ask();
              ScaffoldMessenger.of(c)
                ..clearSnackBars()
                ..showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text(on ? 'You no longer follow $name' : 'You follow $name')));
            },
          );
        },
      );
}

class ShareButton extends StatelessWidget {
  final String Function() text;
  const ShareButton(this.text, {super.key});
  @override
  Widget build(BuildContext context) => IconButton(tooltip: 'Share', color: Colors.white, icon: const Icon(Icons.share_outlined), onPressed: () => SharePlus.instance.share(ShareParams(text: text())));
}

Future<void> outside(String url) async {
  final u = Uri.tryParse(url);
  if (u != null && const ['http', 'https', 'mailto', 'tel', 'whatsapp'].contains(u.scheme)) {
    try {
      await launchUrl(u, mode: LaunchMode.externalApplication);
    } catch (_) {/* nothing on this phone opens it */}
  }
}

void openMatch(BuildContext c, String code) => Navigator.pushNamed(c, '/m/$code');
void openTeam(BuildContext c, int id) { if (id > 0) Navigator.pushNamed(c, '/team/$id'); }
void openPlayer(BuildContext c, int id) { if (id > 0) Navigator.pushNamed(c, '/player/$id'); }
void openSeries(BuildContext c, int id) { if (id > 0) Navigator.pushNamed(c, '/series/$id'); }
void openWeb(BuildContext c, String path, String title) => Navigator.pushNamed(c, '/web', arguments: (path, title));

/* ---------- page frame ---------- */
/// The pine bar at the top of every screen that is not a tab.
class PineBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;
  final Widget? child;
  const PineBar(this.title, {super.key, this.actions = const [], this.bottom, this.child});
  @override
  Size get preferredSize => Size.fromHeight(56 + (bottom?.preferredSize.height ?? 0));
  @override
  Widget build(BuildContext context) => AppBar(
        backgroundColor: pine, foregroundColor: Colors.white, surfaceTintColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0, titleSpacing: Navigator.canPop(context) ? 0 : 16,
        title: child ?? Text(title, style: st(18, b: true, c: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [...actions, const SizedBox(width: 4)], bottom: bottom,
      );
}

TabBar pineTabs(List<String> names, [TabController? controller]) => TabBar(
      controller: controller,
      isScrollable: true, tabAlignment: TabAlignment.start,
      indicatorColor: gold, indicatorWeight: 3, indicatorSize: TabBarIndicatorSize.label, dividerColor: Colors.transparent, labelColor: Colors.white, unselectedLabelColor: mist,
      labelStyle: st(16, b: true), unselectedLabelStyle: st(16), labelPadding: const EdgeInsets.symmetric(horizontal: 12), padding: const EdgeInsets.symmetric(horizontal: 6), tabs: [for (final n in names) Tab(text: n, height: 46)],
    );

/// Tabs that come and go while a screen is open. The one being read stays open.
mixin KeptTabs<T extends StatefulWidget> on State<T>, TickerProviderStateMixin<T> {
  List<String> names = const [];
  TabController? tabs;

  TabController control(List<String> now) {
    final old = tabs;
    if (old != null && listEquals(names, now)) return old;
    final open = old == null ? 0 : now.indexOf(names[old.index]);
    names = now;
    tabs = TabController(length: now.length, vsync: this, initialIndex: open < 0 ? 0 : open);
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    return tabs!;
  }

  @override
  void dispose() {
    tabs?.dispose();
    super.dispose();
  }
}

/// The room left and right: on a tablet or a turned phone the lines do not get too long.
double edge(BuildContext c) => math.max(12, (MediaQuery.sizeOf(c).width - 720) / 2);

/// Keeps the tabs at the top while the page moves under them.
class PinnedTabs extends SliverPersistentHeaderDelegate {
  final TabBar bar;
  final String names;
  PinnedTabs(this.bar, this.names);
  @override
  double get minExtent => bar.preferredSize.height;
  @override
  double get maxExtent => bar.preferredSize.height;
  @override
  Widget build(BuildContext c, double shrink, bool overlaps) => Material(color: pine, child: Align(alignment: Alignment.centerLeft, child: bar));
  @override
  bool shouldRebuild(PinnedTabs old) => old.names != names || old.bar.controller != bar.controller;
}

/// A screen with a green top, tabs that stay, and a list under each tab.
class HeadTabs extends StatefulWidget {
  final String title;
  final List<Widget> actions;
  final Widget head;
  final List<(String, Widget)> tabs;
  const HeadTabs(this.title, {super.key, required this.actions, required this.head, required this.tabs});
  @override
  State<HeadTabs> createState() => _HeadTabsState();
}

class _HeadTabsState extends State<HeadTabs> with TickerProviderStateMixin, KeptTabs {
  @override
  Widget build(BuildContext context) {
    final open = control([for (final t in widget.tabs) t.$1]);
    return Scaffold(
      appBar: PineBar(widget.title, actions: widget.actions),
      body: NestedScrollView(
        headerSliverBuilder: (_, _) => [
          SliverToBoxAdapter(child: Ground(padding: EdgeInsets.fromLTRB(edge(context) + 4, 8, edge(context) + 4, 20), child: widget.head)),
          if (names.length > 1) SliverPersistentHeader(pinned: true, delegate: PinnedTabs(pineTabs(names, open), names.join())),
        ],
        body: TabBarView(controller: open, children: [for (final t in widget.tabs) t.$2]),
      ),
    );
  }
}

/// A scrolling page of blocks that can be pulled down to load again.
class PullList extends StatelessWidget {
  final List<Widget> children;
  final Future<void> Function()? again;
  final Object? id;
  const PullList({super.key, required this.children, this.again, this.id});
  @override
  Widget build(BuildContext context) {
    final list = ListView(key: id == null ? null : PageStorageKey(id!), physics: const AlwaysScrollableScrollPhysics(), padding: EdgeInsets.fromLTRB(edge(context), 10, edge(context), 24 + MediaQuery.paddingOf(context).bottom), children: children);
    return again == null ? list : RefreshIndicator(onRefresh: again!, child: list);
  }
}
