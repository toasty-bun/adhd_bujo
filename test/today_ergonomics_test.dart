import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/ui/common/day_entries.dart';
import 'package:adhd_bujo/ui/common/entry_actions.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';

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
  createdAt: createdAt ?? DateTime(2026, 12, 21, 8),
);

void main() {
  group('formatRelativeDay', () {
    final today = DateTime(2026, 12, 21); // a Monday

    test('names the days around today', () {
      expect(formatRelativeDay(DateTime(2026, 12, 21), today: today), 'Today');
      expect(
        formatRelativeDay(DateTime(2026, 12, 22), today: today),
        'Tomorrow',
      );
      expect(
        formatRelativeDay(DateTime(2026, 12, 20), today: today),
        'Yesterday',
      );
    });

    test('uses the weekday within six days either way', () {
      expect(formatRelativeDay(DateTime(2026, 12, 18), today: today), 'Friday');
      expect(
        formatRelativeDay(DateTime(2026, 12, 15), today: today),
        'Tuesday',
      );
      expect(
        formatRelativeDay(DateTime(2026, 12, 24), today: today),
        'Thursday',
      );
      expect(formatRelativeDay(DateTime(2026, 12, 27), today: today), 'Sunday');
    });

    test('uses a date beyond that, with the year only if it differs', () {
      expect(formatRelativeDay(DateTime(2026, 12, 14), today: today), 'Dec 14');
      expect(formatRelativeDay(DateTime(2026, 11, 3), today: today), 'Nov 3');
      expect(
        formatRelativeDay(DateTime(2027, 1, 5), today: today),
        'Jan 5, 2027',
      );
      expect(
        formatRelativeDay(DateTime(2025, 11, 3), today: today),
        'Nov 3, 2025',
      );
    });

    test('ignores the time of day', () {
      expect(
        formatRelativeDay(
          DateTime(2026, 12, 20, 23, 59),
          today: DateTime(2026, 12, 21, 0, 1),
        ),
        'Yesterday',
      );
    });

    test('says where a carried-over task came from', () {
      expect(
        formatFromDay(DateTime(2026, 12, 20), today: today),
        'From yesterday',
      );
      expect(
        formatFromDay(DateTime(2026, 12, 18), today: today),
        'From Friday',
      );
      expect(formatFromDay(DateTime(2026, 11, 3), today: today), 'From Nov 3');
    });
  });

  group('groupDayEntries', () {
    test('timed entries go first, in time order, not creation order', () {
      final groups = groupDayEntries([
        entry(1),
        entry(2, timestamp: DateTime(2026, 12, 21, 15)),
        entry(3),
        entry(4, timestamp: DateTime(2026, 12, 21, 9)),
      ]);

      expect(groups.scheduled.map((e) => e.id), [4, 2]);
      expect(groups.anytime.map((e) => e.id), [1, 3]);
    });

    test('entries at the same time keep a stable order', () {
      final t = DateTime(2026, 12, 21, 9);
      final groups = groupDayEntries([
        entry(5, timestamp: t),
        entry(2, timestamp: t),
      ]);

      expect(groups.scheduled.map((e) => e.id), [2, 5]);
    });

    test('an empty day is two empty groups', () {
      final groups = groupDayEntries([]);

      expect(groups.scheduled, isEmpty);
      expect(groups.anytime, isEmpty);
    });
  });

  test('"move to today" is for open entries that are not already today', () {
    final now = DateTime(2026, 12, 21, 12);

    expect(canMigrateToToday(entry(1), now: now), isFalse); // logged today
    expect(
      canMigrateToToday(entry(2, createdAt: DateTime(2026, 12, 18)), now: now),
      isTrue,
    );
    expect(
      canMigrateToToday(
        entry(3, plannedDate: DateTime(2026, 12, 23)),
        now: now,
      ),
      isTrue,
    );
    expect(
      canMigrateToToday(
        entry(4, status: EntryStatus.done, createdAt: DateTime(2026, 12, 18)),
        now: now,
      ),
      isFalse,
    );
  });

  group('on the Today tab', () {
    final today = dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final friday = today.subtract(const Duration(days: 3));

    late AppDatabase db;
    late EntryRepository repo;

    setUpAll(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    });

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = EntryRepository(db);
    });

    tearDown(
      () => db.close().timeout(const Duration(seconds: 2), onTimeout: () {}),
    );

    Future<int> add(
      String content, {
      EntryType type = EntryType.task,
      DateTime? at,
      DateTime? created,
      int? collectionId,
    }) async {
      final id = await repo.createEntry(
        content: content,
        type: type,
        timestamp: at,
        collectionId: collectionId,
      );
      if (created != null) {
        final e = (await repo.getById(id))!;
        await repo.updateEntry(e.copyWith(createdAt: created));
      }
      return id;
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

    // See test/widget_test.dart for why this is needed.
    Future<void> disposeApp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }

    Future<List<Entry>> stored() => db.select(db.entries).get();

    double top(WidgetTester tester, String text) =>
        tester.getTopLeft(find.text(text)).dy;

    testWidgets('scheduled entries come first, in time order, under headers', (
      tester,
    ) async {
      await add('Walk the dog'); // untimed, created first
      await add('Call the bank', at: today.add(const Duration(hours: 15)));
      await add('Standup', at: today.add(const Duration(hours: 9)));
      await pumpApp(tester);

      expect(find.text('Scheduled'), findsOneWidget);
      expect(find.text('Anytime'), findsOneWidget);
      expect(top(tester, 'Scheduled'), lessThan(top(tester, 'Standup')));
      expect(top(tester, 'Standup'), lessThan(top(tester, 'Call the bank')));
      expect(top(tester, 'Call the bank'), lessThan(top(tester, 'Anytime')));
      expect(top(tester, 'Anytime'), lessThan(top(tester, 'Walk the dog')));

      await disposeApp(tester);
    });

    testWidgets('a day with only one kind has no headers', (tester) async {
      await add('Walk the dog');
      await add('Buy milk');
      await pumpApp(tester);

      expect(find.text('Scheduled'), findsNothing);
      expect(find.text('Anytime'), findsNothing);
      expect(find.text('Walk the dog'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('carried-over tasks say where they came from', (tester) async {
      await add(
        'From yesterday',
        created: yesterday.add(const Duration(hours: 12)),
      );
      await add('From earlier', created: friday.add(const Duration(hours: 12)));
      await add('Today only');
      await pumpApp(tester);

      expect(find.text('From yesterday'), findsNWidgets(2)); // title + label
      expect(find.text(formatFromDay(friday)), findsOneWidget);
      // With nothing scheduled, today's own group is simply "Today".
      expect(find.text('Anytime'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(SingleChildScrollView),
          matching: find.text('Today'),
        ),
        findsOneWidget,
      );

      await disposeApp(tester);
    });

    testWidgets('an entry says which collection it is in, except a habit\'s '
        'own task', (tester) async {
      final notifications = FakeNotificationService();
      final collections = CollectionRepository(db, repo, notifications);
      final health = await collections.createCollection(
        name: 'Health',
        color: 0xFF43A047,
        templateType: CollectionTemplateType.custom,
      );
      await collections.createCollection(
        name: 'Drink Water',
        color: 0xFF2196F3,
        templateType: CollectionTemplateType.habit,
      );
      await add('Book dentist', collectionId: health);
      await pumpApp(tester);

      expect(find.textContaining('Health', findRichText: true), findsOneWidget);
      // The habit task "Drink Water" is in the Drink Water collection, which
      // adds nothing, so it is not repeated under the title.
      expect(find.text('Drink Water'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('the menu offers what applies', (tester) async {
      await add('Logged today');
      await add(
        'From earlier',
        created: yesterday.add(const Duration(hours: 12)),
      );
      await pumpApp(tester);

      Future<void> openMenuFor(String title) async {
        final tile = find.ancestor(
          of: find.text(title),
          matching: find.byType(ListTile),
        );
        await tester.tap(
          find.descendant(
            of: tile,
            matching: find.byType(PopupMenuButton<EntryAction>),
          ),
        );
        await tester.pumpAndSettle();
      }

      await openMenuFor('Logged today');
      expect(find.text('Mark done'), findsOneWidget);
      expect(find.text('Move to another day…'), findsOneWidget);
      expect(find.text('Move to today'), findsNothing);
      expect(find.text('Migrate'), findsNothing);
      await tester.tapAt(const Offset(5, 5)); // dismiss the menu
      await tester.pumpAndSettle();

      await openMenuFor('From earlier');
      expect(find.text('Move to today'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('search and collection results say when they are from', (
      tester,
    ) async {
      await add('Buy milk', created: yesterday.add(const Duration(hours: 12)));
      await pumpApp(tester);

      await tester.tap(find.byTooltip('Search entries'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('searchField')), 'milk');
      await tester.pumpAndSettle();

      expect(find.text('Yesterday'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('adding to a long list scrolls to the new entry', (
      tester,
    ) async {
      for (var i = 0; i < 18; i++) {
        await add('Task $i');
      }
      await pumpApp(tester);
      // The newest of the existing ones is below the fold.
      final list = find.byType(SingleChildScrollView).first;
      expect(
        tester.getRect(list).contains(tester.getCenter(find.text('Task 17'))),
        isFalse,
      );

      await tester.enterText(find.byType(TextField), 'Brand new');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        tester.getRect(list).contains(tester.getCenter(find.text('Brand new'))),
        isTrue,
      );

      await disposeApp(tester);
    });

    testWidgets('adding to a short list does not move it', (tester) async {
      await add('Only one');
      await pumpApp(tester);
      final before = top(tester, 'Only one');

      await tester.enterText(find.byType(TextField), 'Second');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(top(tester, 'Only one'), before);
      expect(find.text('Second'), findsOneWidget);

      await disposeApp(tester);
    });

    group('swiping', () {
      testWidgets('right marks done, and again marks it open', (tester) async {
        await add('Buy milk');
        await pumpApp(tester);

        await tester.drag(find.text('Buy milk'), const Offset(600, 0));
        await tester.pumpAndSettle();

        expect((await stored()).single.status, EntryStatus.done);
        expect(find.text('Buy milk'), findsOneWidget); // still in the list

        await tester.drag(find.text('Buy milk'), const Offset(600, 0));
        await tester.pumpAndSettle();

        expect((await stored()).single.status, EntryStatus.open);

        await disposeApp(tester);
      });

      testWidgets('left drops it, with an undo', (tester) async {
        await add('Buy milk');
        await pumpApp(tester);

        await tester.drag(find.text('Buy milk'), const Offset(-600, 0));
        await tester.pumpAndSettle();

        expect((await stored()).single.status, EntryStatus.dropped);
        expect(find.text('Dropped \u201cBuy milk\u201d'), findsOneWidget);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect((await stored()).single.status, EntryStatus.open);

        await disposeApp(tester);
      });

      testWidgets('past records cannot be swiped into a different state', (
        tester,
      ) async {
        final id = await add(
          'Never mind',
          created: yesterday.add(const Duration(hours: 12)),
        );
        final e = (await repo.getById(id))!;
        await repo.updateEntry(e.copyWith(status: EntryStatus.dropped));
        await pumpApp(tester);
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();

        await tester.drag(find.text('Never mind'), const Offset(600, 0));
        await tester.pumpAndSettle();
        await tester.drag(find.text('Never mind'), const Offset(-600, 0));
        await tester.pumpAndSettle();

        expect((await stored()).single.status, EntryStatus.dropped);

        await disposeApp(tester);
      });
    });
  });
}
