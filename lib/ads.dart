import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'app.dart';
import 'fans.dart';
import 'theme.dart';
import 'widgets.dart';

/// Google's ads start only when the site has turned them on, and after the question about consent where the law asks for it.
class Ads {
  static Future<bool>? _ready;
  static int turn = can ? Random().nextInt(1000) : 0; // so that the same sponsor is not always first after a start
  static final _seen = <int>{};
  static bool get can => !kIsWeb && defaultTargetPlatform == TargetPlatform.android && !const bool.fromEnvironment('FLUTTER_TEST');

  static Future<bool> ready() => _ready ??= _start();
  static Future<bool> _start() async {
    try {
      var answered = false;
      final asked = Completer<void>();
      ConsentInformation.instance.requestConsentInfoUpdate(ConsentRequestParameters(), () async {
        answered = true;
        await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
        if (!asked.isCompleted) asked.complete();
      }, (_) { if (!asked.isCompleted) asked.complete(); });
      await asked.future.timeout(const Duration(seconds: 90), onTimeout: () {});
      if (!await ConsentInformation.instance.canRequestAds()) {
        if (!answered) _ready = null; // Google was out of reach, so nobody has been asked yet
        return false;
      }
      await MobileAds.instance.initialize();
      return true;
    } catch (_) {
      _ready = null; // the next place for an ad tries again
      return false;
    }
  }

  /// Counted once for each time the app is opened.
  static void seen(int id) {
    if (_seen.add(id)) app.seen(ads: [id]);
  }
}

/// A place for an ad: a sponsor of the site first, then Google. Nothing at all when there is none.
class AdPlace extends StatefulWidget {
  final String slot;
  const AdPlace(this.slot, {super.key});
  @override
  State<AdPlace> createState() => _AdPlaceState();
}

class _AdPlaceState extends State<AdPlace> {
  late final int turn = Ads.turn++;
  OwnAd? own;
  BannerAd? banner;
  bool shown = false, asked = false, late = false;
  Timer? look;

  @override
  void initState() {
    super.initState();
    app.config.addListener(fill); // a cold start can show this page before the site has said what is on
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    fill();
    late = true;
  }

  void fill() {
    if (!mounted || asked || !app.showAds) return;
    asked = true;
    final first = !late;
    final plan = app.config.value.ads;
    own = plan.pick(widget.slot, turn);
    if (own != null) {
      if (!first) setState(() {});
      look = Timer(const Duration(seconds: 1), () { if (mounted) Ads.seen(own!.id); });
      return;
    }
    final unit = plan.unit(widget.slot);
    if (unit.isNotEmpty && Ads.can) load(unit, (MediaQuery.sizeOf(context).width - 2 * edge(context)).truncate());
  }

  Future<void> load(String unit, int width) async {
    if (!await Ads.ready() || !mounted) return;
    final ad = BannerAd(
      adUnitId: unit, request: const AdRequest(), size: AdSize.getInlineAdaptiveBannerAdSize(width, 120),
      listener: BannerAdListener(onAdLoaded: (_) { if (mounted) setState(() => shown = true); }, onAdFailedToLoad: (a, _) { a.dispose(); banner = null; }),
    );
    banner = ad;
    await ad.load();
  }

  @override
  void dispose() {
    app.config.removeListener(fill);
    look?.cancel();
    banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context), a = own, b = banner;
    if (a == null && (b == null || !shown)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Ad', style: st(12.5, c: p.mu)),
        const SizedBox(height: 4),
        if (a != null) SponsorCard(a) else Center(child: FutureBuilder<AdSize?>(future: b!.getPlatformAdSize(), builder: (_, s) => SizedBox(width: (s.data?.width ?? b.size.width).toDouble(), height: (s.data?.height ?? 60).toDouble(), child: AdWidget(ad: b)))),
      ]),
    );
  }
}

class SponsorCard extends StatelessWidget {
  final OwnAd a;
  const SponsorCard(this.a, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Semantics(button: true, label: 'Ad: ${a.title.isEmpty ? a.name : a.title}', excludeSemantics: true, child: Panel(padding: EdgeInsets.zero, onTap: () => outside(a.url), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (a.image.isNotEmpty) ConstrainedBox(constraints: const BoxConstraints(maxHeight: 150), child: Image.network(app.at(a.image), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())),
      if (a.title.isNotEmpty || a.text.isNotEmpty || a.button.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 11, 12, 11), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [if (a.title.isNotEmpty) Text(a.title, style: st(16, b: true)), if (a.text.isNotEmpty) Text(a.text, style: st(14, c: p.mu))])),
        if (a.button.isNotEmpty) Container(margin: const EdgeInsets.only(left: 12), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9), decoration: BoxDecoration(color: p.dark ? gold : pine, borderRadius: BorderRadius.circular(8)), child: Text(a.button, style: st(14, b: true, c: p.dark ? ink : Colors.white))),
      ])),
    ])));
  }
}

/// "Presented by" on the green part of a match or a series.
class PresentedBy extends StatelessWidget {
  final Sponsor? s;
  const PresentedBy(this.s, {super.key});
  @override
  Widget build(BuildContext context) {
    final x = s;
    if (x == null || x.name.isEmpty || !app.showAds) return const SizedBox.shrink();
    return Semantics(button: x.url.isNotEmpty, child: InkWell(onTap: x.url.startsWith('http') ? () => outside(x.url) : null, child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(mainAxisSize: MainAxisSize.min, children: [
      Text('Presented by', style: st(13.5, c: mist)), const SizedBox(width: 9),
      if (x.logo.isEmpty) Flexible(child: Text(x.name, style: st(15, b: true, c: Colors.white))) else Container(height: 28, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)), child: Image.network(app.at(x.logo), fit: BoxFit.contain, errorBuilder: (_, _, _) => Text(x.name, style: st(14, b: true, c: ink)))),
    ]))));
  }
}
