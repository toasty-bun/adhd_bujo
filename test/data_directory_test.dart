import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:seseragi/data/database.dart';
import 'package:seseragi/data/repositories/entry_repository.dart';
import 'package:seseragi/services/data_directory.dart';

void main() {
  late Directory root;
  late Directory documents; // where earlier versions kept everything
  late Directory app; // the app's own folder

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('seseragi_data_test');
    documents = await Directory(p.join(root.path, 'Documents')).create();
    app = Directory(p.join(root.path, 'AppData', 'Seseragi'));
  });

  tearDown(() => root.delete(recursive: true));

  File inDocuments(String name) => File(p.join(documents.path, name));
  File inApp(String name) => File(p.join(app.path, name));

  Future<void> writeBytes(File f, List<int> bytes) async {
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes);
  }

  /// The files an early version would have left in Documents.
  Future<void> seedOldFiles() async {
    await writeBytes(
      inDocuments(databaseFileName),
      List.generate(5000, (i) => i % 251),
    );
    await writeBytes(
      inDocuments(settingsFileName),
      utf8.encode('{"onboardingSeen":true}'),
    );
    await writeBytes(
      inDocuments('backups/auto_2026-12-20.json'),
      utf8.encode('{"a":1}'),
    );
    await writeBytes(
      inDocuments('backups/before_restore_2026-12-19_101500.json'),
      utf8.encode('{"b":2}'),
    );
  }

  group('migrateDataDirectory', () {
    test('has nothing to do on a first run, and creates nothing', () async {
      final result = await migrateDataDirectory(from: documents, to: app);

      expect(result, DataMigration.notNeeded);
      expect(await app.exists(), isFalse);
    });

    test('is not needed when the two folders are the same', () async {
      await seedOldFiles();

      expect(
        await migrateDataDirectory(from: documents, to: documents),
        DataMigration.notNeeded,
      );
    });

    test('copies the database, settings and backups, byte for byte', () async {
      await seedOldFiles();

      final result = await migrateDataDirectory(from: documents, to: app);

      expect(result, DataMigration.copied);
      for (final name in [
        databaseFileName,
        settingsFileName,
        'backups/auto_2026-12-20.json',
        'backups/before_restore_2026-12-19_101500.json',
      ]) {
        expect(
          await inApp(name).readAsBytes(),
          await inDocuments(name).readAsBytes(),
          reason: name,
        );
      }
    });

    test('never deletes or changes anything in the old folder', () async {
      await seedOldFiles();
      final before = {
        for (final f in documents.listSync(recursive: true).whereType<File>())
          f.path: await f.readAsBytes(),
      };

      await migrateDataDirectory(from: documents, to: app);

      final after = {
        for (final f in documents.listSync(recursive: true).whereType<File>())
          f.path: await f.readAsBytes(),
      };
      expect(after.keys, before.keys);
      for (final path in before.keys) {
        expect(after[path], before[path], reason: path);
      }
    });

    test(
      'a real database comes across with its data and keeps working',
      () async {
        var old = AppDatabase.forTesting(
          NativeDatabase(inDocuments(databaseFileName)),
        );
        final id = await EntryRepository(
          old,
        ).createEntry(content: 'Written before the move', type: EntryType.task);
        await old.close();

        await migrateDataDirectory(from: documents, to: app);

        final moved = AppDatabase.forTesting(
          NativeDatabase(inApp(databaseFileName)),
        );
        addTearDown(moved.close);
        final entry = (await EntryRepository(moved).getById(id))!;
        expect(entry.content, 'Written before the move');
        // And it takes new writes.
        await EntryRepository(
          moved,
        ).createEntry(content: 'After', type: EntryType.note);
        expect(await moved.select(moved.entries).get(), hasLength(2));
      },
    );

    test('the database\'s side files go with it', () async {
      await seedOldFiles();
      await writeBytes(inDocuments('$databaseFileName-wal'), [1, 2, 3]);
      await writeBytes(inDocuments('$databaseFileName-shm'), [4, 5]);

      await migrateDataDirectory(from: documents, to: app);

      expect(await inApp('$databaseFileName-wal').readAsBytes(), [1, 2, 3]);
      expect(await inApp('$databaseFileName-shm').readAsBytes(), [4, 5]);
    });

    test('only the app\'s own files are touched in a shared folder', () async {
      await seedOldFiles();
      await writeBytes(inDocuments('tax return.pdf'), [9]);
      await writeBytes(inDocuments('notes.json'), [9]);
      await writeBytes(inDocuments('backups/readme.txt'), [9]);
      await writeBytes(inDocuments('Photos/holiday.jpg'), [9]);

      await migrateDataDirectory(from: documents, to: app);

      final copied = app
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => p.relative(f.path, from: app.path))
          .toSet();
      expect(copied, {
        databaseFileName,
        settingsFileName,
        p.join('backups', 'auto_2026-12-20.json'),
        p.join('backups', 'before_restore_2026-12-19_101500.json'),
      });
    });

    test('leaves no temporary files behind', () async {
      await seedOldFiles();

      await migrateDataDirectory(from: documents, to: app);

      final names = app
          .listSync(recursive: true)
          .map((e) => p.basename(e.path));
      expect(names.where((n) => n.endsWith('.copying')), isEmpty);
    });

    test('once done it is never repeated, so newer data is safe', () async {
      await seedOldFiles();
      await migrateDataDirectory(from: documents, to: app);

      // Life goes on in the new location...
      await inApp(settingsFileName).writeAsString('{"changed":true}');
      await inApp(databaseFileName).writeAsBytes([7, 7, 7]);
      // ...and something new appears in the old one.
      await inDocuments('backups/auto_2026-12-21.json').writeAsString('{}');

      final again = await migrateDataDirectory(from: documents, to: app);

      expect(again, DataMigration.alreadyDone);
      expect(await inApp(settingsFileName).readAsString(), '{"changed":true}');
      expect(await inApp(databaseFileName).readAsBytes(), [7, 7, 7]);
      expect(await inApp('backups/auto_2026-12-21.json').exists(), isFalse);
    });

    test('a new folder that is already in use is left as it is', () async {
      await seedOldFiles();
      await writeBytes(inApp(databaseFileName), [1, 1, 1]);

      final result = await migrateDataDirectory(from: documents, to: app);

      expect(result, DataMigration.alreadyDone);
      expect(await inApp(databaseFileName).readAsBytes(), [1, 1, 1]);
    });

    test('an interrupted move starts over from the old files', () async {
      await seedOldFiles();
      // A previous attempt got as far as an old settings file and a stray
      // temporary copy, but never the database.
      await writeBytes(inApp(settingsFileName), utf8.encode('{"stale":true}'));
      await writeBytes(inApp('$databaseFileName.copying'), [0, 0]);

      final result = await migrateDataDirectory(from: documents, to: app);

      expect(result, DataMigration.copied);
      expect(
        await inApp(settingsFileName).readAsString(),
        '{"onboardingSeen":true}',
      );
      expect(
        await inApp(databaseFileName).readAsBytes(),
        await inDocuments(databaseFileName).readAsBytes(),
      );
      expect(await inApp('$databaseFileName.copying').exists(), isFalse);
    });

    test(
      'settings alone are brought across, and do not clobber later changes',
      () async {
        await writeBytes(
          inDocuments(settingsFileName),
          utf8.encode('{"old":1}'),
        );

        expect(
          await migrateDataDirectory(from: documents, to: app),
          DataMigration.copied,
        );
        expect(await inApp(settingsFileName).readAsString(), '{"old":1}');

        // The app starts up and creates its database in the new folder...
        await writeBytes(inApp(databaseFileName), [1]);
        await inApp(settingsFileName).writeAsString('{"new":1}');

        expect(
          await migrateDataDirectory(from: documents, to: app),
          DataMigration.alreadyDone,
        );
        expect(await inApp(settingsFileName).readAsString(), '{"new":1}');
      },
    );

    test(
      'a failure part-way leaves no database behind, so it is retried',
      () async {
        await seedOldFiles();
        // Something in the way of the settings file in the new folder.
        await Directory(
          p.join(app.path, settingsFileName),
        ).create(recursive: true);

        await expectLater(
          migrateDataDirectory(from: documents, to: app),
          throwsA(isA<FileSystemException>()),
        );
        // The database comes last, so it has not arrived and the move is not
        // mistaken for finished.
        expect(await inApp(databaseFileName).exists(), isFalse);

        await Directory(p.join(app.path, settingsFileName)).delete();
        expect(
          await migrateDataDirectory(from: documents, to: app),
          DataMigration.copied,
        );
        expect(await inApp(databaseFileName).exists(), isTrue);
        expect(
          await inApp(settingsFileName).readAsString(),
          '{"onboardingSeen":true}',
        );
      },
    );

    test('an empty backups folder is fine', () async {
      await seedOldFiles();
      for (final f in Directory(p.join(documents.path, 'backups')).listSync()) {
        f.deleteSync();
      }

      expect(
        await migrateDataDirectory(from: documents, to: app),
        DataMigration.copied,
      );
      expect(await inApp(databaseFileName).exists(), isTrue);
    });
  });

  group('resolveDataDirectory', () {
    Future<Directory> resolve({
      required bool perApp,
      Future<Directory> Function()? appFolder,
      void Function(Object)? onError,
    }) => resolveDataDirectory(
      documents: () async => documents,
      appFolder: appFolder ?? () async => app,
      usesAppFolder: perApp,
      onError: onError,
    );

    test('on mobile the private documents folder is used as it is', () async {
      await seedOldFiles();

      final folder = await resolve(perApp: false);

      expect(folder.path, documents.path);
      expect(await app.exists(), isFalse);
    });

    test('on desktop the app folder is used, with the data moved in', () async {
      await seedOldFiles();

      final folder = await resolve(perApp: true);

      expect(folder.path, app.path);
      expect(await inApp(databaseFileName).exists(), isTrue);
      expect(await inApp(settingsFileName).exists(), isTrue);
    });

    test('a first run on desktop just gets the app folder', () async {
      final folder = await resolve(perApp: true);

      expect(folder.path, app.path);
    });

    test('if the move fails the old folder keeps being used, then it is '
        'retried', () async {
      await seedOldFiles();
      // The new location can't be created: a file is where its parent should be.
      final blocker = File(p.join(root.path, 'blocked'));
      await blocker.writeAsString('in the way');
      final broken = Directory(p.join(blocker.path, 'Seseragi'));
      Object? reported;

      final folder = await resolve(
        perApp: true,
        appFolder: () async => broken,
        onError: (e) => reported = e,
      );

      expect(folder.path, documents.path);
      expect(reported, isNotNull);
      expect(await inDocuments(databaseFileName).exists(), isTrue);

      // Once the problem is gone, the next run does the move.
      final next = await resolve(perApp: true);
      expect(next.path, app.path);
      expect(await inApp(databaseFileName).exists(), isTrue);
    });
  });
}
