import 'dart:async';
import 'package:flutter/material.dart' hide Badge;
import '../ads.dart';
import '../app.dart';
import '../main.dart' show OfflineLine;
import '../models.dart';
import '../reminders.dart';
import '../theme.dart';
import '../when.dart';
import '../widgets.dart';
import 'series.dart' show Framed, refTile;

class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});
  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  final older = <Story>[];
  List<Story> first = const [];
  int page = 1;
  bool? more;
  Future<void> next() async {
    try {
      final r = await app.news(page + 1);
      if (mounted) setState(() { page++; older..addAll(first)..addAll(r.$1); more = r.$2; });
    } catch (_) {/* stays as it was */}
  }
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PineBar('News'),
        body: Load<(List<Story>, bool)>(
          get: app.news, every: (_) => const Duration(minutes: 5),
          show: (c, d, again) {
            first = d.$1;
            final ids = <int>{};
            return PullList(again: again, id: 'news', children: [
              if (d.$1.isEmpty) const Note('No stories yet.'),
              sheet([for (final s in [...d.$1, ...older]) if (ids.add(s.id)) StoryTile(s)]),
              if (more ?? d.$2) Center(child: Pill('Show more', line: true, onTap: next)),
            ]);
          },
        ),
      );
}

class StoryScreen extends StatelessWidget {
  final int id;
  const StoryScreen(this.id, {super.key});
  @override
  Widget build(BuildContext context) => Load<Story>(
        get: () => app.story(id),
        show: (c, s, _) => Scaffold(
          appBar: PineBar(s.category, actions: [if (s.share.isNotEmpty) ShareButton(() => '${s.title}\n${s.share}')]),
          body: ListView(padding: EdgeInsets.fromLTRB(edge(c) + 4, 18, edge(c) + 4, 28 + MediaQuery.paddingOf(c).bottom), children: [
            Text(s.title, style: st(27, b: true, h: 1.22)),
            const SizedBox(height: 8),
            Text([ago(s.at), if (s.by.isNotEmpty) 'by ${s.by}'].join(', '), style: st(15, c: Pal.of(c).mu)),
            if (s.image.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.network(app.at(s.image), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()))),
            if (s.summary.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: Text(s.summary, style: st(18.5, c: Pal.of(c).mu, h: 1.45))),
            Blocks(s.body),
            if (s.match != null) Padding(padding: const EdgeInsets.only(top: 18), child: Column(children: matchList([s.match!]))),
            const AdPlace('story'),
          ]),
        ),
      ).framed();
}

class PageScreen extends StatelessWidget {
  final String slug;
  const PageScreen(this.slug, {super.key});
  @override
  Widget build(BuildContext context) => Load<(String, List<Block>)>(
        get: () => app.page(slug),
        show: (c, d, _) => Scaffold(appBar: PineBar(d.$1), body: ListView(padding: EdgeInsets.fromLTRB(edge(c) + 4, 10, edge(c) + 4, 28 + MediaQuery.paddingOf(c).bottom), children: [Blocks(d.$2)])),
      ).framed();
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final box = TextEditingController();
  Timer? wait;
  Found? found;
  String asked = '';
  bool failed = false;

  @override
  void dispose() {
    wait?.cancel();
    if (found != null && !found!.empty && asked.length > 2) app.seek(asked);
    box.dispose();
    super.dispose();
  }

  void typed(String s) {
    wait?.cancel();
    wait = Timer(const Duration(milliseconds: 350), () => ask(s.trim()));
    setState(() {}); // the cross to clear the box comes and goes with the text
  }

  Future<void> ask(String q) async {
    wait?.cancel();
    asked = q;
    if (q.length < 2) return setState(() { found = null; failed = false; });
    try {
      final f = await app.search(q);
      if (mounted && asked == q) setState(() { found = f; failed = false; });
    } catch (_) {
      if (mounted && asked == q) setState(() { found = null; failed = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = found;
    return Scaffold(
      appBar: PineBar('', actions: [if (box.text.isNotEmpty) IconButton(tooltip: 'Clear', icon: const Icon(Icons.close), onPressed: () { box.clear(); ask(''); })], child: TextField(
        controller: box, autofocus: true, onChanged: typed, onSubmitted: (s) => ask(s.trim()), textInputAction: TextInputAction.search, cursorColor: gold, style: st(18, c: Colors.white),
        decoration: InputDecoration(hintText: 'Team, player or series', hintStyle: st(18, c: const Color(0xFF9DB9B1)), border: InputBorder.none),
      )),
      body: PullList(children: [
        if (failed) const Note('No connection. Try again in a moment.') else if (f == null) ...[
          if (box.text.isEmpty && app.sought.isNotEmpty) ...[const Head('Recent'), sheet([for (final s in app.sought) InkWell(onTap: () { box.text = s; ask(s); setState(() {}); }, child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [Icon(Icons.history, color: Pal.of(context).mu), const SizedBox(width: 14), Expanded(child: Text(s, style: st(16.5)))])))])]
          else Note(box.text.isEmpty ? 'Search for a team, a player or a series.' : 'Type at least two letters.')
        ] else if (f.empty) Note('Nothing found for "$asked". Check the spelling or try a shorter word.') else ...[
          if (f.series.isNotEmpty) ...[const Head('Series'), sheet([for (final r in f.series) refTile(context, r, Icons.emoji_events_outlined, () => openSeries(context, r.id))])],
          if (f.teams.isNotEmpty) ...[const Head('Teams'), sheet([for (final r in f.teams) refTile(context, r, Icons.shield_outlined, () => openTeam(context, r.id))])],
          if (f.players.isNotEmpty) ...[const Head('Players'), sheet([for (final r in f.players) refTile(context, r, Icons.person_outline, () => openPlayer(context, r.id))])],
          if (f.matches.isNotEmpty) ...[const Head('Matches'), ...matchList(f.matches)],
        ],
      ]),
    );
  }
}

class FollowingScreen extends StatelessWidget {
  const FollowingScreen({super.key});

  static void remind(bool on) {
    app.setRemind(on);
    if (on) Reminders.ask();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final f = app.follows;
          const kinds = {'team': ('Teams', Icons.shield_outlined), 'series': ('Series', Icons.emoji_events_outlined), 'player': ('Players', Icons.person_outline), 'match': ('Matches', Icons.sports_cricket_outlined)};
          return Scaffold(
            appBar: const PineBar('Following'),
            bottomNavigationBar: const SafeArea(top: false, child: OfflineLine()),
            body: f.isEmpty
                ? PullList(children: [
                    const SizedBox(height: 30), Icon(Icons.favorite_border, size: 54, color: Pal.of(context).mu),
                    const Note('Tap the heart on a team, player, series or match. Its matches then show here and on Home.'),
                    Center(child: Pill('Find a team', onTap: () => Navigator.pushNamed(context, '/search'))),
                  ])
                : Load<List<Match>>(
                    tag: app.followQuery, get: app.following, every: (l) => Duration(seconds: l.any((m) => m.live) ? 12 : 90),
                    show: (c, l, again) => PullList(again: again, id: 'following', children: [
                      Panel(
                        padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                        onTap: () => remind(!app.remind),
                        child: MergeSemantics(child: Row(children: [
                          Icon(Icons.notifications_none, color: Pal.of(c).mu), const SizedBox(width: 14),
                          Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Remind me before a match', style: st(16.5, b: true)), Text('10 minutes before it starts', style: st(14, c: Pal.of(c).mu))]))),
                          Switch(value: app.remind, onChanged: remind),
                        ])),
                      ),
                      const Head('Matches'),
                      if (l.isEmpty) Panel(child: Text('Nothing on right now for what you follow.', style: st(15.5, c: Pal.of(c).mu))) else ...matchList(l),
                      for (final k in kinds.entries)
                        if (f.keys.any((x) => x.startsWith('${k.key}:'))) ...[
                          Head(k.value.$1),
                          for (final e in f.entries)
                            if (e.key.startsWith('${k.key}:'))
                              Padding(padding: const EdgeInsets.only(bottom: 8), child: Panel(
                                padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                                onTap: () => Navigator.pushNamed(c, app.placeOf(e.key)),
                                child: Row(children: [Icon(k.value.$2, color: Pal.of(c).mu), const SizedBox(width: 14), Expanded(child: Text(e.value, style: st(16.5, b: true))), IconButton(tooltip: 'Stop following ${e.value}', icon: const Icon(Icons.close), onPressed: () => app.follow(k.key, int.parse(e.key.split(':')[1]), e.value, false))]),
                              )),
                        ],
                    ]),
                  ),
          );
        },
      );
}
