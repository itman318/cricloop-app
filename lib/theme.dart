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
  final Color bg, card, tx, mu, line, soft, hot;
  const Pal._(this.dark, this.bg, this.card, this.tx, this.mu, this.line, this.soft, this.hot);
  static const day = Pal._(false, Color(0xFFEDF1EF), Colors.white, ink, Color(0xFF52655F), Color(0xFFDDE5E2), Color(0xFFD3DDD9), red);
  static const night = Pal._(true, Color(0xFF081A17), Color(0xFF10302A), Color(0xFFEDF1EF), Color(0xFF9FB5AE), Color(0xFF1F453D), Color(0xFF24504A), Color(0xFFFF8A98));
  static Pal of(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? night : day;
}

TextStyle st(double size, {bool b = false, Color? c, double? h}) =>
    TextStyle(fontFamily: 'DM Sans', fontSize: size, fontWeight: b ? FontWeight.w700 : FontWeight.w400, color: c, height: h, fontFeatures: const [FontFeature.tabularFigures()]);
TextStyle big(double size, {Color? c}) => TextStyle(fontFamily: 'Anton', fontSize: size, color: c, height: 1.15);

ThemeData themeOf(Pal p) {
  final base = ThemeData(
    brightness: p.dark ? Brightness.dark : Brightness.light,
    fontFamily: 'DM Sans',
    colorScheme: ColorScheme.fromSeed(seedColor: pine, brightness: p.dark ? Brightness.dark : Brightness.light, primary: p.dark ? gold : pine, onPrimary: p.dark ? ink : Colors.white, surface: p.bg, onSurface: p.tx),
    scaffoldBackgroundColor: p.bg,
  );
  return base.copyWith(textTheme: base.textTheme.apply(bodyColor: p.tx, displayColor: p.tx), iconTheme: IconThemeData(color: p.tx));
}
