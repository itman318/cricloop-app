import 'package:flutter/material.dart' hide Badge;
import '../app.dart';
import '../main.dart' show OfflineLine;
import '../models.dart';
import '../theme.dart';
import '../when.dart';
import '../widgets.dart';
import 'match.dart' show factPanel, people;

class SeriesListScreen extends StatelessWidget {
  const SeriesListScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PineBar('Series'),
        body: Load<(List<Ref>, List<Ref>)>(
          get: app.seriesList,
          every: (_) => const Duration(minutes: 5),
          show: (c, d, again) => PullList(again: again, id: 'series', children: [
            if (d.$1.isEmpty && d.$2.isEmpty) const Note('No series have been added yet.'),
            for (final s in d.$1) refTile(c, s, Icons.emoji_events_outlined, () => openSeries(c, s.id)),
            if (d.$2.isNotEmpty) const Head('Local tournaments'),
            for (final s in d.$2) refTile(c, s, Icons.groups_outlined, () => openSeries(c, s.id)),
          ]),
        ),
      );
}

Widget refTile(BuildContext c, Ref r, IconData icon, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(onTap: onTap, child: Row(children: [
        Icon(icon, color: Pal.of(c).mu), const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.name, style: st(17, b: true)), if (r.sub.isNotEmpty) Text(r.sub, style: st(14, c: Pal.of(c).mu))])),
        Icon(Icons.chevron_right, color: Pal.of(c).mu),
      ])),
    );

class SeriesScreen extends StatelessWidget {
  final int id;
  const SeriesScreen(this.id, {super.key});
  @override
  Widget build(BuildContext context) => Load<SeriesData>(
        get: () => app.series(id),
        every: (d) => Duration(seconds: d.live.isEmpty ? 120 : 20),
        show: (_, d, again) => _SeriesView(d, again),
      ).framed();
}

class _SeriesView extends StatefulWidget {
  final SeriesData d;
  final Future<void> Function() again;
  const _SeriesView(this.d, this.again);
  @override
  State<_SeriesView> createState() => _SeriesViewState();
}

class _SeriesViewState extends State<_SeriesView> with TickerProviderStateMixin, KeptTabs {
  @override
  Widget build(BuildContext c) {
    final d = widget.d;
    final list = <(String, List<Widget>)>[
      ('Matches', [
        if (d.live.isEmpty && d.next.isEmpty && d.done.isEmpty) const Note('No matches yet.'),
        if (d.about.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 0), child: Text(d.about, style: st(16, c: Pal.of(c).mu))),
        for (final g in [('Live', d.live), ('Fixtures', d.next), ('Results', d.done)]) if (g.$2.isNotEmpty) ...[Head(g.$1), ...matchList(g.$2, withSeries: false)],
      ]),
      if (d.table.isNotEmpty) ('Table', tableView(c, d.table)),
      if (d.knockout.isNotEmpty) ('Knockout', knockout(c, d.knockout)),
      if (d.runs.isNotEmpty || d.wickets.isNotEmpty) ('Stats', stats(c, d)),
    ];
    final open = control([for (final t in list) t.$1]);
    return Scaffold(
      appBar: PineBar(d.series.name, actions: [FollowButton('series', d.series.id, d.series.name), if (d.share.isNotEmpty) ShareButton(() => '${d.series.name}\n${d.share}')], bottom: list.length > 1 ? pineTabs(names, open) : null),
      body: TabBarView(controller: open, children: [for (final t in list) PullList(again: widget.again, id: t.$1, children: t.$2)]),
    );
  }
}

/// A screen that is still loading needs a frame with a way back.
extension Framed on Widget {
  Widget framed() => _Frame(this);
}

class _Frame extends StatelessWidget {
  final Widget child;
  const _Frame(this.child);
  @override
  Widget build(BuildContext context) => Scaffold(body: Stack(children: [
        // no Scaffold appBar here: it would take away the room for the status bar from the screen on top
        Positioned(left: 0, right: 0, top: 0, height: 56 + MediaQuery.paddingOf(context).top, child: const PineBar('')),
        Positioned.fill(child: InFrame(true, child: child)),
      ]), bottomNavigationBar: const SafeArea(top: false, child: OfflineLine()));
}

List<Widget> knockout(BuildContext c, List<Slot> l) {
  final p = Pal.of(c);
  final out = <Widget>[];
  var round = -1;
  var head = '';
  for (final x in l) {
    if (x.round != round) {
      round = x.round;
      out.add(Head(head = x.label.replaceFirst(RegExp(r'\s+\d+$'), '')));
    }
    if (x.bye) {
      out.add(Padding(padding: const EdgeInsets.only(bottom: 10), child: Panel(child: Text('${x.sides.map((s) => s.name).firstWhere((n) => n.isNotEmpty, orElse: () => 'To be decided')} goes straight to the next round', style: st(15.5, c: p.mu)))));
      continue;
    }
    final live = x.status == 'live' || x.status == 'break';
    out.add(Padding(padding: const EdgeInsets.only(bottom: 10), child: Panel(
      onTap: x.code.isEmpty ? null : () => openMatch(c, x.code),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (x.label != head) Text(x.label, style: st(13.5, c: p.mu)),
        for (final s in x.sides) Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [Expanded(child: Text(s.name, style: st(16.5, b: s.known, c: s.known && !s.lost ? p.tx : p.mu))), Text(s.score, style: st(16.5, b: true, c: s.lost ? p.mu : p.tx))])),
        const SizedBox(height: 8),
        Text(x.status == 'completed' || live ? x.note : starts(x.start), style: st(14.5, b: live, c: live ? p.hot : p.mu)),
      ]),
    )));
  }
  return out;
}

List<Widget> stats(BuildContext c, SeriesData d) => [
      if (d.awards.isNotEmpty) ...[
        const Head('Best so far'),
        Panel(padding: EdgeInsets.zero, child: Column(children: [
          for (final (k, a) in d.awards.indexed)
            InkWell(onTap: () => openPlayer(c, a.id), child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11), decoration: BoxDecoration(border: k == 0 ? null : Border(top: BorderSide(color: Pal.of(c).line))),
              child: Row(children: [
                Face(a.name, a.image, size: 46), const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(a.title, style: st(13.5, c: Pal.of(c).mu)), Text(a.name, style: st(16, b: true)), if (a.team.isNotEmpty) Text(a.team, style: st(13.5, c: Pal.of(c).mu))])),
                const SizedBox(width: 10),
                Text(a.did, style: st(15.5, b: true)),
              ]),
            )),
        ])),
      ],
      for (final g in [('Most runs', 'Runs', d.runs), ('Most wickets', 'Wkts', d.wickets)])
        if (g.$3.isNotEmpty) ...[Head(g.$1), Grid('Player', [('M', 34), (g.$2, 54)], strong: 1, [for (final x in g.$3) GridLine(x.name, ['${x.matches}', '${x.count}'], onTap: () => openPlayer(c, x.id))])],
    ];

class TeamScreen extends StatelessWidget {
  final int id;
  const TeamScreen(this.id, {super.key});
  @override
  Widget build(BuildContext context) => Load<TeamData>(
        get: () => app.team(id),
        every: (d) => Duration(seconds: d.matches.any((m) => m.live) ? 20 : 180),
        show: (c, d, again) => DefaultTabController(length: 2, child: Scaffold(
          appBar: PineBar('', actions: [FollowButton('team', d.team.id, d.team.name)], bottom: pineTabs(const ['Matches', 'Players']), child: Row(children: [Badge(d.team, size: 32), const SizedBox(width: 10), Expanded(child: Text(d.team.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: st(18, b: true, c: Colors.white)))])),
          body: TabBarView(children: [
            PullList(again: again, id: 'tm', children: d.matches.isEmpty ? const [Note('No matches yet.')] : matchList(d.matches)),
            PullList(again: again, id: 'tp', children: [if (d.players.isEmpty) const Note('No players yet.') else people(c, d.players, (q) => q.role)]),
          ]),
        )),
      ).framed();
}

class PlayerScreen extends StatelessWidget {
  final int id;
  const PlayerScreen(this.id, {super.key});
  @override
  Widget build(BuildContext context) => Load<PlayerData>(
        get: () => app.player(id),
        show: (c, d, again) {
          final p = Pal.of(c);
          return Scaffold(
            appBar: PineBar('Player', actions: [FollowButton('player', d.id, d.name)]),
            body: RefreshIndicator(onRefresh: again, child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(c).bottom), children: [
              Container(color: pine, padding: EdgeInsets.fromLTRB(edge(c) + 4, 4, edge(c) + 4, 20), child: Row(children: [
                Face(d.name, d.image, size: 84, onPine: true),
                const SizedBox(width: 16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(d.name, style: st(23, b: true, c: Colors.white)), Text([d.role, d.team].where((s) => s.isNotEmpty).join(', '), style: st(16, c: mist))])),
              ])),
              Padding(padding: EdgeInsets.symmetric(horizontal: edge(c)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (d.batting.isNotEmpty) ...[const Head('Batting'), wide(c, const ['Format', 'M', 'Inns', 'Runs', 'HS', 'Avg', 'SR', '100', '50'], d.batting, 3)],
                if (d.bowling.isNotEmpty) ...[const Head('Bowling'), wide(c, const ['Format', 'M', 'Overs', 'Runs', 'Wkts', 'Avg', 'Econ'], d.bowling, 4)],
                if (d.batting.isEmpty && d.bowling.isEmpty) const Note('No innings recorded yet.') else Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Text('From the matches on CricLoop, not a whole career.', style: st(14, c: p.mu))),
                if (d.recent.isNotEmpty) ...[const Head('Recent innings'), Grid('Match', const [('Score', 80)], [for (final r in d.recent) GridLine(r.name, [r.score], bold: false, onTap: () => openMatch(c, r.code))])],
                const Head('Profile'),
                factPanel(c, [
                  if (d.team.isNotEmpty) ('Team', d.team, d.teamId > 0 ? () => openTeam(c, d.teamId) : null),
                  if (d.role.isNotEmpty) ('Role', d.role, null),
                  if (d.bat.isNotEmpty) ('Batting', d.bat, null),
                  if (d.bowl.isNotEmpty) ('Bowling', d.bowl, null),
                  if (d.country.isNotEmpty) ('Country', d.country, null),
                  if (d.born.isNotEmpty) ('Born', longDate(d.born), null),
                  if (d.best > 0) ('Awards', 'Player of the match ${count(d.best, 'time')}', null),
                ]),
                if (d.bio.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Blocks(d.bio)),
              ])),
            ])),
          );
        },
      ).framed();
}

/// A table with too many columns for a phone: it moves sideways inside its own box.
Widget wide(BuildContext c, List<String> heads, List<List<String>> rows, int strong) {
  final p = Pal.of(c);
  Widget cell(String s, int i, bool head) => Padding(padding: EdgeInsets.fromLTRB(i == 0 ? 14 : 0, 11, 16, 11), child: Text(s, textAlign: i == 0 ? TextAlign.left : TextAlign.right, style: head ? st(13, c: p.mu) : st(15.5, b: i == 0 || i == strong)));
  return Panel(padding: EdgeInsets.zero, child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: ConstrainedBox(constraints: BoxConstraints(minWidth: MediaQuery.sizeOf(c).width - 2 * edge(c)), child: Table(
    defaultColumnWidth: const IntrinsicColumnWidth(flex: 1),
    children: [
      TableRow(children: [for (var i = 0; i < heads.length; i++) cell(heads[i], i, true)]),
      for (final r in rows) TableRow(decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))), children: [for (var i = 0; i < heads.length; i++) cell(i < r.length ? r[i] : '', i, false)]),
    ],
  ))));
}
