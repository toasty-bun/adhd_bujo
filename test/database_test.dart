import 'package:adhd_bujo/data/database.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('create an entry and read it back', () async {
    final id = await db.into(db.entries).insert(
          EntriesCompanion.insert(
            content: 'Buy milk',
            type: EntryType.task,
            status: EntryStatus.open,
          ),
        );

    final entry = await (db.select(db.entries)
          ..where((e) => e.id.equals(id)))
        .getSingle();

    expect(entry.content, 'Buy milk');
    expect(entry.type, EntryType.task);
    expect(entry.status, EntryStatus.open);
    expect(entry.timestamp, isNull);
    expect(entry.duration, isNull);
    expect(entry.collectionId, isNull);
  });

  test('update an entry status', () async {
    final id = await db.into(db.entries).insert(
          EntriesCompanion.insert(
            content: 'Finish report',
            type: EntryType.task,
            status: EntryStatus.open,
          ),
        );

    await (db.update(db.entries)..where((e) => e.id.equals(id))).write(
      const EntriesCompanion(status: Value(EntryStatus.done)),
    );

    final entry = await (db.select(db.entries)
          ..where((e) => e.id.equals(id)))
        .getSingle();

    expect(entry.status, EntryStatus.done);
  });

  test('create a collection with entries linked to it', () async {
    final collectionId = await db.into(db.collections).insert(
          CollectionsCompanion.insert(
            name: 'Drink Water',
            color: 0xFF2196F3,
            templateType: CollectionTemplateType.habit,
          ),
        );

    await db.into(db.entries).insert(
          EntriesCompanion.insert(
            content: 'Glass #1',
            type: EntryType.task,
            status: EntryStatus.open,
            collectionId: Value(collectionId),
          ),
        );
    await db.into(db.entries).insert(
          EntriesCompanion.insert(
            content: 'Glass #2',
            type: EntryType.task,
            status: EntryStatus.open,
            collectionId: Value(collectionId),
          ),
        );

    final linkedEntries = await (db.select(db.entries)
          ..where((e) => e.collectionId.equals(collectionId)))
        .get();

    expect(linkedEntries, hasLength(2));
    expect(linkedEntries.map((e) => e.content), containsAll(['Glass #1', 'Glass #2']));

    final collection = await (db.select(db.collections)
          ..where((c) => c.id.equals(collectionId)))
        .getSingle();
    expect(collection.name, 'Drink Water');
    expect(collection.templateType, CollectionTemplateType.habit);
  });
}
