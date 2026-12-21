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

/// Notification id for one weekday of a habit that repeats weekly on Android,
/// iOS and macOS (a habit that runs only some days needs one repeating
/// notification per day). Far from the ids above and from entry reminders.
int weeklyReminderId(int collectionId, int weekday) =>
    collectionId + weekday * 100000000;

/// The next time it is [hour]:[minute] on [weekday] (1 = Monday), at or after
/// [now]'s next such moment, built from calendar dates so daylight saving
/// can't shift it.
tz.TZDateTime nextWeekdayOccurrence({
  required tz.Location location,
  required tz.TZDateTime now,
  required int weekday,
  required int hour,
  required int minute,
}) {
  var day = tz.TZDateTime(location, now.year, now.month, now.day, hour, minute);
  while (day.weekday != weekday || !day.isAfter(now)) {
    day = tz.TZDateTime(
      location,
      day.year,
      day.month,
      day.day + 1,
      hour,
      minute,
    );
  }
  return day;
}

/// The occurrences of [hour]:[minute] local time within the next [days] days,
/// one per day, starting with today if that time hasn't passed yet and
/// tomorrow otherwise. With [weekdays] (1 = Monday), only those weekdays.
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
  Set<int>? weekdays,
}) {
  final today = tz.TZDateTime(
    location,
    now.year,
    now.month,
    now.day,
    hour,
    minute,
  );
  final firstDayOffset = today.isBefore(now) ? 1 : 0;
  return [
    for (var i = 0; i < days; i++)
      if (weekdays == null ||
          weekdays.contains(
            tz.TZDateTime(
              location,
              now.year,
              now.month,
              now.day + firstDayOffset + i,
            ).weekday,
          ))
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
