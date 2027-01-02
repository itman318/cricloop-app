import 'package:flutter/material.dart' hide Badge;
import '../app.dart';
import '../pin.dart';
import '../push.dart';
import '../theme.dart';
import '../widgets.dart';
import 'fans.dart' show tell;
import 'score.dart' show refRow;

const appVersion = '1.7.0';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([app, app.config]), builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final p = Pal.of(context);
    return Scaffold(
      appBar: const PineBar('More'),
      body: PullList(id: 'more', children: [
        sheet([
        refRow(context, 'News', '', Icons.article_outlined, () => Navigator.pushNamed(context, '/news')),
        refRow(context, 'Following', 'Your teams, players and series', Icons.favorite_border, () => Navigator.pushNamed(context, '/following')),
        if (app.config.value.ranks.isNotEmpty) refRow(context, 'Rankings', 'Test, ODI and T20I', Icons.leaderboard_outlined, () => Navigator.pushNamed(context, '/rankings')),
        if (app.config.value.quiz) refRow(context, 'Daily quiz', 'Five questions, new ones every day', Icons.quiz_outlined, () => Navigator.pushNamed(context, '/quiz')),
        if (app.config.value.picks || app.config.value.quiz) refRow(context, 'Leaderboard', app.config.value.quiz ? 'Points from picks and the quiz, and your badges' : 'Who picks the most winners', Icons.how_to_vote_outlined, () => Navigator.pushNamed(context, '/leaders')),
        refRow(context, 'My account', 'Your matches, tournaments and club', Icons.person_outline, () => openWeb(context, 'account', 'My account')),
        ]),
        if (Pin.can) ...[
          const Head('On your phone'),
          sheet([
            refRow(context, 'Score on the Home Screen', 'Adds a widget that shows the match of the moment', Icons.widgets_outlined, () async {
              final ok = await Pin.addWidget();
              if (!ok && context.mounted) tell(context, 'Hold a finger on an empty part of the Home Screen, choose Widgets, then CricLoop.');
            }),
            SwitchListTile(value: app.awake, onChanged: app.setAwake, title: Text('Keep the screen on', style: st(17, b: true)), subtitle: Text('While a live match is open', style: st(14.5, c: p.mu)), activeTrackColor: p.dark ? gold : pine),
            if (Push.on) for (final k in const [('start', 'Toss and start'), ('wkt', 'Wickets and milestones'), ('res', 'Results')])
              SwitchListTile(value: app.tellKinds.contains(k.$1), onChanged: (v) => app.setTell(k.$1, v), title: Text(k.$2, style: st(17, b: true)), subtitle: Text('Notifications for what you follow', style: st(14.5, c: p.mu)), activeTrackColor: p.dark ? gold : pine),
          ]),
        ],
        const Head('Look'),
        Panel(child: Row(children: [
          for (final t in const [(ThemeMode.system, 'Phone'), (ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark')])
            Expanded(child: Semantics(selected: app.theme == t.$1, button: true, child: Material(color: app.theme == t.$1 ? (p.dark ? gold : pine) : Colors.transparent, borderRadius: BorderRadius.circular(12), clipBehavior: Clip.antiAlias, child: InkWell(onTap: () => app.setTheme(t.$1), child: Padding(padding: const EdgeInsets.symmetric(vertical: 13), child: Text(t.$2, textAlign: TextAlign.center, style: st(16, b: true, c: app.theme == t.$1 ? (p.dark ? ink : Colors.white) : p.tx))))))),
        ])),
        const Head('About'),
        sheet([
        refRow(context, 'About CricLoop', '', Icons.info_outline, () => Navigator.pushNamed(context, '/page/about')),
        refRow(context, 'Privacy', '', Icons.lock_outline, () => Navigator.pushNamed(context, '/page/privacy')),
        refRow(context, 'Terms', '', Icons.description_outlined, () => Navigator.pushNamed(context, '/page/terms')),
        if (!app.fixedSite) refRow(context, 'Website address', Uri.parse(app.site).host, Icons.link, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SiteScreen()))),
        ]),
        Note('CricLoop $appVersion'),
      ]),
    );
  }
}

/// Test builds only: asks where the CricLoop site is, checks it and remembers it.
class SiteScreen extends StatefulWidget {
  const SiteScreen({super.key});
  @override
  State<SiteScreen> createState() => _SiteScreenState();
}

class _SiteScreenState extends State<SiteScreen> {
  late final box = TextEditingController(text: app.site);
  String say = '';
  bool busy = false;
  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  Future<void> check() async {
    final s = AppState.cleanSite(box.text);
    if (s == null) return setState(() => say = 'That does not look like a website address. Example: cricloop.com');
    setState(() { busy = true; say = 'Checking the address…'; });
    final back = Navigator.of(context);
    try {
      final found = await app.findSite(s);
      if (!mounted) return;
      if (found != null) {
        app.setSite(found);
        if (back.canPop()) back.popUntil((x) => x.isFirst);
        return;
      }
      setState(() { busy = false; say = 'A website answers there, but it is not CricLoop version 1.4 or newer.'; });
    } catch (_) {
      if (mounted) setState(() { busy = false; say = 'Nothing answers at that address. Check the spelling, your connection, and that the site opens with https.'; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: pine,
        body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(width: 78, height: 76, child: CustomPaint(painter: MarkPainter())),
          const SizedBox(height: 22),
          Text('Where is your CricLoop site?', style: big(33, c: Colors.white)),
          const SizedBox(height: 8),
          Text('Type the address of the website. You do this once on this phone.', style: st(17, c: mist)),
          const SizedBox(height: 24),
          TextField(
            controller: box, keyboardType: TextInputType.url, autocorrect: false, textInputAction: TextInputAction.go, onSubmitted: (_) => check(), style: st(18, c: Colors.white), cursorColor: gold,
            decoration: InputDecoration(labelText: 'Website address', labelStyle: st(16, c: mist), hintText: 'cricloop.com', hintStyle: st(18, c: const Color(0xFF8FA8A1)), filled: true, fillColor: field, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: gold, width: 2))),
          ),
          if (say.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Semantics(liveRegion: true, child: Text(say, style: st(16, b: true, c: gold)))),
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, child: Pill('Open CricLoop', goldy: true, onTap: busy ? null : check)),
        ])))),
      );
}
