import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'notification_service.dart';
import 'reminder_schedule.dart';

const _androidChannelId = 'habit_reminders';
const _androidChannelName = 'Habit reminders';
const _androidChannelDescription = 'Daily reminders for your habit collections';

const _entryChannelId = 'entry_reminders';
const _entryChannelName = 'Timed entries';
const _entryChannelDescription =
    'Reminders before tasks and events you scheduled for a time';

class LocalNotificationService implements NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  @override
  Future<void> initialize() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    try {
      final timezoneInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));
    } catch (_) {
      // Fall back to UTC rather than fail startup over a timezone lookup.
    }

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
        windows: WindowsInitializationSettings(
          appName: 'Seseragi',
          appUserModelId: 'IoGithubToastybun.Seseragi',
          guid: '2a4742ac-6fc5-4ddf-968f-0ec45d27b50e',
        ),
      ),
    );

    _initialized = true;
  }

  @override
  Future<bool> requestPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }

    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }

    // No explicit runtime permission model on this platform (e.g. Windows).
    return true;
  }

  @override
  Future<void> scheduleDailyReminder({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    Set<int>? weekdays,
  }) async {
    // Every day is the same as no restriction.
    final days = weekdays == null || weekdays.length >= 7 ? null : weekdays;

    if (defaultTargetPlatform == TargetPlatform.windows) {
      await _scheduleWindowsReminders(
        id: id,
        title: title,
        body: body,
        hour: hour,
        minute: minute,
        weekdays: days,
      );
      return;
    }

    // Replace whatever was queued before: a daily one becoming weekly, or the
    // other way round, would otherwise leave the old notifications behind.
    await cancelReminder(id);

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _androidChannelId,
        _androidChannelName,
        channelDescription: _androidChannelDescription,
      ),
      iOS: DarwinNotificationDetails(),
    );

    if (days == null) {
      // Android/iOS/macOS repeat natively at this time every day. Windows
      // can't, so it queues a window of days instead; see
      // _scheduleWindowsReminders.
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: _nextInstanceOf(hour, minute),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return;
    }

    // Some days only: one notification per day, each repeating weekly.
    for (final weekday in days) {
      await _plugin.zonedSchedule(
        id: weeklyReminderId(id, weekday),
        title: title,
        body: body,
        scheduledDate: nextWeekdayOccurrence(
          location: tz.local,
          now: tz.TZDateTime.now(tz.local),
          weekday: weekday,
          hour: hour,
          minute: minute,
        ),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  /// Windows has no repeating notifications, but scheduled toasts are handed
  /// to the OS and fire even when the app is closed. So queue the next
  /// [windowsReminderDaysAhead] days at once (one notification per day, each
  /// with its own id). CollectionRepository tops the window up whenever the
  /// app starts, resumes or passes midnight.
  Future<void> _scheduleWindowsReminders({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    Set<int>? weekdays,
  }) async {
    // Replace whatever was queued before, e.g. for an old reminder time.
    await cancelReminder(id);

    final times = upcomingDailyTimes(
      location: tz.local,
      now: tz.TZDateTime.now(tz.local),
      hour: hour,
      minute: minute,
      weekdays: weekdays,
    );
    for (var day = 0; day < times.length; day++) {
      try {
        await _plugin.zonedSchedule(
          id: windowsReminderId(id, day),
          title: title,
          body: body,
          scheduledDate: times[day],
          notificationDetails: const NotificationDetails(),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } on ArgumentError {
        // The first slot slipped into the past while scheduling; skip it.
      }
    }
  }

  @override
  Future<void> cancelReminder(int id) async {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      for (var day = 0; day < windowsReminderDaysAhead; day++) {
        await _plugin.cancel(id: windowsReminderId(id, day));
      }
      return;
    }
    await _plugin.cancel(id: id);
    for (var weekday = 1; weekday <= 7; weekday++) {
      await _plugin.cancel(id: weeklyReminderId(id, weekday));
    }
  }

  @override
  Future<void> scheduleReminderAt({
    required int id,
    required String title,
    required String body,
    required DateTime at,
  }) async {
    final when = tz.TZDateTime.from(at, tz.local);
    // Past times are an error on some platforms and pointless on all.
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;

    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: when,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _entryChannelId,
          _entryChannelName,
          channelDescription: _entryChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancelExactReminder(int id) => _plugin.cancel(id: id);

  tz.TZDateTime _nextInstanceOf(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
