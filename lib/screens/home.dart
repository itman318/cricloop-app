import 'package:flutter/material.dart' hide Badge;
import '../app.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../when.dart';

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
          builder: (_, _) => Load<(HomeData, List<Match>)>(
            tag: app.followQuery,
            get: () async {
              final h = await app.home();
              try {
                return (h, await app.following());
              } catch (_) {
                return (h, <Match>[]);
              }
            },
            every: (d) => Duration(seconds: d.$1.matches.any((m) => m.live) || d.$1.local.any((m) => m.live) ? 12 : 60),
            show: (c, d, again) => RefreshIndicator(onRefresh: again, child: _Home(d.$1, d.$2, go)),
          ),
        ),
      );
}

class _Home extends StatelessWidget {
  final HomeData h;
  final List<Match> mine;
  final void Function(int) go;
  const _Home(this.h, this.mine, this.go);

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final card = (w - 44).clamp(260.0, 340.0);
    return ListView(
      key: const PageStorageKey('home'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 28),
      children: [
        Container(
          color: pine,
          padding: const EdgeInsets.only(top: 6, bottom: 18),
          child: h.matches.isEmpty
              ? Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 4), child: Text('No matches yet. They appear here as soon as they are added.', style: st(17, c: mist)))
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final m in h.matches) Container(width: card, margin: EdgeInsets.only(right: identical(m, h.matches.last) ? 0 : 10), child: MatchTile(m, card: true))]),
                ),
        ),
        if (h.sample) Container(color: gold, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), child: Text('Sample data. These matches, players and scores are not real.', textAlign: TextAlign.center, style: st(14, b: true, c: ink))),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: edge(context)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (app.follows.isNotEmpty) ...[
              Head('Following', more: 'All', onMore: () => Navigator.pushNamed(context, '/following')),
              if (mine.isEmpty) Panel(child: Text('Nothing on right now for what you follow.', style: st(15.5, c: p.mu))) else ...matchList(mine.take(3).toList()),
            ],
            if (h.series.isNotEmpty) ...[
              Head('Series', more: 'All', onMore: () => go(3)),
              SizedBox(
                height: 50 * MediaQuery.textScalerOf(context).scale(14) / 14,
                child: ListView.separated(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, itemCount: h.series.length, separatorBuilder: (_, _) => const SizedBox(width: 8), itemBuilder: (c, i) => Material(color: p.card, borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias, child: InkWell(onTap: () => openSeries(c, h.series[i].id), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Center(child: Text(h.series[i].short, style: st(16, b: true))))))),
              ),
            ],
            if (h.news.isNotEmpty) ...[Head('News', more: 'All', onMore: () => Navigator.pushNamed(context, '/news')), for (final s in h.news.take(4)) StoryTile(s)],
            if (h.table.isNotEmpty) ...[Head('${h.tableOf!.short} table', more: 'Series', onMore: () => openSeries(context, h.tableOf!.id)), ...tableView(context, h.table)],
            if (h.local.isNotEmpty) ...[const Head('Local matches'), ...matchList(h.local)],
            const SizedBox(height: 14),
            Material(
              color: field, borderRadius: BorderRadius.circular(16), clipBehavior: Clip.antiAlias,
              child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Playing this weekend?', style: big(25, c: Colors.white)),
                const SizedBox(height: 6),
                Text('Score it ball by ball on this phone and send everyone one link.', style: st(16, c: mist)),
                const SizedBox(height: 14),
                Pill('Score a match', goldy: true, onTap: () => go(2)),
              ])),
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
      get: () => app.matches(widget.show),
      every: (d) => Duration(seconds: widget.show == 'live' ? 10 : d.$1.any((m) => m.live) ? 15 : 120),
      show: (c, d, again) {
        first = d.$1;
        final ids = <String>{};
        final all = [for (final m in [...d.$1, ...older]) if (ids.add(m.code)) m];
        final byDay = widget.show == 'next' || widget.show == 'results';
        var last = '';
        return PullList(again: again, id: 'm-${widget.show}', children: [
          if (all.isEmpty) Note(widget.none),
          for (final m in all) ...[
            if (byDay && day(m.start ?? clock()) != last) Padding(padding: const EdgeInsets.fromLTRB(4, 10, 0, 8), child: Text(last = day(m.start ?? clock()), style: st(17, b: true))),
            Padding(padding: const EdgeInsets.only(bottom: 10), child: MatchTile(m)),
          ],
          if (more ?? d.$2) Center(child: busy ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()) : Pill('Show more', line: true, onTap: next)),
        ]);
      },
    ));
  }
}
