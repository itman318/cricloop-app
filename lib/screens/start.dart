import 'package:flutter/material.dart' hide Badge;
import 'package:flutter/services.dart';
import '../app.dart';
import '../models.dart';
import '../reminders.dart';
import '../theme.dart';
import '../when.dart';
import '../widgets.dart';

/// The next match, big, while none is live.
class NextCard extends StatelessWidget {
  final Match m;
  const NextCard(this.m, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: edge(context)),
        child: Semantics(container: true, child: Material(
          color: const Color(0xF20B2621), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF2F5F55))), clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: () => openMatch(context, m.code), child: Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 18), child: Column(children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text([if (m.series != null) m.series!.short, m.where].where((s) => s.isNotEmpty).join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: st(14.5, c: mist))),
              const SizedBox(width: 10),
              Text('Next match', style: st(14, b: true, c: gold)),
            ]),
            const SizedBox(height: 18),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: side(m.a)),
              Padding(padding: const EdgeInsets.only(top: 22), child: Text('v', style: st(18, c: mist))),
              Expanded(child: side(m.b)),
            ]),
            const SizedBox(height: 16),
            FittedBox(fit: BoxFit.scaleDown, child: Countdown(m.start, big(34, c: Colors.white), before: 'Starts in ')),
            const SizedBox(height: 2),
            Text(starts(m.start), textAlign: TextAlign.center, style: st(17, b: true, c: gold)),
            if (m.id > 0) ...[const SizedBox(height: 16), ListenableBuilder(listenable: app, builder: (c, _) {
              final on = app.isFollowed('match', m.id);
              return Pill(on ? 'You will be reminded' : 'Remind me', goldy: !on, icon: on ? Icons.check : Icons.notifications_none, onPine: on, onTap: () {
                HapticFeedback.selectionClick();
                app.follow('match', m.id, m.name, !on, code: m.code);
                if (!on) {
                  if (!app.remind) app.setRemind(true);
                  Reminders.ask();
                }
              });
            })],
          ]))),
        )),
      );

  Widget side(Team t) => Column(children: [Badge(t, size: 68), const SizedBox(height: 10), Text(t.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: st(18, b: true, c: Colors.white))]);
}

/// Asks once which teams to follow. It stays until Done, so that more than one can be chosen.
class TeamChoice extends StatefulWidget {
  final List<Team> teams;
  const TeamChoice(this.teams, {super.key});
  static List<Team> from(HomeData h) {
    final ids = <int>{};
    return [
      for (final m in [...h.matches, ...h.next]) for (final t in [m.a, m.b]) if (t.id > 0 && ids.add(t.id)) t,
      for (final g in h.table) for (final r in g.rows) if (r.team.id > 0 && ids.add(r.team.id)) r.team,
    ].take(16).toList();
  }

  @override
  State<TeamChoice> createState() => _TeamChoiceState();
}

class _TeamChoiceState extends State<TeamChoice> {
  late bool ask = !(app.prefs.getBool('asked') ?? false) && !app.follows.keys.any((k) => k.startsWith('team:'));
  /// The teams keep their places while the scores on the page change.
  late final teams = [...widget.teams];

  void done() {
    app.prefs.setBool('asked', true);
    setState(() => ask = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!ask || teams.length < 2) return const SizedBox.shrink();
    final p = Pal.of(context);
    final any = teams.any((t) => app.isFollowed('team', t.id));
    return Padding(padding: const EdgeInsets.only(top: 14), child: Panel(padding: const EdgeInsets.fromLTRB(0, 6, 0, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(left: 14, right: 4), child: Row(children: [
        Expanded(child: Text('Which teams are yours?', style: st(17, b: true))),
        TextButton(onPressed: done, child: Text(any ? 'Done' : 'Not now', style: st(15, b: true, c: p.dark ? gold : pine))),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 12), child: Text('Their matches come first here, with a reminder before the start.', style: st(14.5, c: p.mu))),
      SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final t in teams) _one(t, p),
      ])),
    ])));
  }

  Widget _one(Team t, Pal p) {
    final on = app.isFollowed('team', t.id);
    return Semantics(selected: on, button: true, label: t.name, excludeSemantics: true, child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        HapticFeedback.selectionClick();
        app.follow('team', t.id, t.name, !on);
        if (!on) Reminders.ask();
        setState(() {});
      },
      child: SizedBox(width: 84, child: Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4), child: Column(children: [
        Stack(clipBehavior: Clip.none, children: [
          Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: on ? gold.withValues(alpha: .22) : p.head, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? gold : p.line, width: on ? 2 : 1)), child: SizedBox(width: 46, height: 50, child: Center(child: Badge(t, size: 42)))),
          if (on) const Positioned(right: -5, top: -5, child: CircleAvatar(radius: 10, backgroundColor: gold, child: Icon(Icons.check, size: 14, color: ink))),
        ]),
        const SizedBox(height: 6),
        Text(t.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: st(13, b: on)),
      ]))),
    ));
  }
}
