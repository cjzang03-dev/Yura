// Reminders as real alarms: on the phone they ring even when Yura is closed
// (and after a restart). Uses the phone's alarm system through
// flutter_local_notifications.
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'launcher.dart' show isAndroid, isWindows;
import 'life.dart';

class Alarms {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool ready = false;

  static const _channel = AndroidNotificationDetails(
    'yura_reminders',
    'Reminders from Yura',
    channelDescription: 'Reminders and alarms Yura sets for you',
    importance: Importance.max,
    priority: Priority.high,
    category: AndroidNotificationCategory.alarm,
    fullScreenIntent: true,
    playSound: true,
    enableVibration: true,
    visibility: NotificationVisibility.public,
  );
  static const _details = NotificationDetails(android: _channel);

  Future<void> init() async {
    if (kIsWeb || !(isAndroid || isWindows)) return;
    try {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('Asia/Thimphu'));
      }
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          windows: WindowsInitializationSettings(
            appName: 'Yura',
            appUserModelId: 'Hiro.Yura.App',
            guid: '6f1c9a2e-3b7d-4e55-9a61-2c8d0f4b7e13',
          ),
        ),
      );
      ready = true;
    } catch (_) {
      ready = false;
    }
  }

  /// Asks for notification + exact-alarm permission (Android 13+/12+).
  Future<void> askPermissions() async {
    if (!ready || !isAndroid) return;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    try {
      await android?.requestNotificationsPermission();
      if (await android?.canScheduleExactNotifications() == false) await android?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  Future<void> schedule(Reminder r) async {
    if (!ready || r.at.isBefore(DateTime.now())) return;
    final when = tz.TZDateTime.from(r.at, tz.local);
    for (final mode in [AndroidScheduleMode.exactAllowWhileIdle, AndroidScheduleMode.inexactAllowWhileIdle]) {
      try {
        await _plugin.zonedSchedule(
          id: r.alarmId,
          title: '⏰ Yura',
          body: r.text,
          scheduledDate: when,
          notificationDetails: _details,
          androidScheduleMode: mode,
        );
        return;
      } catch (_) {/* exact alarms not allowed: try inexact */}
    }
  }

  Future<void> cancel(Reminder r) async {
    if (!ready) return;
    try {
      await _plugin.cancel(id: r.alarmId);
    } catch (_) {}
  }

  /// Shows a notification right now (used when Yura is open in the background).
  Future<void> showNow(String title, String body) async {
    if (!ready) return;
    try {
      await _plugin.show(id: DateTime.now().millisecondsSinceEpoch & 0x7fffffff, title: title, body: body, notificationDetails: _details);
    } catch (_) {}
  }
}
