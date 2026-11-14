import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/ui/common/day_entries.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_notification_service.dart';

Entry entry(
  int id, {
  EntryType type = EntryType.task,
  EntryStatus status = EntryStatus.open,
  required DateTime createdAt,
  DateTime? timestamp,
}) =>
    Entry(
      id: id,
      content: 'e$id',
      type: type,
      timestamp: timestamp,
      duration: null,
      collectionId: null,
      status: status,
      createdAt: createdAt,
    );

void main() {
  final today = dateOnly(DateTime.now());
  final yesterday = today.subtract(const Duration(days: 1));
  final noonToday = today.add(const Duration(hours: 12));
  final noonYesterday = yesterday.add(const Duration(hours: 12));

  group('entry selection', () {
    test('an entry belongs to its scheduled day, else the day it was logged',
        () {
      final scheduled = entry(
        1,
        createdAt: noonYesterday,
        timestamp: noonToday,
      );
      expect(entryDay(scheduled), today);
      expect(entryDay(entry(2, createdAt: noonYesterday)), yesterday);
    });

    test('today hides migrated and dropped, past days keep them last', () {
      final all = [
        entry(1, createdAt: noonYesterday, status: EntryStatus.dropped),
        entry(2, createdAt: noonYesterday, status: EntryStatus.done),
        entry(3, createdAt: noonYesterday),
        entry(4, createdAt: noonYesterday, status: EntryStatus.migrated),
        entry(5, createdAt: noonToday),
      ];

      final past = entriesForDayView(all, yesterday, isToday: false);
      expect(past.map((e) => e.id), [3, 2, 4, 1]);

      final current = entriesForDayView(all, today, isToday: true);
      expect(current.map((e) => e.id), [5]);
      expect(
        entriesForDayView(
          all.where((e) => e.id != 5).toList(),
          yesterday,
          isToday: true,
        ).map((e) => e.id),
        [3, 2],
      );
    });

    test('unfinished means open tasks from before the day, oldest first', () {
      final twoDaysAgo = noonYesterday.subtract(const Duration(days: 1));
      final all = [
        entry(1, createdAt: noonYesterday),
        entry(2, createdAt: twoDaysAgo),
        entry(3, createdAt: noonYesterday, status: EntryStatus.done),
        entry(4, createdAt: noonYesterday, type: EntryType.note),
        entry(5, createdAt: noonToday),
      ];

      expect(unfinishedBefore(all, today).map((e) => e.id), [2, 1]);
    });
  });

  group('day view screen', () {
    late AppDatabase db;
    late EntryRepository repo;

    setUpAll(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    });

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = EntryRepository(db);
    });

    Future<void> seedYesterday(String content) async {
      final id = await repo.createEntry(content: content, type: EntryType.task);
      final created = (await repo.getById(id))!;
      await repo.updateEntry(created.copyWith(createdAt: noonYesterday));
    }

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

    Future<void> disposeApp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }

    testWidgets('earlier open tasks are offered for migration', (tester) async {
      await seedYesterday('Old task');
      await pumpApp(tester);

      expect(find.text('Unfinished from earlier (1)'), findsOneWidget);
      expect(find.text('Old task'), findsOneWidget);

      await tester.tap(find.text('Migrate all to today'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Unfinished from earlier'), findsNothing);
      expect(find.text('Old task'), findsOneWidget);

      // The original stays on yesterday, marked migrated.
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      expect(find.text('Old task'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_forward), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('past days are read-only and can jump back to today',
        (tester) async {
      await seedYesterday('Old task');
      await pumpApp(tester);
      expect(find.text('Quick add...'), findsOneWidget);

      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();

      expect(find.text(formatHeaderDate(yesterday)), findsOneWidget);
      expect(find.text('Old task'), findsOneWidget);
      expect(find.text('Quick add...'), findsNothing);

      await tester.tap(find.byTooltip('Jump to today'));
      await tester.pumpAndSettle();

      expect(find.text(formatHeaderDate(today)), findsOneWidget);
      expect(find.text('Quick add...'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('an empty future day says nothing is planned', (tester) async {
      await pumpApp(tester);

      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();

      expect(find.text('Nothing planned for this day'), findsOneWidget);
      expect(find.text('Quick add...'), findsNothing);

      await disposeApp(tester);
    });
  });
}
