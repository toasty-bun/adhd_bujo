import 'dart:io';

import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/backup_repository.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/services/auto_backup_service.dart';
import 'package:adhd_bujo/services/backup_archive.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'fakes/fake_notification_service.dart';
import 'fakes/in_memory_backup_archive.dart';

void main() {
  late AppDatabase db;
  late EntryRepository entries;
  late BackupRepository backup;
  late InMemoryBackupArchive archive;
  late AutoBackupService service;
  var now = DateTime(2026, 11, 14, 15, 22, 9);

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    now = DateTime(2026, 11, 14, 15, 22, 9);
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final notifications = FakeNotificationService();
    entries = EntryRepository(db);
    backup = BackupRepository(
      db,
      notifications,
      CollectionRepository(db, entries, notifications),
    );
    archive = InMemoryBackupArchive();
    service = AutoBackupService(backup, archive, clock: () => now);
  });

  tearDown(() => db.close());

  Future<void> addEntry(String content) =>
      entries.createEntry(content: content, type: EntryType.task);

  Future<List<String>> contents() async =>
      (await db.select(db.entries).get()).map((e) => e.content).toList();

  group('daily backup', () {
    test('writes one backup named for the day, and only one per day', () async {
      await addEntry('Buy milk');

      expect(await service.backupIfDue(), isTrue);
      expect(archive.files.keys, ['auto_2026-11-14.json']);

      now = now.add(const Duration(hours: 3));
      expect(await service.backupIfDue(), isFalse);
      expect(archive.files, hasLength(1));
    });

    test('writes a new one the next day', () async {
      await addEntry('Buy milk');
      await service.backupIfDue();

      now = DateTime(2026, 11, 15, 0, 0, 1);
      expect(await service.backupIfDue(), isTrue);

      expect(
        archive.files.keys,
        unorderedEquals(['auto_2026-11-14.json', 'auto_2026-11-15.json']),
      );
    });

    test('the file is a complete, restorable backup', () async {
      await addEntry('Buy milk');
      await service.backupIfDue();

      expect(archive.files['auto_2026-11-14.json'], contains('Buy milk'));
      expect(backup.inspect(archive.files['auto_2026-11-14.json']!).entries, 1);
    });

    test('never backs up an empty journal', () async {
      expect(await service.backupIfDue(), isFalse);
      expect(archive.files, isEmpty);
    });

    test('keeps only the newest ${AutoBackupService.keepDaily}', () async {
      await addEntry('Buy milk');
      for (var day = 1; day <= AutoBackupService.keepDaily + 6; day++) {
        now = DateTime(2026, 10, day, 12);
        await service.backupIfDue();
      }

      final names = archive.files.keys.toList()..sort();
      expect(names, hasLength(AutoBackupService.keepDaily));
      expect(names.first, 'auto_2026-10-07.json');
      expect(names.last, 'auto_2026-10-20.json');
    });
  });

  group('on/off setting', () {
    test('when off, no daily backup is written', () async {
      var enabled = false;
      service = AutoBackupService(
        backup,
        archive,
        clock: () => now,
        isEnabled: () async => enabled,
      );
      await addEntry('Buy milk');

      expect(await service.backupIfDue(), isFalse);
      expect(archive.files, isEmpty);

      // Turning it on takes effect on the very next call.
      enabled = true;
      expect(await service.backupIfDue(), isTrue);
      expect(archive.files.keys, ['auto_2026-11-14.json']);

      // And off again stops further backups, keeping what exists.
      enabled = false;
      now = now.add(const Duration(days: 1));
      expect(await service.backupIfDue(), isFalse);
      expect(archive.files.keys, ['auto_2026-11-14.json']);
    });

    test('when off, a restore still saves its safety copy', () async {
      service = AutoBackupService(
        backup,
        archive,
        clock: () => now,
        isEnabled: () async => false,
      );
      await addEntry('Current entry');

      await service.restoreSafely(await _backupWith(['From backup']));

      expect(
        archive.files.keys,
        ['before_restore_2026-11-14_152209.json'],
      );
    });
  });

  group('deleteAll', () {
    test('removes every stored backup and counts them', () async {
      archive.files
        ..['auto_2026-11-12.json'] = '{}'
        ..['before_restore_2026-11-13_091500.json'] = '{}'
        ..['notes.json'] = '{}';

      expect(await service.deleteAll(), 2);

      // Files it doesn't recognise are not its to delete.
      expect(archive.files.keys, ['notes.json']);
    });

    test('is fine when there is nothing to delete', () async {
      expect(await service.deleteAll(), 0);
    });
  });

  group('restoreSafely', () {
    test('saves the current data first, then restores', () async {
      await addEntry('Current entry');
      await addEntry('Another');
      final incoming = await _backupWith(['From backup']);

      final summary = await service.restoreSafely(incoming);

      expect(summary.entries, 1);
      expect(await contents(), ['From backup']);

      final safety = archive.files.entries.singleWhere(
        (f) => f.key.startsWith('before_restore_'),
      );
      expect(safety.key, 'before_restore_2026-11-14_152209.json');
      expect(backup.inspect(safety.value).entries, 2);
      expect(safety.value, contains('Current entry'));
    });

    test('the safety copy can undo the restore', () async {
      await addEntry('Current entry');
      await service.restoreSafely(await _backupWith(['From backup']));

      final undo = (await service.list()).singleWhere(
        (b) => b.kind == BackupKind.beforeRestore,
      );
      await service.restoreSafely(await service.read(undo));

      expect(await contents(), ['Current entry']);
    });

    test('an unusable file changes nothing and saves nothing', () async {
      await addEntry('Current entry');

      await expectLater(
        service.restoreSafely('not a backup'),
        throwsA(isA<BackupFormatException>()),
      );

      expect(await contents(), ['Current entry']);
      expect(archive.files, isEmpty);
    });

    test('restoring into an empty journal saves no safety copy', () async {
      await service.restoreSafely(await _backupWith(['From backup']));

      expect(archive.files, isEmpty);
      expect(await contents(), ['From backup']);
    });

    test('keeps only the newest ${AutoBackupService.keepBeforeRestore} safety '
        'copies, separately from daily ones', () async {
      await addEntry('Current entry');
      await service.backupIfDue();
      for (var i = 0; i < AutoBackupService.keepBeforeRestore + 3; i++) {
        now = now.add(const Duration(minutes: 1));
        await service.restoreSafely(await _backupWith(['Entry $i']));
      }

      final safety = archive.files.keys.where(
        (n) => n.startsWith('before_restore_'),
      );
      expect(safety, hasLength(AutoBackupService.keepBeforeRestore));
      expect(archive.files.keys, contains('auto_2026-11-14.json'));
    });
  });

  group('list', () {
    test(
      'is newest first, labels both kinds, and ignores stray files',
      () async {
        archive.files
          ..['auto_2026-11-12.json'] = '{}'
          ..['auto_2026-11-14.json'] = '{}'
          ..['before_restore_2026-11-13_091500.json'] = '{}'
          ..['notes.json'] = '{}'
          ..['auto_nonsense.json'] = '{}';

        final listed = await service.list();

        expect(listed.map((b) => b.name), [
          'auto_2026-11-14.json',
          'before_restore_2026-11-13_091500.json',
          'auto_2026-11-12.json',
        ]);
        expect(
          describeStoredBackup(listed[0]),
          'Daily · Saturday, November 14',
        );
        expect(
          describeStoredBackup(listed[1]),
          'Before a restore · Friday, November 13, 9:15 AM',
        );
      },
    );
  });

  group('DirectoryBackupArchive', () {
    late Directory temp;
    late DirectoryBackupArchive disk;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('bujo_archive_test');
      // A folder that doesn't exist yet, as on first launch.
      disk = DirectoryBackupArchive(
        () async => Directory(p.join(temp.path, 'backups')),
      );
    });

    tearDown(() => temp.delete(recursive: true));

    test('lists nothing before the folder exists', () async {
      expect(await disk.list(), isEmpty);
    });

    test('writes, reads, lists and deletes', () async {
      await disk.write('a.json', '{"a": 1}');
      await disk.write('b.json', '{"b": 2}');

      expect(await disk.list(), unorderedEquals(['a.json', 'b.json']));
      expect(await disk.read('a.json'), '{"a": 1}');

      await disk.write('a.json', '{"a": 3}');
      expect(await disk.read('a.json'), '{"a": 3}');

      await disk.delete('a.json');
      await disk.delete('missing.json'); // no error
      expect(await disk.list(), ['b.json']);
    });

    test('leaves no temp file behind and ignores non-json files', () async {
      await disk.write('a.json', '{}');
      await File(p.join(temp.path, 'backups', 'readme.txt')).writeAsString('x');

      expect(await disk.list(), ['a.json']);
      expect(
        Directory(
          p.join(temp.path, 'backups'),
        ).listSync().map((e) => p.basename(e.path)),
        isNot(contains('a.json.tmp')),
      );
    });
  });
}

/// A backup file containing [titles] as tasks, made on a throwaway database.
Future<String> _backupWith(List<String> titles) async {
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
