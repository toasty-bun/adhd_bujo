import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/ui/common/entry_actions.dart';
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
  final nextWeek = today.add(const Duration(days: 7));

  late AppDatabase db;
  late EntryRepository repo;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = EntryRepository(db);
  });

  tearDown(() => db.close());

  Future<Entry> only() => db.select(db.entries).getSingle();

  group('EntryRepository.moveToDay', () {
    test(
      'plans an unscheduled entry for the day, keeping everything else',
      () async {
        final id = await repo.createEntry(
          content: 'Call mum',
          type: EntryType.task,
        );
        final before = await repo.getById(id);

        await repo.moveToDay(id, nextWeek.add(const Duration(hours: 15)));

        final moved = (await repo.getById(id))!;
        expect(
          moved.plannedDate,
          nextWeek,
        ); // date only, whatever time was passed
        expect(moved.copyWith(plannedDate: const Value(null)), before);
      },
    );

    test('keeps the time of day of a scheduled entry', () async {
      final id = await repo.createEntry(
        content: 'Dentist',
        type: EntryType.event,
        timestamp: today.add(const Duration(hours: 9, minutes: 45)),
        duration: 30,
      );

      await repo.moveToDay(id, nextWeek);

      final moved = (await repo.getById(id))!;
      expect(
        moved.timestamp,
        nextWeek.add(const Duration(hours: 9, minutes: 45)),
      );
      expect(moved.plannedDate, isNull);
      expect(moved.duration, 30);
    });

    test('is the same entry, not a migrated copy', () async {
      final id = await repo.createEntry(
        content: 'Call mum',
        type: EntryType.task,
      );

      await repo.moveToDay(id, tomorrow);

      final all = await db.select(db.entries).get();
      expect(all, hasLength(1));
      expect(all.single.id, id);
      expect(all.single.status, EntryStatus.open);
    });

    test('moving again just replaces the day', () async {
      final id = await repo.createEntry(
        content: 'Call mum',
        type: EntryType.task,
      );

      await repo.moveToDay(id, tomorrow);
      await repo.moveToDay(id, nextWeek);

      expect((await only()).plannedDate, nextWeek);
    });

    test('an unknown entry is an error', () async {
      await expectLater(repo.moveToDay(999, tomorrow), throwsStateError);
    });
  });

  test('only open entries can be moved', () {
    Entry entry(EntryStatus status) => Entry(
      id: 1,
      content: 'x',
      type: EntryType.task,
      status: status,
      createdAt: DateTime.now(),
    );

    expect(canMoveToDay(entry(EntryStatus.open)), isTrue);
    expect(canMoveToDay(entry(EntryStatus.done)), isFalse);
    expect(canMoveToDay(entry(EntryStatus.migrated)), isFalse);
    expect(canMoveToDay(entry(EntryStatus.dropped)), isFalse);
  });

  test('a habit task moved to a later day is not dropped by the next '
      'day-roll', () async {
    final notifications = FakeNotificationService();
    var now = DateTime.now();
    final collections = CollectionRepository(
      db,
      repo,
      notifications,
      clock: () => now,
    );
    final habitId = await collections.createCollection(
      name: 'Drink Water',
      color: 1,
      templateType: CollectionTemplateType.habit,
    );
    final task = (await repo.watchByCollection(habitId).first).single;

    // The task is moved to next week; two days pass.
    await repo.moveToDay(task.id, nextWeek);
    now = now.add(const Duration(days: 2));
    await collections.generateDueHabitEntries();

    final all = await repo.watchByCollection(habitId).first;
    expect(all, hasLength(2));
    expect(
      all.firstWhere((e) => e.id == task.id).status,
      EntryStatus.open,
      reason: 'a task planned for later is not stale',
    );
  });

  group('in the app', () {
    Future<void> pumpApp(WidgetTester tester) async {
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
    }

    // See test/widget_test.dart for why this is needed.
    Future<void> disposeApp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byType(PopupMenuButton<EntryAction>));
      await tester.pumpAndSettle();
    }

    testWidgets('moving from the Today list sends the entry to tomorrow', (
      tester,
    ) async {
      await repo.createEntry(content: 'Call mum', type: EntryType.task);
      await pumpApp(tester);

      await openMenu(tester);
      await tester.tap(find.text('Move to another day…'));
      await tester.pumpAndSettle();
      // The picker opens on tomorrow.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(
        find.text('Moved to ${formatHeaderDate(tomorrow)}'),
        findsOneWidget,
      );
      expect(find.text('Call mum'), findsNothing);
      expect(find.text('Nothing logged yet'), findsOneWidget);
      expect((await only()).plannedDate, tomorrow);

      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();
      expect(find.text('Call mum'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('cancelling the picker leaves the entry where it is', (
      tester,
    ) async {
      await repo.createEntry(content: 'Call mum', type: EntryType.task);
      await pumpApp(tester);

      await openMenu(tester);
      await tester.tap(find.text('Move to another day…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Call mum'), findsOneWidget);
      expect((await only()).plannedDate, isNull);
      expect(find.textContaining('Moved to'), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('done entries do not offer the move', (tester) async {
      final id = await repo.createEntry(
        content: 'Finished',
        type: EntryType.task,
      );
      await repo.updateStatus(id, EntryStatus.done);
      await pumpApp(tester);

      await openMenu(tester);

      expect(find.text('Mark open'), findsOneWidget);
      expect(find.text('Move to another day…'), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('moving from the edit screen sticks when you then save', (
      tester,
    ) async {
      await repo.createEntry(content: 'Call mum', type: EntryType.task);
      await pumpApp(tester);

      await tester.tap(find.text('Call mum'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to another day…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(
        find.text('Planned for ${formatHeaderDate(tomorrow)}'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();

      final saved = await only();
      expect(saved.plannedDate, tomorrow);
      expect(saved.content, 'Call mum');

      await disposeApp(tester);
    });
  });
}
