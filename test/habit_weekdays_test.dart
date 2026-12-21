import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/backup_repository.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/services/entry_reminders.dart';
import 'package:adhd_bujo/services/reminder_schedule.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:adhd_bujo/util/habit_days.dart';
import 'package:adhd_bujo/util/habit_streak.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'fakes/fake_notification_service.dart';

// Mon Dec 21 2026 ... Fri Dec 25 2026.
DateTime day(int d, [int hour = 9]) => DateTime(2026, 12, d, hour);

void main() {
  const monWedFri = {1, 3, 5};

  group('weekday sets and masks', () {
    test('every day, or nothing, is stored as null', () {
      expect(weekdaysToMask(null), isNull);
      expect(weekdaysToMask({}), isNull);
      expect(weekdaysToMask(everyWeekday), isNull);
      expect(weekdaysToMask({0, 8, -1}), isNull); // nothing valid
    });

    test('a schedule round-trips through its mask', () {
      expect(weekdaysToMask(monWedFri), 21);
      expect(maskToWeekdays(21), monWedFri);
      expect(weekdaysToMask({7}), 64);
      expect(maskToWeekdays(64), {7});
      expect(maskToWeekdays(null), everyWeekday);
      expect(maskToWeekdays(0), everyWeekday); // never "no days"
    });

    test('invalid days are ignored', () {
      expect(weekdaysToMask({1, 3, 9, 0}), weekdaysToMask({1, 3}));
    });

    test('which days a habit runs on', () {
      expect(habitRunsOn(21, DateTime.monday), isTrue);
      expect(habitRunsOn(21, DateTime.tuesday), isFalse);
      expect(habitRunsOn(null, DateTime.sunday), isTrue);
    });

    test('described in words', () {
      expect(describeHabitDays(null), 'Every day');
      expect(describeHabitDays(weekdaysToMask({1, 2, 3, 4, 5})), 'Weekdays');
      expect(describeHabitDays(weekdaysToMask({6, 7})), 'Weekends');
      expect(describeHabitDays(21), 'Mon \u00b7 Wed \u00b7 Fri');
      expect(describeHabitDays(weekdaysToMask({4})), 'Thu');
    });
  });

  group('streaks that skip the days off', () {
    Entry done(DateTime on) => Entry(
      id: on.millisecondsSinceEpoch,
      content: 'Gym',
      type: EntryType.task,
      status: EntryStatus.done,
      createdAt: on,
    );

    final mwf = weekdaysToMask(monWedFri);
    final monday = DateTime(2026, 12, 21, 10);

    test('days off do not break a streak', () {
      final stats = calculateHabitStreak(
        [done(day(18)), done(day(16)), done(DateTime(2026, 12, 14))],
        now: monday,
        weekdays: mwf,
      );

      // Fri 18, Wed 16 and Mon 14, with the weekend and Tue/Thu in between.
      // Today (Monday) isn't done yet, which doesn't break it.
      expect(stats.currentStreak, 3);
    });

    test('a missed scheduled day does', () {
      final stats = calculateHabitStreak(
        [done(day(18)), done(DateTime(2026, 12, 14))], // no Wednesday
        now: monday,
        weekdays: mwf,
      );

      expect(stats.currentStreak, 1);
    });

    test('the same history breaks a daily habit', () {
      final stats = calculateHabitStreak([
        done(day(18)),
        done(day(16)),
        done(DateTime(2026, 12, 14)),
      ], now: monday);

      // Sunday was a day it should have been done, so a daily habit is broken.
      expect(stats.currentStreak, 0);
    });

    test('doing it on a day off still counts', () {
      final stats = calculateHabitStreak(
        [done(day(19)), done(day(18))], // Saturday and Friday
        now: monday,
        weekdays: mwf,
      );

      expect(stats.currentStreak, 2);
    });

    test('today being a day off neither counts nor breaks', () {
      final tuesday = DateTime(2026, 12, 22, 10);
      final stats = calculateHabitStreak(
        [done(day(21))], // Monday
        now: tuesday,
        weekdays: mwf,
      );

      expect(stats.currentStreak, 1);
    });

    test('the longest run skips days off too', () {
      final stats = calculateHabitStreak(
        [
          // Mon 7, Wed 9, Fri 11, Mon 14 (a run of 4), then a gap on Wed 16.
          done(DateTime(2026, 12, 7)),
          done(DateTime(2026, 12, 9)),
          done(DateTime(2026, 12, 11)),
          done(DateTime(2026, 12, 14)),
          done(day(18)),
        ],
        now: monday,
        weekdays: mwf,
      );

      expect(stats.longestStreak, 4);
      expect(stats.currentStreak, 1);
    });

    test('the history grid says which days the habit runs', () {
      final stats = calculateHabitStreak(
        [],
        now: monday,
        weekdays: mwf,
        historyDays: 7,
      );

      expect(stats.recentScheduled.length, 7);
      final byWeekday = {
        for (final e in stats.recentScheduled.entries) e.key.weekday: e.value,
      };
      expect(byWeekday, {
        1: true,
        2: false,
        3: true,
        4: false,
        5: true,
        6: false,
        7: false,
      });
    });

    test('with nothing done it ends quickly even for a one-day habit', () {
      final stats = calculateHabitStreak(
        [],
        now: monday,
        weekdays: weekdaysToMask({2}),
      );

      expect(stats.currentStreak, 0);
      expect(stats.longestStreak, 0);
    });
  });

  group('generating the daily task', () {
    late AppDatabase db;
    late EntryRepository entries;
    late FakeNotificationService notifications;
    late CollectionRepository collections;
    var now = day(21, 8); // a Monday

    setUpAll(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    });

    setUp(() {
      now = day(21, 8);
      db = AppDatabase.forTesting(NativeDatabase.memory());
      entries = EntryRepository(db, clock: () => now);
      notifications = FakeNotificationService();
      collections = CollectionRepository(
        db,
        entries,
        notifications,
        clock: () => now,
      );
    });

    tearDown(() => db.close());

    Future<int> gym({Set<int>? days}) => collections.createCollection(
      name: 'Gym',
      color: 1,
      templateType: CollectionTemplateType.habit,
      habitWeekdays: days,
    );

    Future<List<Entry>> tasks(int id) => entries.watchByCollection(id).first;

    Future<List<Entry>> openTasks(int id) async =>
        (await tasks(id)).where((e) => e.status == EntryStatus.open).toList();

    test('a habit made on a day it runs gets today\'s task at once', () async {
      final id = await gym(days: monWedFri); // today is Monday

      expect(await tasks(id), hasLength(1));
    });

    test('made on a day off, it waits for the next day it runs', () async {
      now = day(22, 8); // Tuesday
      final id = await gym(days: monWedFri);
      expect(await tasks(id), isEmpty);

      await collections.generateDueHabitEntries();
      expect(await tasks(id), isEmpty);

      now = day(23, 8); // Wednesday
      await collections.generateDueHabitEntries();
      await collections.generateDueHabitEntries(); // no duplicate
      expect(await tasks(id), hasLength(1));
    });

    test('a week of days: tasks only on the days it runs', () async {
      final id = await gym(days: monWedFri);
      for (final d in [22, 23, 24, 25]) {
        now = day(d, 8);
        await collections.generateDueHabitEntries();
      }

      final created = (await tasks(id)).length;
      expect(created, 3); // Mon, Wed, Fri — not Tue or Thu
    });

    test('an unfinished task is dropped on the next day, run or not', () async {
      final id = await gym(days: monWedFri);
      expect(await openTasks(id), hasLength(1)); // Monday's

      now = day(22, 8); // Tuesday: a day off, nothing new, Monday's goes
      await collections.generateDueHabitEntries();

      expect(await openTasks(id), isEmpty);
      expect((await tasks(id)).single.status, EntryStatus.dropped);
    });

    test('an every-day habit is unchanged', () async {
      final id = await gym();
      for (final d in [22, 23, 24]) {
        now = day(d, 8);
        await collections.generateDueHabitEntries();
      }

      expect((await tasks(id)).length, 4);
    });

    test('custom collections never get a schedule', () async {
      final id = await collections.createCollection(
        name: 'Reading',
        color: 1,
        templateType: CollectionTemplateType.custom,
        habitWeekdays: monWedFri,
      );

      expect((await collections.getById(id))!.habitWeekdays, isNull);
    });

    test('changing the days: today\'s task appears if it now applies, and an '
        'existing one is kept if it no longer does', () async {
      now = day(22, 8); // Tuesday
      final id = await gym(days: monWedFri);
      expect(await tasks(id), isEmpty);

      await collections.setHabitWeekdays(id, {2}); // Tuesdays
      expect(await tasks(id), hasLength(1));
      expect(
        (await collections.getById(id))!.habitWeekdays,
        weekdaysToMask({2}),
      );

      await collections.setHabitWeekdays(id, {4}); // Thursdays: not today
      expect(await tasks(id), hasLength(1)); // the task already made stays
    });

    test('choosing every day (or none) means every day', () async {
      final id = await gym(days: monWedFri);

      await collections.setHabitWeekdays(id, everyWeekday);
      expect((await collections.getById(id))!.habitWeekdays, isNull);

      await collections.setHabitWeekdays(id, monWedFri);
      await collections.setHabitWeekdays(id, {});
      expect((await collections.getById(id))!.habitWeekdays, isNull);
    });

    test('the reminder follows the days', () async {
      final id = await gym(days: monWedFri);
      await collections.setReminder(id, hour: 7, minute: 30);
      expect(notifications.scheduled[id]!.weekdays, monWedFri);

      await collections.setHabitWeekdays(id, {2, 4});
      expect(notifications.scheduled[id]!.weekdays, {2, 4});
      expect(notifications.scheduled[id]!.hour, 7);

      await collections.setHabitWeekdays(id, everyWeekday);
      expect(notifications.scheduled[id]!.weekdays, isNull);
    });

    test('rescheduling everything keeps each habit\'s days', () async {
      final id = await gym(days: monWedFri);
      await collections.setReminder(id, hour: 7, minute: 30);
      notifications.scheduled.clear();

      await collections.rescheduleAllReminders();

      expect(notifications.scheduled[id]!.weekdays, monWedFri);
    });

    test(
      'a habit with no reminder schedules nothing when its days change',
      () async {
        final id = await gym(days: monWedFri);

        await collections.setHabitWeekdays(id, {2});

        expect(notifications.scheduled, isEmpty);
      },
    );
  });

  group('reminder timing', () {
    late tz.Location newYork;
    setUpAll(() {
      tz_data.initializeTimeZones();
      newYork = tz.getLocation('America/New_York');
    });

    tz.TZDateTime ny(int y, int m, int d, [int h = 0, int min = 0]) =>
        tz.TZDateTime(newYork, y, m, d, h, min);

    test('the window includes only the chosen weekdays', () {
      final times = upcomingDailyTimes(
        location: newYork,
        now: ny(2026, 12, 21, 6), // Monday morning
        hour: 8,
        minute: 30,
        weekdays: monWedFri,
      );

      expect(times.map((t) => t.weekday).toSet(), monWedFri);
      // 30 days from a Monday: 13 of Mon/Wed/Fri... check the first few.
      expect(times.first, ny(2026, 12, 21, 8, 30));
      expect(times[1], ny(2026, 12, 23, 8, 30));
      expect(times[2], ny(2026, 12, 25, 8, 30));
      expect(times.length, lessThan(30));
      expect(times.length, greaterThan(10));
    });

    test('with no weekdays given it is every day, as before', () {
      final times = upcomingDailyTimes(
        location: newYork,
        now: ny(2026, 12, 21, 6),
        hour: 8,
        minute: 30,
      );

      expect(times.length, 30);
    });

    test('the next occurrence of a weekday', () {
      final now = ny(2026, 12, 21, 10); // Monday 10:00

      DateTime next(int weekday, int hour) => nextWeekdayOccurrence(
        location: newYork,
        now: now,
        weekday: weekday,
        hour: hour,
        minute: 0,
      );

      expect(next(1, 11), ny(2026, 12, 21, 11)); // later today
      expect(next(1, 9), ny(2026, 12, 28, 9)); // passed: next Monday
      expect(next(3, 7), ny(2026, 12, 23, 7)); // Wednesday
      expect(next(7, 7), ny(2026, 12, 27, 7)); // Sunday
    });

    test('and it keeps its wall-clock time over a clock change', () {
      // US clocks go forward on Sunday 8 March 2026.
      final friday = ny(2026, 3, 6, 12);

      final sunday = nextWeekdayOccurrence(
        location: newYork,
        now: friday,
        weekday: DateTime.sunday,
        hour: 8,
        minute: 30,
      );

      expect(sunday, ny(2026, 3, 8, 8, 30));
      expect(sunday.hour, 8);
    });

    test('weekly ids stay clear of every other kind of reminder id', () {
      final weekly = {
        for (var c = 1; c <= 5000; c += 250)
          for (var d = 1; d <= 7; d++) weeklyReminderId(c, d),
      };

      expect(weekly.length, 20 * 7); // 20 collections x 7 days, all distinct
      for (final id in weekly) {
        expect(id, greaterThan(windowsReminderId(5000, 29)));
        expect(id, lessThan(entryReminderIdBase));
      }
    });
  });

  group('backups', () {
    late AppDatabase db;
    late BackupRepository backup;
    late CollectionRepository collections;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      final notifications = FakeNotificationService();
      final entries = EntryRepository(db);
      collections = CollectionRepository(db, entries, notifications);
      backup = BackupRepository(db, notifications, collections);
    });

    tearDown(() => db.close());

    test('a habit\'s days survive an export and restore', () async {
      final id = await collections.createCollection(
        name: 'Gym',
        color: 1,
        templateType: CollectionTemplateType.habit,
        habitWeekdays: monWedFri,
      );
      final json = await backup.exportJson();

      await db.delete(db.entries).go();
      await db.delete(db.collections).go();
      await backup.restoreFromJson(json);

      expect(
        (await collections.getById(id))!.habitWeekdays,
        weekdaysToMask(monWedFri),
      );
    });

    test('an every-day habit is stored as nothing', () async {
      await collections.createCollection(
        name: 'Water',
        color: 1,
        templateType: CollectionTemplateType.habit,
      );

      final json = await backup.exportJson();

      expect(json, contains('"habitWeekdays": null'));
    });

    String file(String collectionExtras) => '''
{"format":"adhd_bujo_backup","version":1,"entries":[],
 "collections":[{"id":1,"name":"Gym","color":1,"templateType":"habit",
  "createdAt":"2026-12-01T09:00:00","lastGeneratedDate":null,
  "reminderMinutesSinceMidnight":null$collectionExtras}]}''';

    test('a backup from before schedules reads as every day', () async {
      await backup.restoreFromJson(file(''));

      expect((await collections.getById(1))!.habitWeekdays, isNull);
    });

    test('bad schedules are rejected', () {
      for (final bad in ['[0]', '[8]', '["mon"]', '"mon"', '[1.5]']) {
        expect(
          () => backup.inspect(file(',"habitWeekdays":$bad')),
          throwsA(isA<BackupFormatException>()),
          reason: bad,
        );
      }
      expect(backup.inspect(file(',"habitWeekdays":[1,3,5]')).collections, 1);
      expect(backup.inspect(file(',"habitWeekdays":null')).collections, 1);
    });
  });

  group('on screen', () {
    late AppDatabase db;
    late FakeNotificationService notifications;

    setUpAll(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    });

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      notifications = FakeNotificationService();
    });

    tearDown(
      () => db.close().timeout(const Duration(seconds: 2), onTimeout: () {}),
    );

    Future<void> pumpApp(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            notificationServiceProvider.overrideWithValue(notifications),
          ],
          child: const BujoApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Collections'));
      await tester.pumpAndSettle();
    }

    // See test/widget_test.dart for why this is needed.
    Future<void> disposeApp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }

    Future<void> openNewCollection(WidgetTester tester) async {
      await tester.tap(find.byTooltip('New collection'));
      await tester.pumpAndSettle();
    }

    bool selected(WidgetTester tester, int weekday) => tester
        .widget<FilterChip>(find.byKey(Key('habitDay_$weekday')))
        .selected;

    testWidgets('the day chips appear for habits only, all chosen', (
      tester,
    ) async {
      await pumpApp(tester);
      await openNewCollection(tester);
      expect(find.byKey(const Key('habitDay_1')), findsNothing);

      await tester.tap(find.text('Habit'));
      await tester.pumpAndSettle();

      for (var d = 1; d <= 7; d++) {
        expect(selected(tester, d), isTrue, reason: 'day $d');
      }

      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('habitDay_1')), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('a new habit is made with the chosen days', (tester) async {
      await pumpApp(tester);
      await openNewCollection(tester);
      await tester.enterText(
        find.byKey(const Key('createCollectionNameField')),
        'Gym',
      );
      await tester.tap(find.text('Habit'));
      await tester.pumpAndSettle();
      // Leave Monday, Wednesday and Friday.
      for (final d in [2, 4, 6, 7]) {
        await tester.tap(find.byKey(Key('habitDay_$d')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      final collection = (await db.select(db.collections).get()).single;
      expect(collection.habitWeekdays, weekdaysToMask(monWedFri));
      // It shows its days in the list.
      expect(find.text('Mon \u00b7 Wed \u00b7 Fri'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('the last chosen day cannot be unchosen', (tester) async {
      await pumpApp(tester);
      await openNewCollection(tester);
      await tester.tap(find.text('Habit'));
      await tester.pumpAndSettle();

      for (var d = 1; d <= 7; d++) {
        await tester.tap(find.byKey(Key('habitDay_$d')));
        await tester.pumpAndSettle();
      }

      // Only Sunday is left, and it stays.
      expect(selected(tester, 7), isTrue);
      for (var d = 1; d <= 6; d++) {
        expect(selected(tester, d), isFalse, reason: 'day $d');
      }

      await disposeApp(tester);
    });

    testWidgets('a habit\'s days can be changed from its page', (tester) async {
      final collections = CollectionRepository(
        db,
        EntryRepository(db),
        notifications,
      );
      final id = await collections.createCollection(
        name: 'Gym',
        color: 1,
        templateType: CollectionTemplateType.habit,
      );
      await collections.setReminder(id, hour: 7, minute: 0);
      await pumpApp(tester);
      await tester.tap(find.text('Gym'));
      await tester.pumpAndSettle();
      expect(find.text('Repeats: Every day'), findsOneWidget);

      await tester.tap(find.byKey(const Key('editHabitDays')));
      await tester.pumpAndSettle();
      for (final d in [2, 4, 6, 7]) {
        await tester.tap(find.byKey(Key('habitDay_$d')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Repeats: Mon \u00b7 Wed \u00b7 Fri'), findsOneWidget);
      expect(
        (await collections.getById(id))!.habitWeekdays,
        weekdaysToMask(monWedFri),
      );
      // Its reminder follows.
      expect(notifications.scheduled[id]!.weekdays, monWedFri);

      await disposeApp(tester);
    });

    testWidgets('cancelling the day picker changes nothing', (tester) async {
      final collections = CollectionRepository(
        db,
        EntryRepository(db),
        notifications,
      );
      final id = await collections.createCollection(
        name: 'Gym',
        color: 1,
        templateType: CollectionTemplateType.habit,
      );
      await pumpApp(tester);
      await tester.tap(find.text('Gym'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('editHabitDays')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('habitDay_2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect((await collections.getById(id))!.habitWeekdays, isNull);
      expect(find.text('Repeats: Every day'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('days off are faded in the history grid', (tester) async {
      final collections = CollectionRepository(
        db,
        EntryRepository(db),
        notifications,
      );
      await collections.createCollection(
        name: 'Gym',
        color: 1,
        templateType: CollectionTemplateType.habit,
        habitWeekdays: {DateTime.now().weekday}, // runs only on today's weekday
      );
      await pumpApp(tester);
      await tester.tap(find.text('Gym'));
      await tester.pumpAndSettle();

      Color? colourOf(DateTime d) {
        final key = ValueKey('habitDay_${dateOnly(d).toIso8601String()}');
        final box = tester.widget<Container>(find.byKey(key));
        return (box.decoration! as BoxDecoration).color;
      }

      final today = dateOnly(DateTime.now());
      final yesterday = DateTime(today.year, today.month, today.day - 1);
      final lastWeek = DateTime(today.year, today.month, today.day - 7);
      final scheme = Theme.of(
        tester.element(find.byType(Scaffold).first),
      ).colorScheme;

      // Yesterday was a day off (it isn't today's weekday): faded.
      expect(colourOf(yesterday), scheme.surfaceContainerLow);
      // The same weekday a week ago was a day it runs, and wasn't done.
      expect(colourOf(lastWeek), scheme.surfaceContainerHighest);

      await disposeApp(tester);
    });
  });
}
