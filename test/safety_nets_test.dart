import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/backup_repository.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/ui/common/entry_actions.dart';
import 'package:adhd_bujo/ui/edit_entry/edit_entry_screen.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:adhd_bujo/util/duration_options.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  late AppDatabase db;
  late EntryRepository repo;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = EntryRepository(db);
  });

  // If a test fails with the app still on screen, the database can't close
  // until the widgets are gone; don't let that turn one failure into a hang.
  tearDown(
    () => db.close().timeout(const Duration(seconds: 2), onTimeout: () {}),
  );

  Future<List<Entry>> stored() =>
      (db.select(db.entries)..orderBy([(e) => OrderingTerm.asc(e.id)])).get();

  Widget providers(Widget child) => ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      notificationServiceProvider.overrideWithValue(FakeNotificationService()),
    ],
    child: child,
  );

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(providers(const BujoApp()));
    await tester.pumpAndSettle();
  }

  // See test/widget_test.dart for why this is needed.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  // ------------------------------------------------------------------ 1
  group('durations that are not in the picker', () {
    test('the picker always includes the current value, in order', () {
      expect(durationOptionsFor(null), defaultDurationOptions);
      expect(durationOptionsFor(30), defaultDurationOptions);
      expect(durationOptionsFor(20), [15, 20, 30, 45, 60, 90, 120, 180, 240]);
      expect(durationOptionsFor(300).last, 300);
      expect(durationOptionsFor(20).where((m) => m == 20), hasLength(1));
    });

    test('the standard options now reach four hours', () {
      expect(defaultDurationOptions.last, 240);
      expect(defaultDurationOptions, containsAll([120, 180, 240]));
    });

    testWidgets('an entry with a 20 minute duration opens, and keeps it', (
      tester,
    ) async {
      final id = await repo.createEntry(
        content: 'Imported',
        type: EntryType.event,
        timestamp: DateTime(2026, 12, 22, 9),
        duration: 20,
      );
      final entry = (await repo.getById(id))!;
      await tester.pumpWidget(
        providers(MaterialApp(home: EditEntryScreen(entry: entry))),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('20 min'), findsOneWidget);

      // Saving without touching it must not change it.
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      expect((await stored()).single.duration, 20);

      await disposeApp(tester);
    });

    test('a backup with a non-positive duration is rejected', () async {
      final notifications = FakeNotificationService();
      final backup = BackupRepository(
        db,
        notifications,
        CollectionRepository(db, repo, notifications),
      );
      String file(Object? duration) =>
          '''
{"format":"adhd_bujo_backup","version":1,"collections":[],
 "entries":[{"id":1,"content":"x","type":"event","status":"open",
  "timestamp":null,"plannedDate":null,"duration":$duration,
  "collectionId":null,"createdAt":"2026-12-21T09:00:00"}]}''';

      for (final bad in ['0', '-5']) {
        expect(
          () => backup.inspect(file(bad)),
          throwsA(
            isA<BackupFormatException>().having(
              (e) => e.message,
              'message',
              contains('more than zero'),
            ),
          ),
          reason: 'duration $bad',
        );
      }
      expect(backup.inspect(file('null')).entries, 1);
      expect(backup.inspect(file('20')).entries, 1);
    });
  });

  // ------------------------------------------------------------------ 2
  group('leaving the edit screen with unsaved changes', () {
    late Entry entry;

    Future<void> openEditor(WidgetTester tester) async {
      final id = await repo.createEntry(
        content: 'Buy milk',
        type: EntryType.task,
      );
      entry = (await repo.getById(id))!;
      await tester.pumpWidget(
        providers(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => EditEntryScreen(entry: entry),
                      ),
                    ),
                    child: const Text('Open editor'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(
        find.byKey(const Key('editEntryContentField')),
        text,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('with no changes, back just leaves', (tester) async {
      await openEditor(tester);

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Save your changes?'), findsNothing);
      expect(find.byType(EditEntryScreen), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('with changes, back asks; Keep editing stays put', (
      tester,
    ) async {
      await openEditor(tester);
      await type(tester, 'Buy oat milk');

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Save your changes?'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();

      expect(find.byType(EditEntryScreen), findsOneWidget);
      expect(find.text('Buy oat milk'), findsOneWidget);
      expect((await stored()).single.content, 'Buy milk');

      await disposeApp(tester);
    });

    testWidgets('Discard leaves and changes nothing', (tester) async {
      await openEditor(tester);
      await type(tester, 'Buy oat milk');

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.byType(EditEntryScreen), findsNothing);
      expect((await stored()).single.content, 'Buy milk');

      await disposeApp(tester);
    });

    testWidgets('Save stores the changes and leaves', (tester) async {
      await openEditor(tester);
      await type(tester, 'Buy oat milk');

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.byType(EditEntryScreen), findsNothing);
      expect((await stored()).single.content, 'Buy oat milk');

      await disposeApp(tester);
    });

    testWidgets('typing something and then undoing it is not a change', (
      tester,
    ) async {
      await openEditor(tester);
      await type(tester, 'Buy milkshake');
      await type(tester, 'Buy milk');

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Save your changes?'), findsNothing);
      expect(find.byType(EditEntryScreen), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('other changes count too, such as the type', (tester) async {
      await openEditor(tester);
      await tester.tap(find.text('Note'));
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Save your changes?'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('an emptied entry cannot be saved, from either place', (
      tester,
    ) async {
      await openEditor(tester);
      await type(tester, '');

      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Add some text first.'), findsOneWidget);
      expect(find.byType(EditEntryScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.byType(EditEntryScreen), findsOneWidget);
      expect((await stored()).single.content, 'Buy milk');

      await disposeApp(tester);
    });
  });

  // ------------------------------------------------------------------ 3
  group('undo', () {
    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byType(PopupMenuButton<EntryAction>).first);
      await tester.pumpAndSettle();
    }

    Future<void> undo(WidgetTester tester) async {
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
    }

    testWidgets('dropping an entry can be undone', (tester) async {
      await repo.createEntry(content: 'Buy milk', type: EntryType.task);
      await pumpApp(tester);

      await openMenu(tester);
      await tester.tap(find.text('Drop'));
      await tester.pumpAndSettle();

      expect(find.text('Dropped \u201cBuy milk\u201d'), findsOneWidget);
      expect((await stored()).single.status, EntryStatus.dropped);

      await undo(tester);

      expect((await stored()).single.status, EntryStatus.open);
      expect(find.text('Buy milk'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('deleting an entry can be undone, id and all', (tester) async {
      final id = await repo.createEntry(
        content: 'Dentist',
        type: EntryType.event,
        timestamp: dateOnly(
          DateTime.now(),
        ).add(const Duration(hours: 9, minutes: 30)),
        duration: 45,
      );
      final before = (await repo.getById(id))!;
      await pumpApp(tester);

      await openMenu(tester);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Deleted \u201cDentist\u201d'), findsOneWidget);
      expect(await stored(), isEmpty);

      await undo(tester);

      expect(await stored(), [before]);

      await disposeApp(tester);
    });

    testWidgets('undoing a delete after the collection is gone still works', (
      tester,
    ) async {
      final notifications = FakeNotificationService();
      final collectionId = await CollectionRepository(db, repo, notifications)
          .createCollection(
            name: 'Health',
            color: 1,
            templateType: CollectionTemplateType.custom,
          );
      await repo.createEntry(
        content: 'Dentist',
        type: EntryType.task,
        collectionId: collectionId,
      );
      await pumpApp(tester);

      await openMenu(tester);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await CollectionRepository(
        db,
        repo,
        notifications,
      ).deleteCollection(collectionId);

      await undo(tester);

      final restored = (await stored()).single;
      expect(restored.content, 'Dentist');
      expect(restored.collectionId, isNull);

      await disposeApp(tester);
    });

    testWidgets('migrating an entry can be undone', (tester) async {
      final yesterday = dateOnly(
        DateTime.now(),
      ).subtract(const Duration(days: 1));
      final id = await repo.createEntry(
        content: 'Old task',
        type: EntryType.task,
      );
      final original = (await repo.getById(id))!;
      await repo.updateEntry(
        original.copyWith(createdAt: yesterday.add(const Duration(hours: 12))),
      );
      await pumpApp(tester);

      await openMenu(tester);
      await tester.tap(find.text('Move to today'));
      await tester.pumpAndSettle();

      expect(await stored(), hasLength(2));
      expect(find.text('Moved \u201cOld task\u201d to today'), findsOneWidget);

      await undo(tester);

      final after = await stored();
      expect(after, hasLength(1));
      expect(after.single.status, EntryStatus.open);

      await disposeApp(tester);
    });

    testWidgets('Move all to today can be undone in one go', (tester) async {
      final yesterday = dateOnly(
        DateTime.now(),
      ).subtract(const Duration(days: 1));
      for (final title in ['One', 'Two', 'Three']) {
        final id = await repo.createEntry(content: title, type: EntryType.task);
        final e = (await repo.getById(id))!;
        await repo.updateEntry(
          e.copyWith(createdAt: yesterday.add(const Duration(hours: 12))),
        );
      }
      await pumpApp(tester);

      await tester.tap(find.text('Move all to today'));
      await tester.pumpAndSettle();

      expect(await stored(), hasLength(6));
      expect(find.text('Moved 3 tasks to today'), findsOneWidget);

      await undo(tester);

      final after = await stored();
      expect(after, hasLength(3));
      expect(after.map((e) => e.status), everyElement(EntryStatus.open));
      expect(find.text('Unfinished from earlier (3)'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('deleting from the edit screen offers undo on the screen '
        'you return to', (tester) async {
      await repo.createEntry(content: 'Buy milk', type: EntryType.task);
      await pumpApp(tester);

      await tester.tap(find.text('Buy milk'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.byType(EditEntryScreen), findsNothing);
      expect(find.text('Deleted \u201cBuy milk\u201d'), findsOneWidget);

      await undo(tester);

      expect(find.text('Buy milk'), findsOneWidget);
      expect(await stored(), hasLength(1));

      await disposeApp(tester);
    });

    test('repository: restoreEntry and undoMigration', () async {
      final id = await repo.createEntry(content: 'x', type: EntryType.task);
      final entry = (await repo.getById(id))!;
      await repo.deleteEntry(id);

      await repo.restoreEntry(entry);
      expect(await repo.getById(id), entry);

      final copyId = await repo.migrateEntry(id);
      await repo.undoMigration(
        originalId: id,
        copyId: copyId,
        originalStatus: EntryStatus.open,
      );
      expect(await stored(), [entry]);
    });
  });

  // ------------------------------------------------------------------ 4
  group('marking done', () {
    testWidgets('the bullet is a 48 by 48 target, and its whole area works', (
      tester,
    ) async {
      await repo.createEntry(content: 'Buy milk', type: EntryType.task);
      await pumpApp(tester);

      final bullet = find.byIcon(Icons.fiber_manual_record);
      final target = find
          .ancestor(of: bullet, matching: find.byType(GestureDetector))
          .first;
      expect(tester.getSize(target), const Size(48, 48));

      // 18 dp from the 10 dp dot: well outside it, still inside the target.
      await tester.tapAt(tester.getCenter(bullet) + const Offset(-18, 0));
      await tester.pumpAndSettle();

      expect((await stored()).single.status, EntryStatus.done);

      await disposeApp(tester);
    });

    testWidgets('screen readers hear what the bullet does', (tester) async {
      final handle = tester.ensureSemantics();
      await repo.createEntry(content: 'Buy milk', type: EntryType.task);
      await pumpApp(tester);

      expect(find.bySemanticsLabel('Mark done'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.fiber_manual_record));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Mark open'), findsOneWidget);

      handle.dispose();
      await disposeApp(tester);
    });

    testWidgets('a dropped entry in the past is a record, not a checkbox', (
      tester,
    ) async {
      final yesterday = dateOnly(
        DateTime.now(),
      ).subtract(const Duration(days: 1));
      final id = await repo.createEntry(
        content: 'Never mind',
        type: EntryType.task,
      );
      final e = (await repo.getById(id))!;
      await repo.updateEntry(
        e.copyWith(
          createdAt: yesterday.add(const Duration(hours: 12)),
          status: EntryStatus.dropped,
        ),
      );
      await pumpApp(tester);
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect((await stored()).single.status, EntryStatus.dropped);

      await disposeApp(tester);
    });
  });
}
