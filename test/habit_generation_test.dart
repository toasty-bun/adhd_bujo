import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  late AppDatabase db;
  late EntryRepository entries;
  late CollectionRepository collections;
  var now = DateTime.now();

  setUp(() {
    now = DateTime.now();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    entries = EntryRepository(db);
    collections = CollectionRepository(
      db,
      entries,
      FakeNotificationService(),
      clock: () => now,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('creating a habit collection immediately generates a task for today',
      () async {
    final collectionId = await collections.createCollection(
      name: 'Drink Water',
      color: 0xFF2196F3,
      templateType: CollectionTemplateType.habit,
    );

    final linked = await entries.watchByCollection(collectionId).first;
    expect(linked, hasLength(1));
    expect(linked.single.content, 'Drink Water');
    expect(linked.single.type, EntryType.task);
    expect(linked.single.status, EntryStatus.open);
  });

  test('creating a custom collection does not generate any entry', () async {
    final collectionId = await collections.createCollection(
      name: 'Reading List',
      color: 0xFF43A047,
      templateType: CollectionTemplateType.custom,
    );

    final linked = await entries.watchByCollection(collectionId).first;
    expect(linked, isEmpty);
  });

  test('generateDueHabitEntries does not duplicate within the same day',
      () async {
    final collectionId = await collections.createCollection(
      name: 'Drink Water',
      color: 0xFF2196F3,
      templateType: CollectionTemplateType.habit,
    );

    await collections.generateDueHabitEntries();
    await collections.generateDueHabitEntries();

    final linked = await entries.watchByCollection(collectionId).first;
    expect(linked, hasLength(1));
  });

  test(
      'generateDueHabitEntries generates a new entry once a day has passed',
      () async {
    final collectionId = await collections.createCollection(
      name: 'Drink Water',
      color: 0xFF2196F3,
      templateType: CollectionTemplateType.habit,
    );

    // Simulate this collection's last generation having happened yesterday.
    final collection = await collections.getById(collectionId);
    await collections.updateCollection(
      collection!.copyWith(
        lastGeneratedDate: Value(
          DateTime.now().subtract(const Duration(days: 1)),
        ),
      ),
    );

    await collections.generateDueHabitEntries();

    final linked = await entries.watchByCollection(collectionId).first;
    expect(linked, hasLength(2));
  });

  Future<int> habitWithOldOpenTask(int daysAgo) async {
    final id = await collections.createCollection(
      name: 'Drink Water',
      color: 0xFF2196F3,
      templateType: CollectionTemplateType.habit,
    );
    final past = DateTime.now().subtract(Duration(days: daysAgo));
    final entry = (await entries.watchByCollection(id).first).single;
    await entries.updateEntry(entry.copyWith(createdAt: past));
    final collection = await collections.getById(id);
    await collections.updateCollection(
      collection!.copyWith(lastGeneratedDate: Value(past)),
    );
    return id;
  }

  test('after several missed days, only one task is generated (no backfill)',
      () async {
    final id = await habitWithOldOpenTask(5);

    await collections.generateDueHabitEntries();

    final linked = await entries.watchByCollection(id).first;
    expect(linked, hasLength(2));
    expect(linked.where((e) => e.status == EntryStatus.open), hasLength(1));
    expect(linked.where((e) => e.status == EntryStatus.dropped), hasLength(1));
  });

  test('completed past tasks are left alone when a new day is generated',
      () async {
    final id = await habitWithOldOpenTask(2);
    final old = (await entries.watchByCollection(id).first).single;
    await entries.updateStatus(old.id, EntryStatus.done);

    await collections.generateDueHabitEntries();

    final linked = await entries.watchByCollection(id).first;
    expect(linked.where((e) => e.status == EntryStatus.done), hasLength(1));
    expect(linked.where((e) => e.status == EntryStatus.open), hasLength(1));
  });

  test('other open entries in the collection are not dropped', () async {
    final id = await habitWithOldOpenTask(2);
    final other = await entries.createEntry(
      content: 'Buy a bigger bottle',
      type: EntryType.task,
      collectionId: id,
    );
    final created = (await entries.getById(other))!;
    await entries.updateEntry(
      created.copyWith(
        createdAt: DateTime.now().subtract(const Duration(days: 2)),
      ),
    );

    await collections.generateDueHabitEntries();

    expect((await entries.getById(other))!.status, EntryStatus.open);
  });

  test('a day rollover while the app stays open generates the next task',
      () async {
    final id = await collections.createCollection(
      name: 'Drink Water',
      color: 0xFF2196F3,
      templateType: CollectionTemplateType.habit,
    );

    now = now.add(const Duration(days: 1));
    await collections.generateDueHabitEntries();

    final linked = await entries.watchByCollection(id).first;
    expect(linked, hasLength(2));
    expect(linked.where((e) => e.status == EntryStatus.open), hasLength(1));
  });
}
