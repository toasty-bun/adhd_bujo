import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/util/habit_days.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';

// Mon Dec 21 2026 ... Wed Dec 23 2026.
DateTime day(int d, [int hour = 8]) => DateTime(2026, 12, d, hour);

void main() {
  late AppDatabase db;
  late EntryRepository entries;
  late FakeNotificationService notifications;
  late CollectionRepository collections;
  var now = day(21);

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    now = day(21);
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

  tearDown(
    () => db.close().timeout(const Duration(seconds: 2), onTimeout: () {}),
  );

  Future<int> habit(String name, {Set<int>? days}) =>
      collections.createCollection(
        name: name,
        color: 0xFFE53935,
        templateType: CollectionTemplateType.habit,
        habitWeekdays: days,
      );

  Future<int> list(String name) => collections.createCollection(
    name: name,
    color: 0xFFE53935,
    templateType: CollectionTemplateType.custom,
  );

  /// A plain query: waiting on a watch stream's first value would need the
  /// fake clock of widget tests to advance.
  Future<List<Entry>> inCollection(int id) =>
      (db.select(db.entries)..where((e) => e.collectionId.equals(id))).get();

  Future<void> edit(
    int id, {
    String? name,
    int? color,
    CollectionTemplateType? type,
    Set<int>? days,
  }) async {
    final c = (await collections.getById(id))!;
    await collections.editCollection(
      id,
      name: name ?? c.name,
      color: color ?? c.color,
      templateType: type ?? c.templateType,
      habitWeekdays: days ?? maskToWeekdays(c.habitWeekdays),
    );
  }

  group('renaming', () {
    test(
      'a habit\'s open daily task takes the new name; done ones keep theirs',
      () async {
        final id = await habit('Gym');
        final todays = (await inCollection(id)).single;
        // Yesterday's, already done.
        final doneId = await entries.createEntry(
          content: 'Gym',
          type: EntryType.task,
          collectionId: id,
        );
        await entries.updateStatus(doneId, EntryStatus.done);

        await edit(id, name: 'Workout');

        expect((await entries.getById(todays.id))!.content, 'Workout');
        expect((await entries.getById(doneId))!.content, 'Gym');
        expect((await collections.getById(id))!.name, 'Workout');
      },
    );

    test(
      'only the habit\'s own tasks are renamed, not other entries in it',
      () async {
        final id = await habit('Gym');
        final other = await entries.createEntry(
          content: 'Buy new trainers',
          type: EntryType.task,
          collectionId: id,
        );
        final note = await entries.createEntry(
          content: 'Gym',
          type: EntryType.note,
          collectionId: id,
        );

        await edit(id, name: 'Workout');

        expect((await entries.getById(other))!.content, 'Buy new trainers');
        expect((await entries.getById(note))!.content, 'Gym'); // not a task
      },
    );

    test('entries in other collections are left alone', () async {
      final gym = await habit('Gym');
      final other = await habit('Run');
      final theirs = (await inCollection(other)).single;

      await edit(gym, name: 'Run'); // same name as the other habit

      expect((await entries.getById(theirs.id))!.content, 'Run');
      expect((await inCollection(gym)).single.content, 'Run');
    });

    test('renamed tasks still get dropped when the day passes', () async {
      final id = await habit('Gym');
      await edit(id, name: 'Workout');

      now = day(22); // tomorrow: yesterday's open task is stale
      await collections.generateDueHabitEntries();

      final all = await inCollection(id);
      expect(all.where((e) => e.status == EntryStatus.open), hasLength(1));
      expect(all.where((e) => e.status == EntryStatus.dropped), hasLength(1));
    });

    test('the reminder moves to the new name', () async {
      final id = await habit('Gym');
      await collections.setReminder(id, hour: 7, minute: 30);

      await edit(id, name: 'Workout');

      expect(notifications.scheduled[id]!.title, 'Workout');
      expect(notifications.scheduled[id]!.hour, 7);
    });

    test('a plain list is renamed without touching its entries', () async {
      final id = await list('Reading');
      final entry = await entries.createEntry(
        content: 'Reading',
        type: EntryType.task,
        collectionId: id,
      );

      await edit(id, name: 'Books');

      expect((await collections.getById(id))!.name, 'Books');
      expect((await entries.getById(entry))!.content, 'Reading');
    });

    test('the name is trimmed, and a blank one changes nothing', () async {
      final id = await list('Reading');

      await edit(id, name: '  Books  ');
      expect((await collections.getById(id))!.name, 'Books');

      await edit(id, name: '   ', color: 0xFF1E88E5);
      final c = (await collections.getById(id))!;
      expect(c.name, 'Books');
      expect(c.color, 0xFFE53935); // nothing at all was applied
    });

    test('an unknown collection is quietly ignored', () async {
      await collections.editCollection(
        999,
        name: 'Ghost',
        color: 1,
        templateType: CollectionTemplateType.custom,
      );

      expect(await db.select(db.collections).get(), isEmpty);
    });
  });

  group('recoloring', () {
    test('changes the color and nothing else', () async {
      final id = await habit('Gym', days: {1, 3, 5});
      await collections.setReminder(id, hour: 7, minute: 0);
      final before = (await collections.getById(id))!;
      final tasksBefore = await inCollection(id);

      await edit(id, color: 0xFF1E88E5);

      final after = (await collections.getById(id))!;
      expect(after.color, 0xFF1E88E5);
      expect(after.copyWith(color: before.color), before);
      expect(await inCollection(id), tasksBefore);
    });
  });

  group('habit to custom', () {
    test(
      'stops the daily tasks, reminder and days, keeps the entries',
      () async {
        final id = await habit('Gym', days: {1, 3, 5});
        await collections.setReminder(id, hour: 7, minute: 0);
        final entriesBefore = await inCollection(id);

        await edit(id, type: CollectionTemplateType.custom);

        final c = (await collections.getById(id))!;
        expect(c.templateType, CollectionTemplateType.custom);
        expect(c.habitWeekdays, isNull);
        expect(c.reminderMinutesSinceMidnight, isNull);
        expect(notifications.cancelled, contains(id));
        expect(await inCollection(id), entriesBefore);

        now = day(23); // a day it would have run
        await collections.generateDueHabitEntries();
        expect(await inCollection(id), hasLength(entriesBefore.length));
      },
    );

    test(
      'and a rename in the same edit leaves the old tasks as they were',
      () async {
        final id = await habit('Gym');

        await edit(
          id,
          name: 'Fitness list',
          type: CollectionTemplateType.custom,
        );

        expect((await inCollection(id)).single.content, 'Gym');
      },
    );
  });

  group('custom to habit', () {
    test('starts it: today\'s task appears', () async {
      final id = await list('Stretching');
      expect(await inCollection(id), isEmpty);

      await edit(id, type: CollectionTemplateType.habit, days: everyWeekday);

      final c = (await collections.getById(id))!;
      expect(c.templateType, CollectionTemplateType.habit);
      expect(c.habitWeekdays, isNull);
      expect((await inCollection(id)).single.content, 'Stretching');
    });

    test('with days that skip today, it waits', () async {
      final id = await list('Stretching');

      await edit(
        id,
        type: CollectionTemplateType.habit,
        days: {2, 4},
      ); // Tue, Thu

      expect(await inCollection(id), isEmpty);
      expect(
        (await collections.getById(id))!.habitWeekdays,
        weekdaysToMask({2, 4}),
      );

      now = day(22); // Tuesday
      await collections.generateDueHabitEntries();
      expect(await inCollection(id), hasLength(1));
    });

    test('existing entries are untouched', () async {
      final id = await list('Stretching');
      final old = await entries.createEntry(
        content: 'Hamstrings',
        type: EntryType.task,
        collectionId: id,
      );

      await edit(id, type: CollectionTemplateType.habit);

      expect((await entries.getById(old))!.content, 'Hamstrings');
    });
  });

  test('editing a habit keeps its reminder and changes its days', () async {
    final id = await habit('Gym');
    await collections.setReminder(id, hour: 7, minute: 30);

    await edit(id, days: {1, 3});

    final c = (await collections.getById(id))!;
    expect(c.reminderMinutesSinceMidnight, 7 * 60 + 30);
    expect(notifications.scheduled[id]!.weekdays, {1, 3});
  });

  group('on screen', () {
    Future<void> openCollection(WidgetTester tester, String name) async {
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
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }

    Future<void> openEditor(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Edit collection'));
      await tester.pumpAndSettle();
    }

    // See test/widget_test.dart for why this is needed.
    Future<void> disposeApp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }

    Finder inAppBar(String text) =>
        find.descendant(of: find.byType(AppBar), matching: find.text(text));

    testWidgets('the editor opens with what is there now', (tester) async {
      await habit('Gym', days: {1, 3, 5});
      await openCollection(tester, 'Gym');
      await openEditor(tester);

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('editCollectionNameField')))
            .controller!
            .text,
        'Gym',
      );
      expect(find.text('Repeats on'), findsOneWidget);
      expect(
        tester.widget<FilterChip>(find.byKey(const Key('habitDay_1'))).selected,
        isTrue,
      );
      expect(
        tester.widget<FilterChip>(find.byKey(const Key('habitDay_2'))).selected,
        isFalse,
      );

      await disposeApp(tester);
    });

    testWidgets('renaming shows in the title and in the list', (tester) async {
      final id = await list('Reading');
      await openCollection(tester, 'Reading');
      await openEditor(tester);

      await tester.enterText(
        find.byKey(const Key('editCollectionNameField')),
        'Books',
      );
      await tester.tap(find.byKey(const Key('saveCollection')));
      await tester.pumpAndSettle();

      expect(inAppBar('Books'), findsOneWidget);
      expect((await collections.getById(id))!.name, 'Books');

      await disposeApp(tester);
    });

    testWidgets('a color can be chosen', (tester) async {
      final id = await list('Reading');
      await openCollection(tester, 'Reading');
      await openEditor(tester);

      const blue = Color(0xFF1E88E5);
      await tester.tap(find.byKey(Key('paletteColor_${blue.toARGB32()}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('saveCollection')));
      await tester.pumpAndSettle();

      expect((await collections.getById(id))!.color, blue.toARGB32());

      await disposeApp(tester);
    });

    testWidgets('a blank name cannot be saved', (tester) async {
      await list('Reading');
      await openCollection(tester, 'Reading');
      await openEditor(tester);

      await tester.enterText(
        find.byKey(const Key('editCollectionNameField')),
        '   ',
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('saveCollection')))
            .onPressed,
        isNull,
      );

      await disposeApp(tester);
    });

    testWidgets('dismissing the editor changes nothing', (tester) async {
      final id = await list('Reading');
      await openCollection(tester, 'Reading');
      await openEditor(tester);
      await tester.enterText(
        find.byKey(const Key('editCollectionNameField')),
        'Books',
      );

      await tester.tapAt(const Offset(5, 5)); // outside the sheet
      await tester.pumpAndSettle();

      expect((await collections.getById(id))!.name, 'Reading');

      await disposeApp(tester);
    });

    testWidgets('turning a habit into a list asks first', (tester) async {
      final id = await habit('Gym');
      await openCollection(tester, 'Gym');
      expect(find.byKey(const Key('editHabitDays')), findsOneWidget);
      await openEditor(tester);

      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('saveCollection')));
      await tester.pumpAndSettle();
      expect(find.text('Turn this into a plain list?'), findsOneWidget);

      // Cancel: nothing changes, and the editor is still there.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        (await collections.getById(id))!.templateType,
        CollectionTemplateType.habit,
      );
      expect(find.byKey(const Key('saveCollection')), findsOneWidget);

      await tester.tap(find.byKey(const Key('saveCollection')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turn into a list'));
      await tester.pumpAndSettle();

      expect(
        (await collections.getById(id))!.templateType,
        CollectionTemplateType.custom,
      );
      // The habit parts of the page are gone.
      expect(find.byKey(const Key('editHabitDays')), findsNothing);
      expect(find.text('Set reminder'), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('turning a list into a habit lets you pick the days and '
        'starts it', (tester) async {
      final id = await list('Stretching');
      await openCollection(tester, 'Stretching');
      await openEditor(tester);
      expect(find.text('Repeats on'), findsNothing);

      await tester.tap(find.text('Habit'));
      await tester.pumpAndSettle();
      expect(find.text('Repeats on'), findsOneWidget);
      await tester.tap(find.byKey(const Key('saveCollection')));
      await tester.pumpAndSettle();

      expect(
        (await collections.getById(id))!.templateType,
        CollectionTemplateType.habit,
      );
      expect(find.text('Repeats: Every day'), findsOneWidget);
      expect((await inCollection(id)), hasLength(1)); // today's task

      await disposeApp(tester);
    });

    testWidgets('the sheets say what each kind is', (tester) async {
      await list('Reading');
      await openCollection(tester, 'Reading');
      await openEditor(tester);
      expect(find.text('A list you add to yourself.'), findsOneWidget);

      await tester.tap(find.text('Habit'));
      await tester.pumpAndSettle();
      expect(
        find.text('Adds a task for you on the days you choose, with a streak.'),
        findsOneWidget,
      );

      await disposeApp(tester);
    });
  });
}
