import 'package:flutter/material.dart' hide Badge;
import '../ads.dart';
import '../app.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../when.dart';
import 'live.dart';
import 'start.dart';
import 'play.dart' show QuizCard;

class HomeScreen extends StatelessWidget {
  final void Function(int tab) go;
  const HomeScreen(this.go, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PineBar('', actions: [
          IconButton(tooltip: 'Search', icon: const Icon(Icons.search), onPressed: () => Navigator.pushNamed(context, '/search')),
          IconButton(tooltip: 'Following', icon: const Icon(Icons.favorite_border), onPressed: () => Navigator.pushNamed(context, '/following')),
        ], child: const Logo()),
        body: ListenableBuilder(
          listenable: app,
          builder: (_, _) => Load<(HomeData, List<Match>, List<Match>)>(
            tag: app.followQuery,
            get: () async {
              final h = await app.home();
              var live = [for (final m in h.matches) if (m.live) m];
              // the top of the home screen has room for eight; on a busy day the list of live matches has them all
              if (live.length > 7) {
                try {
                  final all = [for (final m in (await app.matches('live')).$1) if (!m.local) m];
                  if (all.length > live.length) live = all;
                } catch (_) {/* the eight will do */}
              }
              try {
                return (h, live, await app.following());
              } catch (_) {
                return (h, live, <Match>[]);
              }
            },
            every: (d) => Duration(seconds: d.$1.matches.any((m) => m.live) || d.$1.local.any((m) => m.live) ? 12 : 60),
            show: (c, d, again) => RefreshIndicator(onRefresh: again, child: _Home(d.$1, d.$2, d.$3, go)),
          ),
        ),
      );
}

class _Home extends StatelessWidget {
  final HomeData h;
  final List<Match> live, mine;
  final void Function(int) go;
  const _Home(this.h, this.live, this.mine, this.go);

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final card = (w - 44).clamp(260.0, 340.0);
    final soon = live.isEmpty ? h.matches.where((m) => m.upcoming && m.start != null && m.start!.isAfter(clock())).firstOrNull : null;
    final rest = [for (final m in h.matches) if (!m.live && !identical(m, soon)) m];
    return ListView(
      key: const PageStorageKey('home'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 28),
      children: [
        Ground(
          padding: const EdgeInsets.only(top: 8, bottom: 22),
          child: h.matches.isEmpty
              ? Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 4), child: Text('No matches yet. They appear here as soon as they are added.', style: st(17, c: mist)))
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (live.isNotEmpty) LiveCards(live),
                  if (soon != null) NextCard(soon),
                  if ((live.isNotEmpty || soon != null) && rest.isNotEmpty) const SizedBox(height: 18),
                  if (rest.isNotEmpty) SingleChildScrollView(
                    key: const PageStorageKey('rest'), scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final m in rest) Container(width: card, margin: EdgeInsets.only(right: identical(m, rest.last) ? 0 : 10), child: MatchTile(m, card: true))]),
                  ),
                ]),
        ),
        if (h.sample) Container(color: const Color(0xFF071D19), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7), child: Text('Sample data. These scores are not real.', textAlign: TextAlign.center, style: st(13.5, b: true, c: gold))),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: edge(context)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TeamChoice(TeamChoice.from(h), key: const ValueKey('teams')),
            if (app.follows.isNotEmpty) ...[
              Head('Following', more: 'All', onMore: () => Navigator.pushNamed(context, '/following')),
              if (mine.isEmpty) Panel(child: Text('Nothing on right now for what you follow.', style: st(15.5, c: p.mu))) else ...matchList(mine.take(3).toList()),
            ],
            if (h.series.isNotEmpty) ...[
              Head('Series', more: 'All', onMore: () => go(3)),
              SizedBox(
                height: 50 * MediaQuery.textScalerOf(context).scale(14) / 14,
                child: ListView.separated(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, itemCount: h.series.length, separatorBuilder: (_, _) => const SizedBox(width: 8), itemBuilder: (c, i) => Material(color: p.card, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: p.line)), clipBehavior: Clip.antiAlias, child: InkWell(onTap: () => openSeries(c, h.series[i].id), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Center(child: Text(h.series[i].short, style: st(16, b: true))))))),
              ),
            ],
            const AdPlace('feed'),
            const QuizCard(),
            if (h.next.isNotEmpty) ...[Head('Coming up', more: 'All', onMore: () => go(1)), ...matchList(h.next)],
            if (h.news.isNotEmpty) ...[Head('News', more: 'All', onMore: () => Navigator.pushNamed(context, '/news')), sheet([for (final s in h.news.take(4)) StoryTile(s)])],
            if (h.table.isNotEmpty) ...[Head('${h.tableOf!.short} table', more: 'Series', onMore: () => openSeries(context, h.tableOf!.id)), ...tableView(context, h.table)],
            if (h.local.isNotEmpty) ...[const Head('Local matches'), ...matchList(h.local)],
            const SizedBox(height: 18),
            Material(
              color: red, borderRadius: BorderRadius.circular(12), clipBehavior: Clip.antiAlias,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 34, width: double.infinity, child: CustomPaint(painter: StitchPainter())),
                Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 22), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Playing this weekend? Score it live.', style: big(26, c: Colors.white)),
                  const SizedBox(height: 6),
                  Text('Tap in every ball on this phone and send everyone one link.', style: st(16, c: Colors.white)),
                  const SizedBox(height: 16),
                  Pill('Score a match', goldy: true, onTap: () => go(2)),
                ])),
              ]),
            ),
          ]),
        ),
      ],
    );
  }
}

/* ---------- matches ---------- */
class MatchesScreen extends StatelessWidget {
  const MatchesScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: PineBar('Matches', actions: [IconButton(tooltip: 'Search', icon: const Icon(Icons.search), onPressed: () => Navigator.pushNamed(context, '/search'))], bottom: pineTabs(const ['Live', 'Upcoming', 'Results', 'Local'])),
          body: const TabBarView(children: [
            _Matches(0, 'live', 'No match is live right now.'),
            _Matches(1, 'next', 'No upcoming matches have been added yet.'),
            _Matches(2, 'results', 'No results yet.'),
            _Matches(3, 'local', 'No local matches yet. Yours could be the first.'),
          ]),
        ),
      );
}

class _Matches extends StatefulWidget {
  final int at;
  final String show, none;
  const _Matches(this.at, this.show, this.none);
  @override
  State<_Matches> createState() => _MatchesState();
}

class _MatchesState extends State<_Matches> with AutomaticKeepAliveClientMixin {
  final older = <Match>[];
  List<Match> first = const [];
  int page = 1;
  bool? more;
  bool busy = false;
  /// Only this series, or 0 for all.
  int only = 0;
  List<Match> soon = const [];
  @override
  bool get wantKeepAlive => true;

  Future<void> next() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final r = await app.matches(widget.show, page + 1);
      // a finished match that a newer one pushes off the first page stays in the list
      if (mounted) setState(() { page++; older..addAll(widget.show == 'results' ? first : const [])..addAll(r.$1); more = r.$2; });
    } catch (_) {/* the line at the bottom says there is no connection */} finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tabs = DefaultTabController.of(context);
    // the lists that are not open rest
    return ListenableBuilder(listenable: tabs, builder: (_, list) => TickerMode(enabled: tabs.index == widget.at, child: list!), child: Load<(List<Match>, bool)>(
      get: () async {
        final d = await app.matches(widget.show);
        if (widget.show == 'live' && d.$1.isEmpty) {
          try {
            soon = (await app.matches('next')).$1.take(4).toList();
          } catch (_) {/* the line that nothing is live will do */}
        }
        return d;
      },
      every: (d) => Duration(seconds: widget.show == 'live' ? 10 : d.$1.any((m) => m.live) ? 15 : 120),
      show: (c, d, again) {
        first = d.$1;
        final ids = <String>{};
        final every1 = [for (final m in [...d.$1, ...older]) if (ids.add(m.code)) m];
        final kinds = <int, String>{for (final m in every1) if (m.series != null) m.series!.id: m.series!.short};
        final pick = kinds.containsKey(only) ? only : 0;
        final all = [for (final m in every1) if (pick == 0 || m.series?.id == pick) m];
        final byDay = widget.show == 'next' || widget.show == 'results';
        final days = <String, List<Match>>{};
        for (final m in all) {
          (days[byDay ? day(m.start ?? clock()) : ''] ??= []).add(m);
        }
        final every = app.config.value.ads.every;
        var n = 0; // matches since the last ad
        return PullList(again: again, id: 'm-${widget.show}', children: [
          if ((widget.show == 'next' || widget.show == 'results') && kinds.length > 1) SizedBox(
            height: 46 * MediaQuery.textScalerOf(context).scale(14) / 14,
            child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [for (final k in {0: 'All', ...kinds}.entries) Padding(padding: const EdgeInsets.only(right: 8), child: WordChip(k.value, pick == k.key, () => setState(() => only = k.key)))]),
          ),
          if (kinds.length > 1 && (widget.show == 'next' || widget.show == 'results')) const SizedBox(height: 8),
          if (all.isEmpty) Note(widget.none),
          if (all.isEmpty && widget.show == 'live' && soon.isNotEmpty) ...[const Head('Coming up'), ...matchList(soon)],
          for (final e in days.entries) ...[if (e.key.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 10, 0, 8), child: Text(e.key, style: st(18, b: true))), ...matchList(e.value), if ((n += e.value.length) >= every && (n = 0) == 0) AdPlace('list', key: ValueKey('ad-${e.key}'))],
          if (more ?? d.$2) Center(child: busy ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()) : Pill('Show more', line: true, onTap: next)),
        ]);
      },
    ));
  }
}
