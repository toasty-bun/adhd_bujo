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

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    entries = EntryRepository(db);
    collections = CollectionRepository(db, entries, FakeNotificationService());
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
}
