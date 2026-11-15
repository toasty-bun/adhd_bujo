import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  late AppDatabase db;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  group('EntryRepository.migrateEntry', () {
    // "Now" is mid-afternoon on the 15th.
    final now = DateTime(2026, 11, 15, 16, 0);
    late EntryRepository repo;

    setUp(() => repo = EntryRepository(db, clock: () => now));

    Future<Entry> copyOf(int originalId) async {
      final all = await db.select(db.entries).get();
      return all.singleWhere((e) => e.id != originalId);
    }

    test('a scheduled entry keeps its time of day, now on today', () async {
      final id = await repo.createEntry(
        content: 'Dentist',
        type: EntryType.event,
        timestamp: DateTime(2026, 11, 14, 14, 30),
        duration: 45,
      );

      await repo.migrateEntry(id);

      final copy = await copyOf(id);
      expect(copy.timestamp, DateTime(2026, 11, 15, 14, 30));
      expect(copy.duration, 45);
      expect(copy.status, EntryStatus.open);
      expect(copy.plannedDate, isNull);
      expect(copy.content, 'Dentist');
      expect(copy.type, EntryType.event);
    });

    test('the original stays migrated, still at its old time', () async {
      final id = await repo.createEntry(
        content: 'Dentist',
        type: EntryType.event,
        timestamp: DateTime(2026, 11, 14, 14, 30),
      );

      await repo.migrateEntry(id);

      final original = (await repo.getById(id))!;
      expect(original.status, EntryStatus.migrated);
      expect(original.timestamp, DateTime(2026, 11, 14, 14, 30));
    });

    test('a time that has already passed today is kept anyway', () async {
      final id = await repo.createEntry(
        content: 'Standup',
        type: EntryType.task,
        timestamp: DateTime(2026, 11, 14, 9, 15), // before the 16:00 "now"
      );

      await repo.migrateEntry(id);

      expect((await copyOf(id)).timestamp, DateTime(2026, 11, 15, 9, 15));
    });

    test(
      'an entry scheduled for a later day comes back to today too',
      () async {
        final id = await repo.createEntry(
          content: 'Review',
          type: EntryType.task,
          timestamp: DateTime(2026, 11, 20, 11, 0),
        );

        await repo.migrateEntry(id);

        expect((await copyOf(id)).timestamp, DateTime(2026, 11, 15, 11, 0));
      },
    );

    test('an unscheduled entry stays unscheduled', () async {
      final id = await repo.createEntry(
        content: 'Call mum',
        type: EntryType.task,
        plannedDate: DateTime(2026, 11, 14),
      );

      await repo.migrateEntry(id);

      final copy = await copyOf(id);
      expect(copy.timestamp, isNull);
      expect(copy.plannedDate, isNull);
    });

    test('an explicit time still wins', () async {
      final id = await repo.createEntry(
        content: 'Dentist',
        type: EntryType.event,
        timestamp: DateTime(2026, 11, 14, 14, 30),
      );
      final chosen = DateTime(2026, 11, 16, 8, 0);

      await repo.migrateEntry(id, newTimestamp: chosen);

      expect((await copyOf(id)).timestamp, chosen);
    });

    test('the collection is carried over as before', () async {
      final collectionId = await db
          .into(db.collections)
          .insert(
            CollectionsCompanion.insert(
              name: 'Health',
              color: 1,
              templateType: CollectionTemplateType.custom,
            ),
          );
      final id = await repo.createEntry(
        content: 'Dentist',
        type: EntryType.event,
        timestamp: DateTime(2026, 11, 14, 14, 30),
        collectionId: collectionId,
      );

      await repo.migrateEntry(id);

      expect((await copyOf(id)).collectionId, collectionId);
    });
  });

  testWidgets('Migrate all to today keeps scheduled times', (tester) async {
    final today = dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final repo = EntryRepository(db);
    await repo.createEntry(
      content: 'Dentist',
      type: EntryType.event,
      timestamp: DateTime(
        yesterday.year,
        yesterday.month,
        yesterday.day,
        14,
        30,
      ),
      duration: 45,
    );
    // An event is not a task, so it is not offered for migration; use a task.
    await repo.createEntry(
      content: 'Send report',
      type: EntryType.task,
      timestamp: DateTime(
        yesterday.year,
        yesterday.month,
        yesterday.day,
        10,
        0,
      ),
    );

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

    expect(find.text('Unfinished from earlier (1)'), findsOneWidget);
    await tester.tap(find.text('Migrate all to today'));
    await tester.pumpAndSettle();

    final copy = (await db.select(db.entries).get()).singleWhere(
      (e) => e.content == 'Send report' && e.status == EntryStatus.open,
    );
    expect(copy.timestamp, DateTime(today.year, today.month, today.day, 10, 0));

    // And it is on today's timeline.
    await tester.tap(find.text('Timeline'));
    await tester.pumpAndSettle();
    expect(find.text('Send report'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });
}
