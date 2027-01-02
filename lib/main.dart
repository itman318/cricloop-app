import 'package:flutter/material.dart' hide Badge;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'pin.dart';
import 'push.dart';
import 'reminders.dart';
import 'screens/browse.dart';
import 'screens/fans.dart';
import 'screens/home.dart';
import 'screens/match.dart';
import 'screens/more.dart';
import 'screens/score.dart';
import 'screens/series.dart';
import 'theme.dart';
import 'widgets.dart' show groundPicture;
import 'screens/play.dart';

final navigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  app = AppState(await SharedPreferences.getInstance());
  groundPicture.resolve(ImageConfiguration.empty);
  runApp(const CricLoop());
  void open(String path) => navigator.currentState?.pushNamed(path);
  Reminders.start(open);
  await app.readConfig();
  Push.start(open);
  Pin.start();
  app.seen(page: true);
  watchConfig();
  var last = DateTime.now(), looked = last;
  AppLifecycleListener(onResume: () {
    Pin.start();
    final now = DateTime.now();
    if (now.difference(looked).inMinutes < 2) return;
    looked = now;
    app.readConfig().then((_) {
      if (now.difference(last).inMinutes < 30) return;
      last = now;
      app.seen(page: true);
    });
  });
}

/// The first start without a signal: votes, comments and the rest come as soon as the site answers, not at the next start.
void watchConfig() {
  var busy = false;
  app.offline.addListener(() async {
    if (app.offline.value || app.config.value.on || busy) return;
    busy = true;
    await app.readConfig();
    busy = false;
  });
}

class CricLoop extends StatelessWidget {
  final Widget? home;
  const CricLoop({super.key, this.home});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) => MaterialApp(
          title: 'CricLoop', debugShowCheckedModeBanner: false, navigatorKey: navigator,
          theme: themeOf(Pal.day), darkTheme: themeOf(Pal.night), themeMode: app.theme,
          onGenerateRoute: route,
          onGenerateInitialRoutes: (first) {
            final link = app.site.isEmpty || first == '/' ? null : route(RouteSettings(name: first));
            return [MaterialPageRoute(builder: (_) => home ?? const Start()), ?link];
          },
          builder: (c, w) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.light, statusBarBrightness: Brightness.dark, systemNavigationBarColor: Colors.transparent, systemNavigationBarIconBrightness: Pal.of(c).dark ? Brightness.light : Brightness.dark),
            child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.35, child: Sideways(w!)),
          ),
        ),
      );
}

/// On a turned phone the camera and the buttons are at the sides: stay clear of them.
class Sideways extends StatelessWidget {
  final Widget child;
  const Sideways(this.child, {super.key});
  @override
  Widget build(BuildContext context) => ColoredBox(color: pine, child: SafeArea(top: false, bottom: false, child: child));
}

/// Every screen by its address, so links from the site and from WhatsApp open the same screens.
Route<dynamic>? route(RouteSettings s) {
  final u = Uri.tryParse(s.name ?? '');
  var p = u == null ? const <String>[] : u.pathSegments.where((x) => x.isNotEmpty).toList();
  // a link from a site that lives in a folder, such as example.com/cricket/m/abc123
  final folder = app.site.isEmpty ? const <String>[] : Uri.parse(app.site).pathSegments;
  if (u != null && u.hasAuthority && folder.isNotEmpty && p.length > folder.length && p.take(folder.length).join('/') == folder.join('/')) p = p.sublist(folder.length);
  final screen = p.isEmpty ? null : screenFor(p, s.arguments);
  return screen == null ? null : MaterialPageRoute(settings: s, builder: (_) => screen);
}

Widget? screenFor(List<String> p, [Object? args]) {
  final a = p.length > 1 ? p[1] : '';
  final id = int.tryParse(RegExp(r'^\d+').stringMatch(a) ?? '') ?? 0;
  switch (p[0]) {
    case 'm':
      return RegExp(r'^[a-z0-9]{4,12}$').hasMatch(a) ? MatchScreen(a) : null;
    case 'match':
      return id > 0 ? MatchByNumber(id) : null;
    case 'series':
      return id > 0 ? SeriesScreen(id) : null;
    case 'team':
      return id > 0 ? TeamScreen(id) : null;
    case 'player':
      return id > 0 ? PlayerScreen(id) : null;
    case 'news':
      return id > 0 ? StoryScreen(id) : const NewsScreen();
    case 'page':
      return a.isEmpty ? null : PageScreen(a);
    case 'search':
      return const SearchScreen();
    case 'rankings':
      return const RankingsScreen();
    case 'leaders':
      return const LeadersScreen();
    case 'quiz':
      return const QuizScreen();
    case 'compare':
      final two = RegExp(r'^(\d{1,9})-(\d{1,9})$').firstMatch(a);
      return two != null ? DuelScreen(int.parse(two[1]!), int.parse(two[2]!)) : id > 0 ? RivalScreen(id) : null;
    case 'following':
      return const FollowingScreen();
    case 'web':
      return args is (String, String) ? WebScreen(args.$1, args.$2) : null;
  }
  return null;
}

/// The app, or the question where the site is when nobody has said so yet.
class Start extends StatelessWidget {
  const Start({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app, builder: (_, _) => app.site.isEmpty ? const SiteScreen() : Shell(key: ValueKey(app.site)));
}

class Shell extends StatefulWidget {
  final int start;
  const Shell({super.key, this.start = 0});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late int at = widget.start;
  late final opened = {widget.start};
  void go(int i) => setState(() { at = i; opened.add(i); });

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final tabs = [HomeScreen(go), const MatchesScreen(), const ScoreScreen(), const SeriesListScreen(), const MoreScreen()];
    const items = [('Home', Icons.home_outlined, Icons.home), ('Matches', Icons.sports_cricket_outlined, Icons.sports_cricket), ('Score', Icons.add_circle_outline, Icons.add_circle), ('Series', Icons.emoji_events_outlined, Icons.emoji_events), ('More', Icons.menu, Icons.menu)];
    return PopScope(
      canPop: at == 0,
      onPopInvokedWithResult: (did, _) { if (!did) go(0); },
      child: Scaffold(
        body: Stack(children: [for (var i = 0; i < tabs.length; i++) if (opened.contains(i)) Positioned.fill(child: Offstage(offstage: i != at, child: TickerMode(enabled: i == at, child: tabs[i])))]),
        bottomNavigationBar: Material(
          color: p.card,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const OfflineLine(),
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
              padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
              child: Row(children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(child: Semantics(selected: i == at, button: true, child: InkWell(onTap: () => go(i), child: Container(padding: const EdgeInsets.fromLTRB(0, 7, 0, 8), decoration: BoxDecoration(border: Border(top: BorderSide(width: 3, color: i == at ? (p.dark ? gold : red) : Colors.transparent))), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(i == at ? items[i].$3 : items[i].$2, size: 25, color: i == at ? (p.dark ? gold : pine) : p.mu),
                    const SizedBox(height: 3),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(items[i].$1, style: st(13, b: i == at, c: i == at ? (p.dark ? gold : pine) : p.mu))),
                  ]))))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Says so when the scores on the screen may be old.
class OfflineLine extends StatelessWidget {
  const OfflineLine({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: app.offline,
        builder: (_, off, _) => off ? Container(width: double.infinity, color: gold, padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14), child: Text('No connection. Scores may be old.', textAlign: TextAlign.center, style: st(14, b: true, c: ink))) : const SizedBox.shrink(),
      );
}
