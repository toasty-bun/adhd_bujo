import 'package:adhd_bujo/data/database.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

// Hand-written DDL for each schema version that has existed, copied from what
// drift generated for it. If the current schema changes, add a new version
// here and a case below: these tests are what stand between an app update and
// users' existing data.
const _entriesV1Ddl = '''
CREATE TABLE entries (
  id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
  content TEXT NOT NULL,
  type INTEGER NOT NULL,
  timestamp INTEGER NULL,
  duration INTEGER NULL,
  collection_id INTEGER NULL REFERENCES collections (id) ON DELETE SET NULL,
  status INTEGER NOT NULL,
  created_at INTEGER NOT NULL
    DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER))
)''';

const _collectionsV1Ddl = '''
CREATE TABLE collections (
  id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
  name TEXT NOT NULL,
  color INTEGER NOT NULL,
  template_type INTEGER NOT NULL,
  created_at INTEGER NOT NULL
    DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER))
)''';

const _collectionsV2Ddl = '''
CREATE TABLE collections (
  id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
  name TEXT NOT NULL,
  color INTEGER NOT NULL,
  template_type INTEGER NOT NULL,
  created_at INTEGER NOT NULL
    DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)),
  last_generated_date INTEGER NULL
)''';

const _collectionsV3Ddl = '''
CREATE TABLE collections (
  id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
  name TEXT NOT NULL,
  color INTEGER NOT NULL,
  template_type INTEGER NOT NULL,
  created_at INTEGER NOT NULL
    DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)),
  last_generated_date INTEGER NULL,
  reminder_minutes_since_midnight INTEGER NULL
)''';

// v5 added collections.habit_weekdays.
const _collectionsV5Ddl = '''
CREATE TABLE collections (
  id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
  name TEXT NOT NULL,
  color INTEGER NOT NULL,
  template_type INTEGER NOT NULL,
  created_at INTEGER NOT NULL
    DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)),
  last_generated_date INTEGER NULL,
  reminder_minutes_since_midnight INTEGER NULL,
  habit_weekdays INTEGER NULL
)''';

// v4 added entries.planned_date.
const _entriesV4Ddl = '''
CREATE TABLE entries (
  id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
  content TEXT NOT NULL,
  type INTEGER NOT NULL,
  timestamp INTEGER NULL,
  duration INTEGER NULL,
  collection_id INTEGER NULL REFERENCES collections (id) ON DELETE SET NULL,
  status INTEGER NOT NULL,
  created_at INTEGER NOT NULL
    DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)),
  planned_date INTEGER NULL
)''';

const _created = 1700000000; // 2023-11-14T22:13:20Z, as unix seconds
const _generated = 1700006400;

/// A database file as an older app version would have left it, with a habit
/// collection and two entries (one linked to it) already stored.
NativeDatabase _oldDatabase(int version) {
  return NativeDatabase.memory(
    setup: (raw) {
      raw.execute(switch (version) {
        1 => _collectionsV1Ddl,
        2 => _collectionsV2Ddl,
        _ => _collectionsV3Ddl,
      });
      raw.execute(version >= 4 ? _entriesV4Ddl : _entriesV1Ddl);
      switch (version) {
        case 1:
          raw.execute('''
            INSERT INTO collections (id, name, color, template_type, created_at)
            VALUES (1, 'Drink Water', 4280391411, 0, $_created)''');
        case 2:
          raw.execute(
            '''
            INSERT INTO collections
              (id, name, color, template_type, created_at, last_generated_date)
            VALUES (1, 'Drink Water', 4280391411, 0, $_created, $_generated)''',
          );
        default:
          raw.execute('''
            INSERT INTO collections
              (id, name, color, template_type, created_at,
               last_generated_date, reminder_minutes_since_midnight)
            VALUES (1, 'Drink Water', 4280391411, 0, $_created, $_generated,
                    480)''');
      }
      raw.execute('''
        INSERT INTO entries
          (id, content, type, timestamp, duration, collection_id, status,
           created_at)
        VALUES
          (1, 'Drink Water', 0, NULL, NULL, 1, 1, $_created),
          (2, 'Dentist', 1, $_generated, 45, NULL, 0, $_created)''');
      raw.execute('PRAGMA user_version = $version');
    },
  );
}

Future<List<Map<String, Object?>>> _tableShape(
  AppDatabase db,
  String table,
) async {
  final columns = await db.customSelect('PRAGMA table_info($table)').get();
  final foreignKeys = await db
      .customSelect('PRAGMA foreign_key_list($table)')
      .get();
  return [
    for (final c in columns)
      {
        'column': c.data['name'],
        'type': c.data['type'],
        'notnull': c.data['notnull'],
        'default': c.data['dflt_value'],
        'pk': c.data['pk'],
      },
    for (final f in foreignKeys)
      {
        'fk': f.data['from'],
        'table': f.data['table'],
        'to': f.data['to'],
        'on_delete': f.data['on_delete'],
      },
  ]..sort((a, b) => a.toString().compareTo(b.toString()));
}

Future<int> _userVersion(AppDatabase db) async {
  final row = await db.customSelect('PRAGMA user_version').getSingle();
  return row.data['user_version'] as int;
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  for (final from in [1, 2, 3, 4]) {
    group('upgrading from schema v$from', () {
      late AppDatabase db;

      setUp(() => db = AppDatabase.forTesting(_oldDatabase(from)));
      tearDown(() => db.close());

      test('moves user_version to the current schema version', () async {
        expect(await _userVersion(db), db.schemaVersion);
      });

      test('keeps existing collections and entries intact', () async {
        final collection = await db.collectionsDao.getById(1);
        expect(collection, isNotNull);
        expect(collection!.name, 'Drink Water');
        expect(collection.color, 4280391411);
        expect(collection.templateType, CollectionTemplateType.habit);
        expect(
          collection.createdAt,
          DateTime.fromMillisecondsSinceEpoch(_created * 1000),
        );

        final entries = await db.select(db.entries).get();
        expect(entries, hasLength(2));

        final linked = entries.firstWhere((e) => e.id == 1);
        expect(linked.content, 'Drink Water');
        expect(linked.type, EntryType.task);
        expect(linked.status, EntryStatus.done);
        expect(linked.collectionId, 1);

        final event = entries.firstWhere((e) => e.id == 2);
        expect(event.type, EntryType.event);
        expect(event.status, EntryStatus.open);
        expect(event.duration, 45);
        expect(
          event.timestamp,
          DateTime.fromMillisecondsSinceEpoch(_generated * 1000),
        );
        expect(event.collectionId, isNull);
      });

      test('adds the new columns as null, preserving earlier ones', () async {
        final collection = (await db.collectionsDao.getById(1))!;

        expect(
          collection.reminderMinutesSinceMidnight,
          from >= 3 ? 480 : isNull,
        );
        expect(
          collection.lastGeneratedDate,
          from == 1
              ? isNull
              : DateTime.fromMillisecondsSinceEpoch(_generated * 1000),
        );
      });

      test('existing collections run every day', () async {
        final collections = await db.select(db.collections).get();

        expect(collections.map((c) => c.habitWeekdays), everyElement(isNull));
      });

      test('existing entries have no planned date', () async {
        final entries = await db.select(db.entries).get();

        expect(entries.map((e) => e.plannedDate), everyElement(isNull));
      });

      test('the new columns are writable afterwards', () async {
        final collection = (await db.collectionsDao.getById(1))!;
        await db.collectionsDao.updateCollection(
          collection.copyWith(
            reminderMinutesSinceMidnight: const Value(8 * 60 + 30),
          ),
        );

        expect(
          (await db.collectionsDao.getById(1))!.reminderMinutesSinceMidnight,
          510,
        );

        final entry = await (db.select(
          db.entries,
        )..where((e) => e.id.equals(2))).getSingle();
        final planned = DateTime(2030, 1, 15);
        await db.entriesDao.updateEntry(
          entry.copyWith(plannedDate: Value(planned)),
        );
        final reread = await (db.select(
          db.entries,
        )..where((e) => e.id.equals(2))).getSingle();
        expect(reread.plannedDate, planned);
      });

      test('foreign keys are enforced after the upgrade', () async {
        await db.collectionsDao.deleteCollection(1);

        final entry = await (db.select(
          db.entries,
        )..where((e) => e.id.equals(1))).getSingle();
        expect(entry.collectionId, isNull);
      });

      test('ends up with exactly the schema a fresh install gets', () async {
        final fresh = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(fresh.close);

        for (final table in ['entries', 'collections']) {
          expect(
            await _tableShape(db, table),
            await _tableShape(fresh, table),
            reason: 'upgraded "$table" table differs from a fresh install',
          );
        }
      });
    });
  }

  test('a fresh install is stamped with the current schema version', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    expect(await _userVersion(db), db.schemaVersion);
  });

  test(
    'opening a database already at the current version changes nothing',
    () async {
      final db = AppDatabase.forTesting(
        NativeDatabase.memory(
          setup: (raw) {
            raw.execute(_collectionsV5Ddl);
            raw.execute(_entriesV4Ddl);
            raw.execute('''
            INSERT INTO collections
              (id, name, color, template_type, created_at,
               last_generated_date, reminder_minutes_since_midnight,
               habit_weekdays)
            VALUES (1, 'Gym', 4280391411, 0, $_created, $_generated,
                    480, 21)''');
            raw.execute('''
            INSERT INTO entries
              (id, content, type, status, created_at, planned_date)
            VALUES (1, 'Plan ahead', 0, 0, $_created, $_generated)''');
            raw.execute('PRAGMA user_version = 5');
          },
        ),
      );
      addTearDown(db.close);

      final collection = (await db.collectionsDao.getById(1))!;
      expect(collection.name, 'Gym');
      expect(collection.reminderMinutesSinceMidnight, 480);
      expect(collection.habitWeekdays, 21); // Monday, Wednesday, Friday
      final entry = await db.select(db.entries).getSingle();
      expect(
        entry.plannedDate,
        DateTime.fromMillisecondsSinceEpoch(_generated * 1000),
      );
      expect(await _userVersion(db), 5);
    },
  );
}
