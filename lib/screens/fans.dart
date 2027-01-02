import 'package:flutter/material.dart' hide Badge;
import '../ads.dart';
import '../app.dart';
import '../fans.dart';
import '../models.dart';
import '../theme.dart';
import '../when.dart';
import '../widgets.dart';
import 'play.dart' show Medal, Medals;

void tell(BuildContext c, String t) => ScaffoldMessenger.of(c)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(t, style: st(15.5, c: Colors.white)), backgroundColor: field, behavior: SnackBarBehavior.floating));

/* ---------- who will win ---------- */
class PickBox extends StatefulWidget {
  final Match m;
  const PickBox(this.m, {super.key});
  @override
  State<PickBox> createState() => _PickBoxState();
}

class _PickBoxState extends State<PickBox> {
  Pick? pick;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    app.config.addListener(look); // a cold start from a link can be here before the site has said what is on
    look();
  }

  @override
  void dispose() {
    app.config.removeListener(look);
    super.dispose();
  }

  @override
  void didUpdateWidget(PickBox old) {
    super.didUpdateWidget(old);
    if (old.m.status != widget.m.status) look();
  }

  Future<void> look() async {
    if (!app.config.value.picks || widget.m.local || widget.m.id == 0) return;
    try {
      final p = await app.pick(widget.m.id);
      if (mounted) setState(() => pick = p);
    } catch (_) {/* the box stays away */}
  }

  Future<void> vote(int side) async {
    setState(() => busy = true);
    final (p, no) = await app.vote(widget.m.id, side);
    if (!mounted) return;
    setState(() { busy = false; pick = p ?? pick; });
    if (no.isNotEmpty) tell(context, no);
  }

  @override
  Widget build(BuildContext context) {
    final d = pick, p = Pal.of(context);
    if (d == null) return const SizedBox.shrink();
    Widget side(int n) {
      final t = widget.m.side(n - 1), mine = d.me == n, share = d.share.isEmpty ? null : d.share[n - 1];
      return Expanded(child: Semantics(button: d.open, selected: mine, child: Material(
        color: p.card, clipBehavior: Clip.antiAlias, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: mine ? (p.dark ? gold : red) : p.line, width: 2)),
        child: InkWell(onTap: d.open && !busy ? () => vote(n) : null, child: Stack(children: [
          if (share != null) Positioned.fill(child: FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: share / 100, child: ColoredBox(color: p.soft))),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13), child: Row(children: [Badge(t, size: 24), const SizedBox(width: 9), Expanded(child: Text(t.short, style: st(16, b: true))), if (share != null) Text('$share%', style: st(15.5, b: mine))])),
        ])),
      )));
    }
    final line = d.open ? (d.me > 0 ? 'You can change it until the match starts.' : 'A right answer is worth ${app.config.value.points} points.') : d.won > 0 && d.me > 0 ? (d.points > 0 ? 'You were right: ${d.points} points.' : 'Not this time.') : 'Voting closed when the match started.';
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Who will win?', style: st(17, b: true)), const SizedBox(height: 11),
      Row(children: [side(1), const SizedBox(width: 10), side(2)]), const SizedBox(height: 9),
      Text([line, if (d.all > 0) '${count(d.all, 'vote')}.'].join(' '), style: st(14.5, c: p.mu)),
      InkWell(onTap: () => Navigator.pushNamed(context, '/leaders'), child: Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Text('Leaderboard', style: st(15, b: true, c: p.dark ? gold : pine)))),
    ])));
  }
}

class LeadersScreen extends StatefulWidget {
  const LeadersScreen({super.key});
  @override
  State<LeadersScreen> createState() => _LeadersScreenState();
}

class _LeadersScreenState extends State<LeadersScreen> {
  String span = '';
  Future<void> rename(String now) async {
    final box = TextEditingController(text: now);
    final t = await showDialog<String>(context: context, builder: (c) => AlertDialog(title: Text('Your name', style: st(19, b: true)), content: TextField(controller: box, maxLength: 24, autofocus: true, textCapitalization: TextCapitalization.words), actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text('Cancel', style: st(16))), TextButton(onPressed: () => Navigator.pop(c, box.text), child: Text('Save name', style: st(16, b: true)))]));
    if (t == null || !mounted) return;
    final no = await app.fanName(t);
    if (mounted) tell(context, no.isEmpty ? 'Saved. The table changes within a minute.' : no);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PineBar('Leaderboard'),
        body: Load<(List<Fan>, Fan, List<Medal>)>(
          key: ValueKey(span), get: () => app.leaders(span), every: (_) => const Duration(seconds: 60),
          show: (c, d, again) {
            final p = Pal.of(c), me = d.$2, q = app.config.value.quiz;
            return PullList(again: again, id: 'leaders$span', children: [
              Panel(child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(me.name.isEmpty ? 'You have no name yet' : me.name, style: st(17, b: true)), Text(['${me.right} of ${me.all} picks right', if (q) '${me.quiz} quiz answers'].join(', '), style: st(14.5, c: p.mu))])),
                Text('${me.points}', style: big(32, c: p.tx)), const SizedBox(width: 5), Text('points', style: st(14, c: p.mu)),
              ])),
              Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 8), child: Pill(me.name.isEmpty ? 'Choose a name' : 'Change name', line: true, onTap: () => rename(me.name)))),
              const SizedBox(height: 12),
              Choice(const [('', 'All time'), ('month', '30 days'), ('week', '7 days')], span, (v) => setState(() => span = v)),
              const SizedBox(height: 12),
              if (d.$1.isEmpty) const Note('Nobody has points yet. Pick the winner of the next match.') else Grid('Fan', [(q ? 'Picks' : 'Right', 66), if (q) const ('Quiz', 42), const ('Points', 54)], [for (final f in d.$1) GridLine(f.name, [f.all > 0 ? '${f.right} of ${f.all}' : '0', if (q) '${f.quiz}', '${f.points}'], lead: SizedBox(width: 26, child: Text('${f.place}', textScaler: TextScaler.noScaling, style: st(14, c: p.mu))), sub: f.id == me.id ? 'You' : '', lit: f.id == me.id)], strong: q ? 2 : 1),
              if (d.$3.isNotEmpty) ...[const Head('Your badges'), Medals(d.$3)],
              const Note('For fun only. No money can be won or lost.'),
            ]);
          },
        ),
      );
}

/// A few words to choose one from.
class Choice extends StatelessWidget {
  final List<(String, String)> all;
  final String now;
  final ValueChanged<String> on;
  const Choice(this.all, this.now, this.on, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final x in all) Semantics(selected: x.$1 == now, button: true, child: Material(color: x.$1 == now ? (p.dark ? gold : pine) : p.card, clipBehavior: Clip.antiAlias, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: x.$1 == now ? Colors.transparent : p.line)), child: InkWell(onTap: () => on(x.$1), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11), child: Text(x.$2, style: st(15, b: true, c: x.$1 == now ? (p.dark ? ink : Colors.white) : p.tx)))))),
    ]);
  }
}

/* ---------- past meetings and the ground ---------- */
class VersusView extends StatelessWidget {
  final Match m;
  const VersusView(this.m, {super.key});
  @override
  Widget build(BuildContext context) => Load<Versus>(
        get: () => app.versus(m.id), every: (_) => const Duration(minutes: 10),
        show: (c, d, again) {
          final p = Pal.of(c), g = d.ground;
          Widget num(int n, String t, CrossAxisAlignment a) => Expanded(child: Column(crossAxisAlignment: a, children: [Text('$n', style: big(34, c: p.tx)), Text(t, textAlign: a == CrossAxisAlignment.end ? TextAlign.right : a == CrossAxisAlignment.start ? TextAlign.left : TextAlign.center, style: st(14.5, c: p.mu))]));
          return PullList(again: again, id: 'versus', children: [
            const Head('Past meetings'),
            if (d.all == 0) const Note('These teams have not met in the matches we have.') else ...[
              Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [num(d.a, m.a.name, CrossAxisAlignment.start), if (d.none > 0) num(d.none, 'No winner', CrossAxisAlignment.center), num(d.b, m.b.name, CrossAxisAlignment.end)]),
                const SizedBox(height: 10),
                ExcludeSemantics(child: Row(children: [for (final x in [(d.a, const Color(0xFF1E7F63)), (d.none, p.mu), (d.b, const Color(0xFFD9A52B))]) if (x.$1 > 0) Expanded(flex: x.$1, child: Container(height: 11, margin: const EdgeInsets.only(right: 2), decoration: BoxDecoration(color: x.$2, borderRadius: BorderRadius.circular(3))))])),
                const SizedBox(height: 8), Text('From ${count(d.all, 'match', 'matches')} on CricLoop.', style: st(14, c: p.mu)),
              ])),
              const SizedBox(height: 10), ...matchList(d.matches),
            ],
            const Head('The ground'),
            if (g.isEmpty) const Note('No finished match of this kind at this ground yet.') else ...[
              Panel(padding: EdgeInsets.zero, child: Column(children: [
                for (final (i, x) in [('Ground', str(g['ground'])), ('Average first innings', '${whole(g['avg1'])}'), if (whole(g['avg2']) > 0) ('Average second innings', '${whole(g['avg2'])}'), ('Highest total', '${whole(g['top'])}'), ('Won batting first', '${whole(g['first'])} of ${whole(g['first']) + whole(g['second'])}'), ('Won batting second', '${whole(g['second'])} of ${whole(g['first']) + whole(g['second'])}')].indexed)
                  Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: p.line))), child: Row(children: [Expanded(child: Text(x.$1, style: st(15, c: p.mu))), const SizedBox(width: 10), Expanded(child: Text(x.$2, textAlign: TextAlign.right, style: st(15.5, b: true)))])),
              ])),
              Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Text('From ${count(whole(g['n']), '${str(g['fmt'])} match', '${str(g['fmt'])} matches')} here.', style: st(14, c: p.mu))),
            ],
          ]);
        },
      );
}

/* ---------- rankings ---------- */
class RankingsScreen extends StatefulWidget {
  const RankingsScreen({super.key});
  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankingsScreenState extends State<RankingsScreen> {
  late List<String> at = (app.config.value.ranks.contains('men-t20i-team') || app.config.value.ranks.isEmpty ? 'men-t20i-team' : app.config.value.ranks.first).split('-');
  void go(int i, String v) => setState(() => at = [...at]..[i] = v);
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PineBar('Rankings'),
        body: Load<(List<Rank>, DateTime?, String)>(
          key: ValueKey(at.join('-')), get: () => app.ranking(at.join('-')), every: (_) => const Duration(minutes: 30),
          show: (c, d, again) {
            final p = Pal.of(c);
            return PullList(again: again, id: at.join('-'), children: [
              Choice(const [('men', 'Men'), ('women', 'Women')], at[0], (v) => go(0, v)), const SizedBox(height: 8),
              Choice(const [('test', 'Test'), ('odi', 'ODI'), ('t20i', 'T20I')], at[1], (v) => go(1, v)), const SizedBox(height: 8),
              Choice(const [('team', 'Teams'), ('bat', 'Batters'), ('bowl', 'Bowlers'), ('all', 'All-rounders')], at[2], (v) => go(2, v)), const SizedBox(height: 14),
              const AdPlace('top'),
              if (d.$1.isEmpty) const Note('This list has not been added yet.') else ...[
                Grid(at[2] == 'team' ? 'Team' : 'Player', const [('Rating', 64)], [for (final r in d.$1) GridLine(r.name, [r.rating], sub: r.sub, onTap: r.team > 0 ? () => openTeam(c, r.team) : r.player > 0 ? () => openPlayer(c, r.player) : null, lead: Row(mainAxisSize: MainAxisSize.min, children: [SizedBox(width: 28, child: Text('${r.place}', textScaler: TextScaler.noScaling, style: st(15, b: true, c: p.mu))), if (at[2] == 'team') Badge(r.crest, size: 24, bare: r.crest.short.isEmpty)]))]),
                Note([if (d.$2 != null) 'Updated ${longDate('${d.$2!.year}-${'${d.$2!.month}'.padLeft(2, '0')}-${'${d.$2!.day}'.padLeft(2, '0')}')}.', d.$3].join(' ')),
              ],
            ]);
          },
        ),
      );
}
