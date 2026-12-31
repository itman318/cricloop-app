import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as zone;
import 'app.dart';
import 'models.dart';
import 'theme.dart';
import 'when.dart';

/// "Pakistan v New Zealand. Starts at 7:30 PM", ten minutes before, for what the person follows.
/// Booked with the phone itself, so it comes without the internet and with the app closed.
class Reminders {
  static final _phone = FlutterLocalNotificationsPlugin();
  static const before = Duration(minutes: 10);
  static bool _ready = false;
  static Timer? _soon;
  static AppLifecycleListener? _life;

  static Future<void> start(void Function(String path) open) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      zones.initializeTimeZones();
      void tapped(NotificationResponse? r) {
        final code = r?.payload ?? '';
        if (code.isNotEmpty) open(code.startsWith('/') ? code : '/m/$code');
      }

      await _phone.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('ic_note')), onDidReceiveNotificationResponse: tapped);
      _ready = true;
      // the messages of the site come in here while the app is closed
      await _phone.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(const AndroidNotificationChannel('scores', 'Scores', description: 'Toss, wickets and results of what you follow', importance: Importance.high));
      final first = await _phone.getNotificationAppLaunchDetails();
      if (first?.didNotificationLaunchApp ?? false) tapped(first?.notificationResponse);
      app.addListener(later);
      _life = AppLifecycleListener(onResume: later);
      later();
    } catch (e) {
      debugPrint('reminders: $e');
    }
  }

  static void stop() => _life?.dispose();

  static Future<void> ask() async {
    if (!_ready || !app.remind) return;
    try {
      await _phone.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    } catch (_) {/* the person can still turn it on in the phone's settings */}
  }

  /// A message of the site that comes while the app is open.
  static Future<void> show(String title, String body, String path) async {
    if (!_ready) return;
    try {
      await _phone.show(id: number('$path$title'), title: title, body: body, payload: path, notificationDetails: const NotificationDetails(android: AndroidNotificationDetails('scores', 'Scores', importance: Importance.high, priority: Priority.high, color: red)));
    } catch (_) {/* the score on the screen says it too */}
  }

  static void later() {
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), book);
  }

  /// The matches to remind about: at most 40, and only those that start later than the reminder.
  static List<Match> wanted(List<Match> all, DateTime now) =>
      [for (final m in all) if (m.upcoming && m.start != null && m.start!.subtract(before).isAfter(now)) m].take(40).toList();

  /// Says the time and not "in 10 minutes": a phone that saves its battery may show it a little later.
  static String words(Match m) => ['Starts at ${clockTime(m.start!)}', if (m.series != null) m.series!.name].join('. ');

  static int number(String code) => code.codeUnits.fold(7, (a, c) => (a * 31 + c) & 0x3fffffff);

  static Future<void> book() async {
    if (!_ready || app.site.isEmpty) return;
    try {
      final on = app.remind && app.follows.isNotEmpty;
      final list = on ? wanted(await app.following(), DateTime.now()) : const <Match>[];
      if (on && app.offline.value) return; // keep what is booked
      final keep = {for (final m in list) number(m.code)};
      for (final p in await _phone.pendingNotificationRequests()) {
        if (!keep.contains(p.id)) await _phone.cancel(id: p.id);
      }
      for (final m in list) {
        await _phone.zonedSchedule(
          id: number(m.code), title: m.name, body: words(m), payload: m.code,
          scheduledDate: zone.TZDateTime.from(m.start!.subtract(before), zone.UTC),
          notificationDetails: const NotificationDetails(android: AndroidNotificationDetails('start', 'Match reminders', channelDescription: 'Ten minutes before a match you follow', importance: Importance.high, priority: Priority.high, color: red)),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('reminders: $e');
    }
  }
}
