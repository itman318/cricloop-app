import 'dart:ui' as ui;
import 'package:flutter/material.dart' hide Badge;
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../when.dart';
import 'fans.dart' show tell;
import 'figures.dart';

/// The score as a picture for WhatsApp and the others, with a look at it first.
void sharePicture(BuildContext context, FullMatch m, String words) => showModalBottomSheet<void>(
      context: context, isScrollControlled: true, backgroundColor: Pal.of(context).bg, showDragHandle: true,
      builder: (_) => _Sheet(m, words),
    );

class _Sheet extends StatefulWidget {
  final FullMatch m;
  final String words;
  const _Sheet(this.m, this.words);
  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  final frame = GlobalKey();
  bool busy = false;

  Future<void> picture() async {
    setState(() => busy = true);
    try {
      final box = frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await box.toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await SharePlus.instance.share(ShareParams(text: widget.words, files: [XFile.fromData(png!.buffer.asUint8List(), mimeType: 'image/png')], fileNameOverrides: const ['cricloop-score.png']));
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        tell(context, 'The picture could not be made. Share the link instead.');
      }
    }
  }

  void link() {
    SharePlus.instance.share(ShareParams(text: widget.words));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => SafeArea(top: false, child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          FittedBox(fit: BoxFit.scaleDown, child: ClipRRect(borderRadius: BorderRadius.circular(16), child: RepaintBoundary(key: frame, child: ScorePicture(widget.m)))),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: Pill(busy ? 'One moment…' : 'Share the picture', icon: Icons.image_outlined, onTap: busy ? null : picture)),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: Pill('Share the link only', icon: Icons.link, line: true, onTap: link)),
        ]),
      ));
}

/// 360 by what it needs, the same on every phone: the size of the letters in the phone's settings does not change it.
class ScorePicture extends StatelessWidget {
  final FullMatch m;
  const ScorePicture(this.m, {super.key});
  @override
  Widget build(BuildContext context) {
    final best = stars(m).take(4).toList();
    return MediaQuery.withNoTextScaling(child: Material(color: pine, child: SizedBox(width: 360, child: Ground(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Logo(), const Spacer(), Tag(m)]),
        const SizedBox(height: 14),
        Text([if (m.series != null) m.series!.name, m.where].where((s) => s.isNotEmpty).join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: st(14, c: mist)),
        const SizedBox(height: 12),
        for (final t in [m.a, m.b]) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
          Badge(t, size: 42), const SizedBox(width: 12),
          Expanded(child: Text(t.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: st(19, b: true, c: t.lost ? mist : Colors.white))),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (t.score.isNotEmpty) Text(t.score, style: big(t.score.length > 7 ? 24 : 34, c: t.lost ? mist : Colors.white)) else if (!m.upcoming) Text('Yet to bat', style: st(14, c: mist)),
            if (t.overs.isNotEmpty) Text('${t.overs} overs', style: st(13, c: mist)),
          ]),
        ])),
        const SizedBox(height: 10),
        Text(matchNote(m), style: st(18, b: true, c: gold)),
        if (best.isNotEmpty) ...[
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: Color(0xFF2F5F55))),
          for (final x in best) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [
            Expanded(child: Text(x.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: st(15, c: Colors.white))),
            Text(x.$4, style: st(15, b: true, c: Colors.white)),
          ])),
        ],
        if (m.upcoming) Padding(padding: const EdgeInsets.only(top: 4), child: Countdown(m.start, st(15, c: mist), before: 'Starts in ')),
        const SizedBox(height: 12),
        Text(m.live ? 'At ${clockTime(clockNow())}' : 'Live cricket scores, ball by ball', style: st(13, c: mist)),
      ]),
    ))));
  }
}
