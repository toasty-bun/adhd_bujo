import 'dart:convert';

import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/backup_repository.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_notification_service.dart';

class _Harness {
  _Harness() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    notifications = FakeNotificationService();
    entries = EntryRepository(db);
    collections = CollectionRepository(db, entries, notifications);
    backup = BackupRepository(db, notifications, collections);
  }

  late final AppDatabase db;
  late final FakeNotificationService notifications;
  late final EntryRepository entries;
  late final CollectionRepository collections;
  late final BackupRepository backup;

  Future<List<Entry>> allEntries() =>
      (db.select(db.entries)..orderBy([(e) => OrderingTerm.asc(e.id)])).get();

  Future<List<Collection>> allCollections() => (db.select(
    db.collections,
  )..orderBy([(c) => OrderingTerm.asc(c.id)])).get();

  /// A representative journal: every entry type and status, a scheduled and a
  /// planned entry, a habit with a reminder, and a plain collection.
  Future<void> seed() async {
    final habit = await collections.createCollection(
      name: 'Drink Water',
      color: 0xFF2196F3,
      templateType: CollectionTemplateType.habit,
    );
    await collections.setReminder(habit, hour: 8, minute: 30);
    final reading = await collections.createCollection(
      name: 'Reading list',
      color: 0xFF43A047,
      templateType: CollectionTemplateType.custom,
    );

    final done = await entries.createEntry(
      content: 'Ship it',
      type: EntryType.task,
      collectionId: reading,
    );
    await entries.updateStatus(done, EntryStatus.done);

    await entries.createEntry(
      content: 'Dentist — "quoted", with üñíçødé',
      type: EntryType.event,
      timestamp: DateTime(2026, 11, 20, 9, 15),
      duration: 45,
    );
    await entries.createEntry(
      content: 'Plan ahead',
      type: EntryType.task,
      plannedDate: DateTime(2026, 12, 1),
    );
    final migrated = await entries.createEntry(
      content: 'Old note',
      type: EntryType.note,
    );
    await entries.updateStatus(migrated, EntryStatus.migrated);
    final dropped = await entries.createEntry(
      content: 'Never mind',
      type: EntryType.task,
    );
    await entries.updateStatus(dropped, EntryStatus.dropped);

    // Give one entry an old creation date, as a real journal would have.
    final old = (await entries.getById(done))!;
    await entries.updateEntry(
      old.copyWith(createdAt: DateTime(2026, 3, 4, 17, 5, 6)),
    );
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late _Harness source;
  late _Harness target;

  setUp(() {
    source = _Harness();
    target = _Harness();
  });

  tearDown(() async {
    await source.db.close();
    await target.db.close();
  });

  group('round trip', () {
    test('restoring an export reproduces every row exactly', () async {
      await source.seed();
      final json = await source.backup.exportJson();

      await target.backup.restoreFromJson(json);

      expect(await target.allCollections(), await source.allCollections());
      expect(await target.allEntries(), await source.allEntries());
    });

    test('the summary counts match', () async {
      await source.seed();
      final json = await source.backup.exportJson();

      final summary = target.backup.inspect(json);

      expect(summary.collections, 2);
      // Five seeded entries plus the habit's auto-generated task for today.
      expect(summary.entries, 6);
    });

    test('an empty journal round-trips', () async {
      final json = await source.backup.exportJson();

      await target.backup.restoreFromJson(json);

      expect(await target.allEntries(), isEmpty);
      expect(await target.allCollections(), isEmpty);
    });

    test('the file is readable JSON that names enums, not indexes', () async {
      await source.seed();
      final json =
          jsonDecode(await source.backup.exportJson()) as Map<String, Object?>;

      expect(json['format'], 'adhd_bujo_backup');
      expect(json['version'], backupFormatVersion);
      final entries = json['entries'] as List<Object?>;
      final types = {
        for (final e in entries) (e as Map<String, Object?>)['type'],
      };
      expect(types, {'task', 'event', 'note'});
      final statuses = {
        for (final e in entries) (e as Map<String, Object?>)['status'],
      };
      expect(statuses, {'open', 'done', 'migrated', 'dropped'});
    });

    test('restoring replaces what was there rather than merging', () async {
      await source.seed();
      await target.entries.createEntry(
        content: 'Left over',
        type: EntryType.task,
      );
      await target.collections.createCollection(
        name: 'Left-over collection',
        color: 1,
        templateType: CollectionTemplateType.custom,
      );

      await target.backup.restoreFromJson(await source.backup.exportJson());

      final contents = (await target.allEntries()).map((e) => e.content);
      expect(contents, isNot(contains('Left over')));
      expect((await target.allCollections()).map((c) => c.name), [
        'Drink Water',
        'Reading list',
      ]);
    });

    test('new entries after a restore get fresh ids', () async {
      await source.seed();
      await target.backup.restoreFromJson(await source.backup.exportJson());
      final maxId = (await target.allEntries())
          .map((e) => e.id)
          .reduce((a, b) => a > b ? a : b);

      final id = await target.entries.createEntry(
        content: 'After restore',
        type: EntryType.task,
      );

      expect(id, greaterThan(maxId));
    });

    test('links between entries and collections survive', () async {
      await source.seed();
      await target.backup.restoreFromJson(await source.backup.exportJson());

      final reading = (await target.allCollections()).firstWhere(
        (c) => c.name == 'Reading list',
      );
      final linked = (await target.allEntries()).where(
        (e) => e.collectionId == reading.id,
      );

      expect(linked.map((e) => e.content), ['Ship it']);
    });
  });

  group('reminders', () {
    test('restoring rebuilds the reminders of restored habits', () async {
      await source.seed();
      final habit = (await source.allCollections()).first;

      await target.backup.restoreFromJson(await source.backup.exportJson());

      final scheduled = target.notifications.scheduled[habit.id];
      expect(scheduled, isNotNull);
      expect(scheduled!.hour, 8);
      expect(scheduled.minute, 30);
    });

    test('reminders of the replaced collections are cancelled', () async {
      final oldId = await target.collections.createCollection(
        name: 'Old habit',
        color: 1,
        templateType: CollectionTemplateType.habit,
      );
      await target.collections.setReminder(oldId, hour: 7, minute: 0);
      await source.seed();

      await target.backup.restoreFromJson(await source.backup.exportJson());

      expect(target.notifications.cancelled, contains(oldId));
    });
  });

  group('bad files change nothing', () {
    Future<Map<String, Object?>> validDocument() async {
      await source.seed();
      return jsonDecode(await source.backup.exportJson())
          as Map<String, Object?>;
    }

    Future<void> expectRejected(String json, {String? message}) async {
      await target.entries.createEntry(
        content: 'Keep me',
        type: EntryType.task,
      );
      final before = await target.allEntries();

      expect(
        () => target.backup.inspect(json),
        throwsA(isA<BackupFormatException>()),
      );
      await expectLater(
        target.backup.restoreFromJson(json),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            message == null ? anything : contains(message),
          ),
        ),
      );

      expect(await target.allEntries(), before);
    }

    test('not JSON', () => expectRejected('hello', message: 'not valid JSON'));

    test('JSON that is not a backup', () => expectRejected('{"a": 1}'));

    test('a JSON list', () => expectRejected('[1, 2]'));

    test('a newer file format version', () async {
      final doc = await validDocument();
      doc['version'] = backupFormatVersion + 1;

      await expectRejected(jsonEncode(doc), message: 'newer version');
    });

    test('an unknown entry type', () async {
      final doc = await validDocument();
      ((doc['entries'] as List<Object?>).first
              as Map<String, Object?>)['type'] =
          'banana';

      await expectRejected(jsonEncode(doc), message: 'Unknown type');
    });

    test('an entry pointing at a missing collection', () async {
      final doc = await validDocument();
      ((doc['entries'] as List<Object?>).first
              as Map<String, Object?>)['collectionId'] =
          999;

      await expectRejected(jsonEncode(doc), message: 'collection 999');
    });

    test('duplicate entry ids', () async {
      final doc = await validDocument();
      final entries = doc['entries'] as List<Object?>;
      (entries[1] as Map<String, Object?>)['id'] =
          (entries[0] as Map<String, Object?>)['id'];

      await expectRejected(jsonEncode(doc), message: 'appears twice');
    });

    test('a field of the wrong type', () async {
      final doc = await validDocument();
      ((doc['entries'] as List<Object?>).first
              as Map<String, Object?>)['content'] =
          42;

      await expectRejected(jsonEncode(doc), message: '"content"');
    });

    test('an unparseable date', () async {
      final doc = await validDocument();
      ((doc['entries'] as List<Object?>).first
              as Map<String, Object?>)['createdAt'] =
          'yesterday-ish';

      await expectRejected(jsonEncode(doc), message: 'valid date');
    });

    test('a missing entries list', () async {
      final doc = await validDocument();
      doc.remove('entries');

      await expectRejected(jsonEncode(doc), message: '"entries"');
    });
  });
}
