import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/ui/common/day_entries.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  final today = dateOnly(DateTime.now());
  final tomorrow = today.add(const Duration(days: 1));
  final yesterday = today.subtract(const Duration(days: 1));

  Entry entry(
    int id, {
    EntryType type = EntryType.task,
    EntryStatus status = EntryStatus.open,
    DateTime? createdAt,
    DateTime? timestamp,
    DateTime? plannedDate,
  }) => Entry(
    id: id,
    content: 'e$id',
    type: type,
    timestamp: timestamp,
    plannedDate: plannedDate,
    status: status,
    createdAt: createdAt ?? today.add(const Duration(hours: 8)),
  );

  group('unscheduledTasksFor', () {
    test('lists open untimed tasks that belong to the day', () {
      final all = [
        entry(1, plannedDate: tomorrow), // planned for tomorrow
        entry(2), // logged today
        entry(3, createdAt: yesterday), // logged yesterday
      ];

      expect(unscheduledTasksFor(all, tomorrow).map((e) => e.id), [1]);
      expect(unscheduledTasksFor(all, today).map((e) => e.id), [2]);
    });

    test('leaves out anything that is not an open, untimed task', () {
      final all = [
        entry(1, type: EntryType.event),
        entry(2, type: EntryType.note),
        entry(3, status: EntryStatus.done),
        entry(4, status: EntryStatus.dropped),
        entry(5, status: EntryStatus.migrated),
        entry(6, timestamp: today.add(const Duration(hours: 10))),
        entry(7),
      ];

      expect(unscheduledTasksFor(all, today).map((e) => e.id), [7]);
    });

    test('oldest first', () {
      final all = [
        entry(1, createdAt: today.add(const Duration(hours: 12))),
        entry(2, createdAt: today.add(const Duration(hours: 7))),
      ];

      expect(unscheduledTasksFor(all, today).map((e) => e.id), [2, 1]);
    });
  });

  group('EntryRepository.scheduleAt', () {
    late AppDatabase db;
    late EntryRepository repo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = EntryRepository(db);
    });

    tearDown(() => db.close());

    final nine = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9);

    test('gives the entry a time and a default duration', () async {
      final id = await repo.createEntry(
        content: 'Call mum',
        type: EntryType.task,
      );

      await repo.scheduleAt(id, nine);

      final scheduled = (await repo.getById(id))!;
      expect(scheduled.timestamp, nine);
      expect(scheduled.duration, 30);
      expect(scheduled.status, EntryStatus.open);
    });

    test('keeps an existing duration and clears a planned day', () async {
      final id = await repo.createEntry(
        content: 'Call mum',
        type: EntryType.task,
        plannedDate: tomorrow,
        duration: 45,
      );

      await repo.scheduleAt(id, nine);

      final scheduled = (await repo.getById(id))!;
      expect(scheduled.duration, 45);
      expect(scheduled.plannedDate, isNull);
    });

    test('an unknown entry is an error', () async {
      await expectLater(repo.scheduleAt(999, nine), throwsStateError);
    });
  });

  group('on the Timeline tab', () {
    late AppDatabase db;
    late EntryRepository repo;

    setUpAll(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    });

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = EntryRepository(db);
    });

    Future<void> openTimeline(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            notificationServiceProvider.overrideWithValue(
              FakeNotificationService(),
            ),
          ],
          child: const BujoApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();
    }

    Future<void> nextDay(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();
    }

    // See test/widget_test.dart for why this is needed.
    Future<void> disposeApp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }

    Future<List<Entry>> stored() => db.select(db.entries).get();

    testWidgets('lists the day\'s untimed tasks with a count', (tester) async {
      await repo.createEntry(
        content: 'Call mum',
        type: EntryType.task,
        plannedDate: tomorrow,
      );
      await repo.createEntry(
        content: 'Book flights',
        type: EntryType.task,
        plannedDate: tomorrow,
      );
      await openTimeline(tester);
      await nextDay(tester);

      expect(find.text('Not scheduled (2)'), findsOneWidget);
      expect(find.text('Call mum'), findsOneWidget);
      expect(find.text('Book flights'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('shows today\'s tasks too, but not other days\' or non-tasks', (
      tester,
    ) async {
      await repo.createEntry(content: 'Logged today', type: EntryType.task);
      await repo.createEntry(
        content: 'Planned tomorrow',
        type: EntryType.task,
        plannedDate: tomorrow,
      );
      await repo.createEntry(content: 'A note', type: EntryType.note);
      await repo.createEntry(
        content: 'Timed',
        type: EntryType.task,
        timestamp: today.add(const Duration(hours: 10)),
      );
      await openTimeline(tester);

      final panel = find.byKey(const Key('unscheduledPanel'));
      expect(
        find.descendant(of: panel, matching: find.text('Logged today')),
        findsOneWidget,
      );
      expect(find.text('Not scheduled (1)'), findsOneWidget);
      expect(
        find.descendant(of: panel, matching: find.text('A note')),
        findsNothing,
      );
      expect(
        find.descendant(of: panel, matching: find.text('Timed')),
        findsNothing,
      );
      expect(
        find.descendant(of: panel, matching: find.text('Planned tomorrow')),
        findsNothing,
      );

      await disposeApp(tester);
    });

    testWidgets('there is no panel when nothing is waiting', (tester) async {
      await openTimeline(tester);

      expect(find.byKey(const Key('unscheduledPanel')), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('past days have no panel', (tester) async {
      await repo.createEntry(content: 'Logged today', type: EntryType.task);
      await openTimeline(tester);
      expect(find.byKey(const Key('unscheduledPanel')), findsOneWidget);

      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('unscheduledPanel')), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('giving a task a time moves it onto the grid', (tester) async {
      final id = await repo.createEntry(
        content: 'Call mum',
        type: EntryType.task,
        plannedDate: tomorrow,
      );
      await openTimeline(tester);
      await nextDay(tester);

      await tester.tap(find.byKey(Key('scheduleTask_$id')));
      await tester.pumpAndSettle();
      // The picker opens on 9:00 for a future day.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      final scheduled = (await stored()).single;
      expect(
        scheduled.timestamp,
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9),
      );
      expect(scheduled.plannedDate, isNull);
      expect(find.text('Scheduled for 9:00 AM'), findsOneWidget);

      // It left the panel and is now a block on the grid.
      expect(find.byKey(const Key('unscheduledPanel')), findsNothing);
      expect(find.text('Call mum'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('cancelling the time picker changes nothing', (tester) async {
      final id = await repo.createEntry(
        content: 'Call mum',
        type: EntryType.task,
        plannedDate: tomorrow,
      );
      await openTimeline(tester);
      await nextDay(tester);

      await tester.tap(find.byKey(Key('scheduleTask_$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect((await stored()).single.timestamp, isNull);
      expect(find.text('Not scheduled (1)'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('tapping a task opens it for editing', (tester) async {
      final id = await repo.createEntry(
        content: 'Call mum',
        type: EntryType.task,
        plannedDate: tomorrow,
      );
      await openTimeline(tester);
      await nextDay(tester);

      await tester.tap(find.byKey(Key('unscheduledTask_$id')));
      await tester.pumpAndSettle();

      expect(find.text('Edit entry'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('a long list scrolls instead of crowding out the grid', (
      tester,
    ) async {
      for (var i = 0; i < 8; i++) {
        await repo.createEntry(
          content: 'Task $i',
          type: EntryType.task,
          plannedDate: tomorrow,
        );
      }
      await openTimeline(tester);
      await nextDay(tester);

      final panel = tester.getRect(find.byKey(const Key('unscheduledPanel')));

      expect(find.text('Not scheduled (8)'), findsOneWidget);
      expect(panel.height, lessThan(200));

      await disposeApp(tester);
    });
  });
}
