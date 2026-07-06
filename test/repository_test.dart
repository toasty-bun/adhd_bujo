import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  late AppDatabase db;
  late EntryRepository entries;
  late CollectionRepository collections;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    entries = EntryRepository(db);
    collections = CollectionRepository(db, entries, FakeNotificationService());
  });

  tearDown(() async {
    await db.close();
  });

  test('createEntry defaults to open status', () async {
    final id = await entries.createEntry(
      content: 'Buy milk',
      type: EntryType.task,
    );

    final entry = await entries.getById(id);
    expect(entry!.content, 'Buy milk');
    expect(entry.status, EntryStatus.open);
    expect(entry.collectionId, isNull);
  });

  test('updateStatus changes an entry status', () async {
    final id = await entries.createEntry(
      content: 'Finish report',
      type: EntryType.task,
    );

    await entries.updateStatus(id, EntryStatus.done);

    final entry = await entries.getById(id);
    expect(entry!.status, EntryStatus.done);
  });

  test('migrateEntry marks the original migrated and creates an open copy',
      () async {
    final originalId = await entries.createEntry(
      content: 'Write report',
      type: EntryType.task,
    );

    final newId = await entries.migrateEntry(originalId);

    final original = await entries.getById(originalId);
    final migrated = await entries.getById(newId);

    expect(original!.status, EntryStatus.migrated);
    expect(migrated!.status, EntryStatus.open);
    expect(migrated.content, 'Write report');
    expect(migrated.type, EntryType.task);
  });

  test('deleting a collection unlinks its entries instead of deleting them',
      () async {
    final collectionId = await collections.createCollection(
      name: 'Drink Water',
      color: 0xFF2196F3,
      templateType: CollectionTemplateType.custom,
    );

    final entryId = await entries.createEntry(
      content: 'Glass #1',
      type: EntryType.task,
      collectionId: collectionId,
    );

    await collections.deleteCollection(collectionId);

    expect(await collections.getById(collectionId), isNull);

    final entry = await entries.getById(entryId);
    expect(entry, isNotNull);
    expect(entry!.collectionId, isNull);
  });

  test('watchByCollection emits entries linked to a collection', () async {
    final collectionId = await collections.createCollection(
      name: 'Drink Water',
      color: 0xFF2196F3,
      templateType: CollectionTemplateType.custom,
    );

    await entries.createEntry(
      content: 'Glass #1',
      type: EntryType.task,
      collectionId: collectionId,
    );

    final linked = await entries.watchByCollection(collectionId).first;
    expect(linked, hasLength(1));
    expect(linked.single.content, 'Glass #1');
  });
}
