import 'package:flutter/material.dart';

const pine = Color(0xFF0B2B26);
const field = Color(0xFF133D36);
const red = Color(0xFFC4213A);
const ball = Color(0xFFEC4A5E);
const gold = Color(0xFFF2C14E);
const mist = Color(0xFFC3D3CE);
const ink = Color(0xFF0F1F1C);

/// The colours that change between light and dark. The pine header stays the same in both.
class Pal {
  final bool dark;
  final Color bg, card, tx, mu, line, soft, hot, head, outBg;
  const Pal._(this.dark, this.bg, this.card, this.tx, this.mu, this.line, this.soft, this.hot, this.head, this.outBg);
  static const day = Pal._(false, Color(0xFFEDF1EF), Colors.white, ink, Color(0xFF52655F), Color(0xFFDDE5E1), Color(0xFFD5DFDB), red, Color(0xFFF4F7F5), Color(0xFFFBEDEF));
  static const night = Pal._(true, Color(0xFF071714), Color(0xFF0E2923), Color(0xFFEAF1EE), Color(0xFFA9BDB6), Color(0xFF1E4038), Color(0xFF24483F), Color(0xFFFF8A98), Color(0xFF12332C), Color(0xFF33232A));
  static Pal of(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? night : day;
}

TextStyle st(double size, {bool b = false, Color? c, double? h}) =>
    TextStyle(fontFamily: 'DM Sans', fontSize: size, fontWeight: b ? FontWeight.w700 : FontWeight.w400, color: c, height: h, fontFeatures: const [FontFeature.tabularFigures()]);
TextStyle big(double size, {Color? c}) => TextStyle(fontFamily: 'Anton', fontSize: size, color: c, height: 1.15);

ThemeData themeOf(Pal p) {
  final base = ThemeData(
    // The usual zoom takes a picture of both pages first, which brought the emulator down. This one only moves and fades.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: FadeUpwardsPageTransitionsBuilder()}),
    brightness: p.dark ? Brightness.dark : Brightness.light,
    fontFamily: 'DM Sans',
    colorScheme: ColorScheme.fromSeed(seedColor: pine, brightness: p.dark ? Brightness.dark : Brightness.light, primary: p.dark ? gold : pine, onPrimary: p.dark ? ink : Colors.white, surface: p.bg, onSurface: p.tx),
    scaffoldBackgroundColor: p.bg,
  );
  return base.copyWith(textTheme: base.textTheme.apply(bodyColor: p.tx, displayColor: p.tx), iconTheme: IconThemeData(color: p.tx));
}
