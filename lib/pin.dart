import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'app.dart';

/// The score in the notification bar and in the widget on the Home Screen. Android does the work (ScoreService, ScoreWidget).
class Pin {
  static const _phone = MethodChannel('cricloop/score');
  static final code = ValueNotifier<String>('');
  static bool get can => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<T?> _call<T>(String what, [Map<String, String>? a]) async {
    if (!can) return null;
    try {
      return await _phone.invokeMethod<T>(what, a);
    } catch (_) {
      return null;
    }
  }

  /// Tells Android where the site is, and asks which match stands in the bar now.
  static Future<void> start() async {
    await _call('site', {'site': app.site});
    code.value = await _call<String>('pinned') ?? '';
  }

  static Future<bool> set(String c, bool on) async {
    final ok = on ? await _call<bool>('pin', {'code': c, 'site': app.site}) ?? false : await _call<bool>('unpin') ?? false;
    if (ok) code.value = on ? c : '';
    return ok;
  }

  /// Keeps the screen of the phone on.
  static Future<void> awake(bool on) => _call('awake', {'on': on ? '1' : ''});

  static Future<bool> addWidget() async => await _call<bool>('widget') ?? false;
}
