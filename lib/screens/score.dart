import 'dart:convert';
import 'package:flutter/material.dart' hide Badge;
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../app.dart';
import '../main.dart' show screenFor;
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

class ScoreScreen extends StatelessWidget {
  const ScoreScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PineBar('Score'),
        body: ListView(padding: EdgeInsets.zero, children: [
          Ground(padding: EdgeInsets.fromLTRB(edge(context) + 4, 8, edge(context) + 4, 26), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Your match, live', style: big(38, c: Colors.white)),
            const SizedBox(height: 6),
            Text('Start a new match, or carry on one from this phone. Friends follow with one link, and it keeps working when the signal drops.', style: st(16.5, c: mist, h: 1.4)),
            const SizedBox(height: 16),
            Pill('Score a match', goldy: true, icon: Icons.add, onTap: () => openWeb(context, 'score', 'Score a match')),
          ])),
          Padding(padding: EdgeInsets.fromLTRB(edge(context), 14, edge(context), 28), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            sheet([for (final x in const [('Run a tournament', 'Fixtures, points table and knockout, made for you.', Icons.account_tree_outlined, 'tournaments'), ('My account', 'Your matches, tournaments, club and player records.', Icons.person_outline, 'account')])
              refRow(context, x.$1, x.$2, x.$3, () => openWeb(context, x.$4, x.$1))]),
            Load<(List<Match>, bool)>(wait: const SizedBox(), get: () => app.matches('local'), every: (_) => const Duration(seconds: 30), show: (c, d, _) => d.$1.isEmpty ? const SizedBox() : Column(children: [const Head('Local matches'), ...matchList(d.$1.take(10).toList())])),
          ])),
        ]),
      );
}

Widget refRow(BuildContext c, String title, String sub, IconData icon, VoidCallback onTap) => Semantics(container: true, button: true, child: InkWell(
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 14, 12, 14), child: Row(children: [
        Icon(icon, color: Pal.of(c).dark ? gold : pine, size: 26), const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: st(17, b: true)), if (sub.isNotEmpty) Text(sub, style: st(14.5, c: Pal.of(c).mu))])),
        Icon(Icons.chevron_right, color: Pal.of(c).mu),
      ])),
    ));

/// The parts of CricLoop that write to the site (scoring, tournaments, the account) run here, inside the app.
class WebScreen extends StatefulWidget {
  final String path, title;
  const WebScreen(this.path, this.title, {super.key});
  @override
  State<WebScreen> createState() => _WebScreenState();
}

class _WebScreenState extends State<WebScreen> {
  late final WebViewController web;
  late String title = widget.title;
  int done = 0;
  bool failed = false;
  bool bar = true;
  Uri get home => Uri.parse(app.site);

  @override
  void initState() {
    super.initState();
    web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('AppShare', onMessageReceived: (m) {
        try {
          final j = obj(jsonDecode(m.message));
          final t = [str(j['text']), str(j['url'])].where((s) => s.isNotEmpty).join('\n');
          final picture = str(j['image']);
          if (picture.isNotEmpty) {
            SharePlus.instance.share(ShareParams(text: t, files: [XFile.fromData(base64Decode(picture), mimeType: 'image/png')], fileNameOverrides: const ['cricloop-score.png']));
          } else if (t.isNotEmpty) {
            SharePlus.instance.share(ShareParams(text: t));
          }
        } catch (_) {/* not a share message */}
      })
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: go,
        onProgress: (n) { if (mounted) setState(() => done = n); },
        onPageStarted: (u) {
          if (!mounted) return;
          // after signing out or deleting the account the site goes to its home page: here that is the app itself
          if (Uri.tryParse(u)?.path.replaceAll(RegExp(r'/+$'), '') == home.path) {
            if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.pop(context);
            return;
          }
          setState(() { failed = false; bar = !isScorer(u); });
        },
        onPageFinished: (u) async {
          // the site asks the browser to share; inside the app the app does it
          if (!mounted) return;
          await web.runJavaScript('navigator.share=function(d){AppShare.postMessage(JSON.stringify({text:d.text||d.title||"",url:d.url||""}));return Promise.resolve();};');
          final plus = '${await web.runJavaScriptReturningResult('document.documentElement.getAttribute("data-plus") || ""')}'.replaceAll('"', '');
          if (plus.isNotEmpty) app.setPlus(plus == '1');
          final t = await web.getTitle();
          if (mounted && t != null && t.isNotEmpty && !t.startsWith('http')) setState(() => title = t.split(' | ').first);
        },
        onWebResourceError: (e) { if (mounted && (e.isForMainFrame ?? false)) setState(() => failed = true); },
      ));
    WidgetsBinding.instance.addPostFrameCallback((_) => start());
  }

  Future<void> start() async {
    await web.setBackgroundColor(Pal.of(context).bg);
    // the site leaves out its own menu for this name
    final agent = await web.getUserAgent() ?? 'Mozilla/5.0 (Linux; Android)';
    if (!mounted) return;
    await web.setUserAgent('$agent CricLoopApp/1 ${Pal.of(context).dark ? 'dark' : 'light'}');
    final own = web.platform;
    if (own is AndroidWebViewController) {
      // "Choose file" for the logo of a team or club
      await own.setOnShowFileSelector((_) async {
        try {
          final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600);
          return x == null ? <String>[] : [Uri.file(x.path).toString()];
        } catch (_) {
          return <String>[];
        }
      });
    }
    await web.setOnJavaScriptConfirmDialog((r) => ask(r.message, true));
    await web.setOnJavaScriptAlertDialog((r) => ask(r.message, false));
    await web.loadRequest(Uri.parse('${app.site}/${widget.path}?app=1'));
  }

  bool isScorer(String u) => Uri.tryParse(u)?.path.startsWith('${home.path}/scorer/') ?? false;

  Future<bool> ask(String text, bool choice) async =>
      await showDialog<bool>(context: context, builder: (c) => AlertDialog(content: Text(text, style: st(17)), actions: [if (choice) TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Cancel', style: st(16))), TextButton(onPressed: () => Navigator.pop(c, true), child: Text('OK', style: st(16, b: true)))])) ?? false;

  /// Match, series, team and player pages open as screens of the app. Other sites open outside.
  NavigationDecision go(NavigationRequest r) {
    final u = Uri.tryParse(r.url);
    if (u == null || !r.isMainFrame) return NavigationDecision.navigate;
    if (u.scheme == 'about') return NavigationDecision.navigate;
    if (!AppState.sameHost(u.host, home.host)) {
      outside(r.url);
      return NavigationDecision.prevent;
    }
    if (u.path != home.path && !u.path.startsWith('${home.path}/')) {
      outside(r.url); // the same address, but outside the folder of our site
      return NavigationDecision.prevent;
    }
    final p = u.path.length > home.path.length ? u.path.substring(home.path.length).split('/').where((s) => s.isNotEmpty).toList() : <String>[];
    if (p.isEmpty) {
      // the way home of the page: closes it, whatever pages were open in it before
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context);
      return NavigationDecision.prevent;
    }
    if (p.last == 'comments' && p.length > 2) return NavigationDecision.navigate; // the fans write on the page of the site
    if (const ['m', 'match', 'series', 'team', 'player', 'news', 'page', 'search', 'following'].contains(p[0]) && screenFor(p) != null) {
      Navigator.pushNamed(context, '/${p.join('/')}');
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  Future<void> back() async {
    if (await web.canGoBack()) {
      await web.goBack();
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) { if (!did) back(); },
        child: Scaffold(
          appBar: bar ? AppBar(backgroundColor: pine, foregroundColor: Colors.white, elevation: 0, scrolledUnderElevation: 0, titleSpacing: 0, title: Text(title, style: st(18, b: true, c: Colors.white)), leading: IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))) : null,
          backgroundColor: bar ? null : pine,
          body: SafeArea(child: failed
              ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, children: [Text('No connection', style: big(26)), const SizedBox(height: 8), Text('This page needs the internet. Check your connection and try again.', textAlign: TextAlign.center, style: st(16)), const SizedBox(height: 18), Pill('Try again', onTap: () { setState(() => failed = false); web.reload(); })])))
              : Column(children: [if (done < 100) LinearProgressIndicator(value: done / 100, minHeight: 3, color: gold, backgroundColor: field), Expanded(child: WebViewWidget(controller: web))])),
        ),
      );
}
