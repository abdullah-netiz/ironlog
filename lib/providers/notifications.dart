import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/constants/defaults.dart';
import '../models/reminder.dart';
import 'preferences.dart';

/// Reminders. Nothing here may stop the app: every failure is logged and leaves
/// notifications switched off.
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Timer? _timer;
  List<Reminder> _reminders = const [];
  DateTime _checkedUntil = DateTime.now();
  Future<void> _queue = Future.value();

  bool get available => _ready;

  String get explanation => !_ready
      ? 'Notifications are not available on this system'
      : Platform.isLinux
      ? 'On Linux, reminders appear only while IRONLOG is open'
      : 'Reminders may arrive a few minutes late to save battery';

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      'Reminders',
      channelDescription: 'Weigh-ins, workouts, meals and weekly reviews',
      importance: Importance.high,
      priority: Priority.high,
    ),
    linux: LinuxNotificationDetails(),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> initialize() async {
    try {
      if (Platform.isAndroid) {
        tzdata.initializeTimeZones();
        await _useDeviceTimezone();
      }
      await _plugin
          .initialize(
            settings: InitializationSettings(
              android: const AndroidInitializationSettings('ic_notification'),
              linux: LinuxInitializationSettings(
                defaultActionName: 'Open ${AppInfo.name}',
                defaultIcon: ThemeLinuxIcon('app.ironlog'),
              ),
            ),
          )
          .timeout(const Duration(seconds: 5));
      _ready = true;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
    }
  }

  Future<void> _useDeviceTimezone() async {
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (e) {
      debugPrint('Unknown timezone, using UTC offsets: $e');
    }
  }

  /// Asks only when a reminder is switched on. True when allowed.
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    if (!Platform.isAndroid) return true;
    try {
      return await _android?.requestNotificationsPermission() ?? false;
    } catch (e) {
      debugPrint('Permission request failed: $e');
      return false;
    }
  }

  Future<bool> showTest() async => _show(
    999,
    'IRONLOG reminders work',
    'This is what a reminder looks like.',
  );

  Future<bool> _show(int id, String title, String body) async {
    if (!_ready) return false;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details,
      );
      return true;
    } catch (e) {
      debugPrint('Notification failed: $e');
      return false;
    }
  }

  /// Makes what is scheduled match [reminders]. Calls run one at a time so two
  /// quick changes cannot interleave.
  Future<void> apply(List<Reminder> reminders) =>
      _queue = _queue.then((_) => _apply(reminders));

  Future<void> _apply(List<Reminder> reminders) async {
    if (!_ready) return;
    _reminders = reminders;
    if (Platform.isAndroid) {
      try {
        await _plugin.cancelAllPendingNotifications();
        for (final r in reminders.where((r) => r.active)) {
          for (final day in r.weekdays) {
            await _plugin.zonedSchedule(
              id: r.notificationId(day),
              title: r.kind.title,
              body: r.kind.body,
              scheduledDate: _next(r, day),
              notificationDetails: _details,
              // Inexact timing needs no special alarm permission.
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            );
          }
        }
      } catch (e) {
        debugPrint('Scheduling failed: $e');
      }
      return;
    }
    _timer?.cancel();
    _checkedUntil = DateTime.now();
    if (reminders.any((r) => r.active)) {
      _timer = Timer.periodic(const Duration(seconds: 15), (_) => _poll());
    }
  }

  void _poll() {
    final now = DateTime.now();
    for (final r in remindersDue(_reminders, _checkedUntil, now)) {
      unawaited(
        _show(r.notificationId(now.weekday), r.kind.title, r.kind.body),
      );
    }
    _checkedUntil = now;
  }

  static tz.TZDateTime _next(Reminder r, int weekday) {
    final now = tz.TZDateTime.now(tz.local);
    for (var i = 0; i <= 7; i++) {
      final at = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + i,
        r.hour,
        r.minute,
      );
      if (at.weekday == weekday && at.isAfter(now)) return at;
    }
    throw StateError('No upcoming weekday $weekday');
  }

  void dispose() => _timer?.cancel();
}

/// Created in main() so that it is initialised before the first screen.
final notificationsProvider = Provider<NotificationService>((ref) {
  final service = NotificationService();
  ref.onDispose(service.dispose);
  return service;
});

/// Reschedules only when a reminder changes, not on every preference.
final reminderSyncProvider = Provider<void>((ref) {
  final encoded = ref.watch(
    preferencesProvider.select(
      (p) => p.reminders.map((r) => r.encode()).join(';'),
    ),
  );
  debugPrint('Reminders: $encoded');
  unawaited(
    ref
        .read(notificationsProvider)
        .apply(ref.read(preferencesProvider).reminders),
  );
});
