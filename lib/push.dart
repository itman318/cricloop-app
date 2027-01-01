import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'app.dart';
import 'reminders.dart';

/// Toss, wickets and results the moment they happen, also with the app closed. Firebase carries them when the site
/// has a Firebase project. The phone follows topics: the site never learns who follows what.
class Push {
  static bool _on = false;
  static Timer? _soon;
  static void Function(String path)? _open;
  static bool get on => _on;
  static String _project = '';
  static bool _working = false, _again = false, _forget = false;
  /// Joins or leaves one topic. Tests put their own in.
  static Future<void> Function(String topic, bool join) carry = (t, join) => join ? FirebaseMessaging.instance.subscribeToTopic(t) : FirebaseMessaging.instance.unsubscribeFromTopic(t);

  static Future<void> start(void Function(String path) open) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _open = open;
    app.config.addListener(_begin);
    await _begin();
  }

  static Future<void> _begin() async {
    final c = app.config.value.push;
    if (['key', 'app', 'sender', 'project'].any((k) => (c[k] ?? '').isEmpty)) return;
    final now = jsonEncode(c), was = app.prefs.getString('push') ?? '';
    if (_on && now == _project) return;
    if (now != was) {
      app.prefs.setString('push', now); // the Android side reads it, so messages also come when the app is closed
      if (was.isNotEmpty) app.prefs.remove('topics'); // another Firebase project knows nothing of the topics of the last one
    }
    if (_on || (was.isNotEmpty && now != was)) { // this run of the app stays with the old project: the next one starts with the new
      _on = false;
      return;
    }
    _on = true;
    _project = now;
    try {
      await Firebase.initializeApp(options: FirebaseOptions(apiKey: c['key']!, appId: c['app']!, messagingSenderId: c['sender']!, projectId: c['project']!));
      final m = FirebaseMessaging.instance;
      FirebaseMessaging.onMessage.listen((x) {
        final n = x.notification;
        if (n != null) Reminders.show(n.title ?? '', n.body ?? '', '${x.data['url'] ?? ''}');
      });
      void tapped(RemoteMessage? x) {
        final u = '${x?.data['url'] ?? ''}';
        if (u.startsWith('/') && u.length > 1) _open?.call(u);
      }
      FirebaseMessaging.onMessageOpenedApp.listen(tapped);
      tapped(await m.getInitialMessage());
      m.onTokenRefresh.listen((_) { // Google gave this phone a new number: join everything again
        _forget = true;
        later();
      });
      app.addListener(later);
      later();
    } catch (e) {
      debugPrint('push: $e');
      _on = false;
    }
  }

  static void later() {
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 3), sync);
  }

  /// The topics for what is followed: "t12.wkt" is the wickets of team 12.
  static Set<String> topics(Iterable<String> follows, Set<String> kinds, {bool on = true}) => !on ? {} : {
        'news',
        for (final f in follows)
          if (const {'match': 'm', 'team': 't', 'series': 's', 'player': 'p'}[f.split(':').first] case final String k)
            for (final x in kinds) '$k${f.split(':').last}.$x',
      };

  static Future<void> sync() async {
    if (_on) await settle(() => topics(app.follows.keys, app.tellKinds, on: app.remind));
  }

  /// One round at a time: a change in the middle of a slow round gets a round of its own after it.
  static Future<void> settle(Set<String> Function() wanted) async {
    _again = true;
    if (_working) return;
    _working = true;
    try {
      while (_again) {
        _again = false;
        final want = wanted(), had = _forget ? <String>{} : (app.prefs.getStringList('topics') ?? const []).toSet();
        _forget = false;
        final now = {...had};
        try {
          for (final t in had.difference(want)) {
            await carry(t, false);
            now.remove(t);
          }
          for (final t in want.difference(had)) {
            await carry(t, true);
            now.add(t);
          }
        } catch (_) {/* the next change or start goes on from here */}
        await app.prefs.setStringList('topics', now.toList());
      }
    } finally {
      _working = false;
    }
  }
}
