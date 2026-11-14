import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/backup_repository.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/backup_providers.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_backup_files.dart';
import 'fakes/in_memory_backup_archive.dart';
import 'fakes/fake_notification_service.dart';

void main() {
  late AppDatabase db;
  late EntryRepository entries;
  late FakeBackupFiles files;
  late InMemoryBackupArchive archive;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    entries = EntryRepository(db);
    files = FakeBackupFiles();
    archive = InMemoryBackupArchive();
  });

  /// A backup file containing [titles] as tasks, made on a throwaway database.
  Future<String> backupWith(List<String> titles) async {
    final other = AppDatabase.forTesting(NativeDatabase.memory());
    final notifications = FakeNotificationService();
    final otherEntries = EntryRepository(other);
    for (final title in titles) {
      await otherEntries.createEntry(content: title, type: EntryType.task);
    }
    final json = await BackupRepository(
      other,
      notifications,
      CollectionRepository(other, otherEntries, notifications),
    ).exportJson();
    await other.close();
    return json;
  }

  Future<void> openBackupScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          notificationServiceProvider.overrideWithValue(
            FakeNotificationService(),
          ),
          backupFilesProvider.overrideWithValue(files),
          backupArchiveProvider.overrideWithValue(archive),
        ],
        child: const BujoApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Collections'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Backup and restore'));
    await tester.pumpAndSettle();
  }

  // See test/widget_test.dart for why this is needed.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets('exporting saves a dated JSON file and says what it saved', (
    tester,
  ) async {
    await entries.createEntry(content: 'Buy milk', type: EntryType.task);
    await openBackupScreen(tester);

    await tester.tap(find.text('Export backup'));
    await tester.pumpAndSettle();

    expect(files.saved, hasLength(1));
    expect(
      files.saved.single.fileName,
      matches(r'^adhd_bujo_backup_\d{4}-\d{2}-\d{2}\.json$'),
    );
    expect(files.saved.single.contents, contains('Buy milk'));
    expect(find.text('Backed up 1 entry and 0 collections.'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('cancelling the save dialog shows no confirmation', (
    tester,
  ) async {
    files.saveResult = false;
    await openBackupScreen(tester);

    await tester.tap(find.text('Export backup'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Backed up'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('restoring asks first, then replaces everything', (tester) async {
    await entries.createEntry(content: 'Current entry', type: EntryType.task);
    files.pickResult = await backupWith(['From backup A', 'From backup B']);
    await openBackupScreen(tester);

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();

    expect(find.text('Replace everything?'), findsOneWidget);
    expect(find.textContaining('1 entry and 0 collections'), findsOneWidget);
    expect(find.textContaining('2 entries and 0 collections'), findsOneWidget);
    // Nothing has changed yet.
    expect((await db.select(db.entries).get()).map((e) => e.content), [
      'Current entry',
    ]);

    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();

    expect((await db.select(db.entries).get()).map((e) => e.content), [
      'From backup A',
      'From backup B',
    ]);
    expect(find.text('Restored 2 entries and 0 collections.'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('cancelling the confirmation keeps current data', (tester) async {
    await entries.createEntry(content: 'Current entry', type: EntryType.task);
    files.pickResult = await backupWith(['From backup']);
    await openBackupScreen(tester);

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect((await db.select(db.entries).get()).map((e) => e.content), [
      'Current entry',
    ]);
    expect(find.textContaining('Restored'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('a bad file is explained without a confirmation dialog', (
    tester,
  ) async {
    await entries.createEntry(content: 'Current entry', type: EntryType.task);
    files.pickResult = 'definitely not a backup';
    await openBackupScreen(tester);

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();

    expect(find.text('Replace everything?'), findsNothing);
    expect(find.text('This file is not valid JSON.'), findsOneWidget);
    expect((await db.select(db.entries).get()).map((e) => e.content), [
      'Current entry',
    ]);

    await disposeApp(tester);
  });

  testWidgets('cancelling the file picker does nothing', (tester) async {
    files.pickResult = null;
    await openBackupScreen(tester);

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();

    expect(find.text('Replace everything?'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('a restore saves the current data and lists it for undo', (
    tester,
  ) async {
    await entries.createEntry(content: 'Current entry', type: EntryType.task);
    files.pickResult = await backupWith(['From backup']);
    await openBackupScreen(tester);
    expect(find.text('No automatic backups yet.'), findsOneWidget);

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('saved as a backup first'), findsOneWidget);
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();

    expect(find.text('No automatic backups yet.'), findsNothing);
    expect(find.textContaining('Before a restore'), findsOneWidget);

    // Tapping it restores the entry that was replaced.
    await tester.tap(find.textContaining('Before a restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();

    expect((await db.select(db.entries).get()).map((e) => e.content), [
      'Current entry',
    ]);

    await disposeApp(tester);
  });

  testWidgets('daily backups are listed and can be restored', (tester) async {
    archive.files['auto_2026-11-10.json'] = await backupWith(['Old day']);
    await entries.createEntry(content: 'Current entry', type: EntryType.task);
    await openBackupScreen(tester);

    expect(find.textContaining('Daily · Tuesday, November 10'), findsOneWidget);

    await tester.tap(find.textContaining('Daily · Tuesday, November 10'));
    await tester.pumpAndSettle();
    expect(find.text('Replace everything?'), findsOneWidget);
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();

    expect((await db.select(db.entries).get()).map((e) => e.content), [
      'Old day',
    ]);

    await disposeApp(tester);
  });
}
