import 'package:timezone/timezone.dart' as tz;

/// How many days of reminders are queued ahead on platforms that can't repeat
/// a notification natively (Windows). The window is topped up whenever the
/// app starts, resumes or passes midnight, so reminders keep firing for this
/// long even if the app is never opened.
const windowsReminderDaysAhead = 30;

/// Gap between the notification ids of consecutive days of one reminder.
/// Day 0 uses the plain collection id, so a reminder scheduled by an older
/// app version is still found and replaced.
const _windowsIdStride = 1000000;

int windowsReminderId(int collectionId, int dayIndex) =>
    collectionId + dayIndex * _windowsIdStride;

/// The next [days] occurrences of [hour]:[minute] local time, one per day,
/// starting with today if that time hasn't passed yet and tomorrow otherwise.
///
/// Each is built from the calendar date rather than by adding 24 hours, so
/// the reminder stays at the same wall-clock time across daylight saving
/// changes.
List<tz.TZDateTime> upcomingDailyTimes({
  required tz.Location location,
  required tz.TZDateTime now,
  required int hour,
  required int minute,
  int days = windowsReminderDaysAhead,
}) {
  final today = tz.TZDateTime(location, now.year, now.month, now.day, hour, minute);
  final firstDayOffset = today.isBefore(now) ? 1 : 0;
  return [
    for (var i = 0; i < days; i++)
      tz.TZDateTime(
        location,
        now.year,
        now.month,
        now.day + firstDayOffset + i,
        hour,
        minute,
      ),
  ];
}
