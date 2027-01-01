import 'package:flutter/material.dart';
import 'models.dart';
import 'theme.dart';

/// What to call out when a match has moved on: a wicket, a hundred, a fifty, a six or a four. Null when nothing big happened.
(String, String)? bigMoment(FullMatch was, FullMatch now) {
  if (was.code != now.code || was.innings.isEmpty || now.innings.isEmpty || !now.live) return null;
  final b = now.innings.last;
  final same = was.innings.length == now.innings.length;
  if (!same && was.innings.length + 1 != now.innings.length) return null;
  final old = same ? was.innings.last : null;
  if (old != null && (b.legal < old.legal || b.runs < old.runs)) return null; // put right by the scorer
  // after a long time without a look there is no telling which ball it was
  if (b.legal - (old?.legal ?? 0) > 12) return null;
  if (b.wickets > (old?.wickets ?? 0)) return ('WICKET', b.falls.length == b.wickets ? '${b.falls.last.name}, ${b.score}' : b.score);
  final before = {for (final x in old?.bat ?? const <Bat>[]) x.id == 0 ? x.name : x.id: x.runs};
  for (final mark in const [100, 50]) {
    for (final x in b.bat) {
      final r = before[x.id == 0 ? x.name : x.id];
      if (r != null && r < mark && x.runs >= mark) return ('$mark', '${x.name}, ${x.runs} (${x.balls})');
    }
  }
  if (old == null || b.balls.isEmpty || old.balls.isEmpty) return null;
  final l = old.balls.last;
  final fresh = [for (final x in b.balls) if (x.over > l.over || x.over == l.over && x.ball > l.ball) x];
  for (final (mark, word) in const [('6', 'SIX'), ('4', 'FOUR')]) {
    for (final x in fresh.reversed) {
      if (x.dot.mark == mark && x.dot.kind == 'g') return (word, x.head.contains(' to ') ? x.head.split(' to ').last : x.head);
    }
  }
  return null;
}

/// Lights up over the score for two seconds when something big happens while the match is on the screen.
class Moment extends StatefulWidget {
  final FullMatch m;
  final Widget child;
  final BorderRadius round;
  const Moment(this.m, {super.key, required this.child, this.round = BorderRadius.zero});
  @override
  State<Moment> createState() => _MomentState();
}

class _MomentState extends State<Moment> with SingleTickerProviderStateMixin {
  // on a phone with animations off it must stay as long, or it is only a red blink
  late final run = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600), animationBehavior: AnimationBehavior.preserve);
  (String, String) say = ('', '');

  @override
  void didUpdateWidget(Moment old) {
    super.didUpdateWidget(old);
    final x = bigMoment(old.m, widget.m);
    if (x != null) {
      say = x;
      run.forward(from: 0);
    }
  }

  @override
  void dispose() {
    run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        Positioned.fill(child: IgnorePointer(child: AnimatedBuilder(animation: run, builder: (_, _) {
          final t = run.value;
          if (t == 0 || t == 1) return const SizedBox.shrink();
          final show = t < .1 ? t / .1 : t > .84 ? (1 - t) / .16 : 1.0;
          final out = say.$1 == 'WICKET';
          final still = MediaQuery.disableAnimationsOf(context);
          return Opacity(opacity: show.clamp(0, 1), child: Semantics(liveRegion: true, label: '${say.$1}. ${say.$2}', excludeSemantics: true, child: ClipRRect(borderRadius: widget.round, child: ColoredBox(
            color: out ? red : gold,
            child: Center(child: Padding(padding: const EdgeInsets.all(20), child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
              Transform.scale(scale: still ? 1 : 1 + .35 * (1 - Curves.easeOutBack.transform((t / .16).clamp(0, 1))), child: Text(say.$1, textScaler: TextScaler.noScaling, style: big(84, c: out ? Colors.white : ink))),
              if (say.$2.isNotEmpty) Text(say.$2, textScaler: TextScaler.noScaling, style: st(20, b: true, c: out ? Colors.white : ink)),
            ])))),
          ))));
        }))),
      ]);
}
