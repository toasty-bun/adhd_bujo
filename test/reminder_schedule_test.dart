import 'package:adhd_bujo/services/reminder_schedule.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  late tz.Location newYork;

  setUpAll(() {
    tz_data.initializeTimeZones();
    newYork = tz.getLocation('America/New_York');
  });

  List<tz.TZDateTime> times(
    tz.TZDateTime now, {
    int hour = 8,
    int minute = 30,
    int days = 5,
  }) =>
      upcomingDailyTimes(
        location: newYork,
        now: now,
        hour: hour,
        minute: minute,
        days: days,
      );

  test('starts today when the time has not passed yet', () {
    final result = times(tz.TZDateTime(newYork, 2026, 11, 14, 7, 0));

    expect(result.first, tz.TZDateTime(newYork, 2026, 11, 14, 8, 30));
    expect(result, hasLength(5));
  });

  test('starts tomorrow when the time has already passed', () {
    final result = times(tz.TZDateTime(newYork, 2026, 11, 14, 9, 0));

    expect(result.first, tz.TZDateTime(newYork, 2026, 11, 15, 8, 30));
  });

  test('one reminder per day, in order, none in the past', () {
    final now = tz.TZDateTime(newYork, 2026, 11, 14, 9, 0);
    final result = times(now, days: 30);

    expect(result, hasLength(30));
    for (var i = 1; i < result.length; i++) {
      expect(result[i].isAfter(result[i - 1]), isTrue);
      expect(result[i].day != result[i - 1].day, isTrue);
    }
    expect(result.every((t) => t.isAfter(now)), isTrue);
  });

  test('crosses month and year ends', () {
    final result = times(
      tz.TZDateTime(newYork, 2026, 12, 30, 9, 0),
      days: 4,
    );

    expect(result.map((t) => '${t.year}-${t.month}-${t.day}'), [
      '2026-12-31',
      '2027-1-1',
      '2027-1-2',
      '2027-1-3',
    ]);
  });

  test('keeps the same wall-clock time across a daylight saving change', () {
    // US clocks go back on 2026-11-01.
    final result = times(tz.TZDateTime(newYork, 2026, 10, 30, 9, 0), days: 4);

    expect(result.map((t) => '${t.month}/${t.day} ${t.hour}:${t.minute}'), [
      '10/31 8:30',
      '11/1 8:30',
      '11/2 8:30',
      '11/3 8:30',
    ]);
    // Which means the real gap across the change is 25 hours, not 24.
    expect(result[1].difference(result[0]), const Duration(hours: 25));
  });

  test('day 0 keeps the plain collection id, later days never collide', () {
    expect(windowsReminderId(7, 0), 7);

    final ids = {
      for (var collection = 1; collection <= 200; collection++)
        for (var day = 0; day < windowsReminderDaysAhead; day++)
          windowsReminderId(collection, day),
    };
    expect(ids, hasLength(200 * windowsReminderDaysAhead));
    expect(ids.every((id) => id < 2147483647), isTrue);
  });
}
