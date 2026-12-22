import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seseragi/data/database.dart';
import 'package:seseragi/data/repositories/entry_repository.dart';

void main() {
  late AppDatabase db;
  var now = DateTime(2020, 3, 4, 9);

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    now = DateTime(2020, 3, 4, 9);
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  test('new entries are stamped with the injected clock, not the real one',
      () async {
    final repo = EntryRepository(db, clock: () => now);

    final id = await repo.createEntry(content: 'Gym', type: EntryType.task);

    expect((await repo.getById(id))!.createdAt, now);
  });

  test('a migrated copy is stamped with the injected clock', () async {
    final repo = EntryRepository(db, clock: () => now);
    final id = await repo.createEntry(content: 'Gym', type: EntryType.task);

    now = DateTime(2020, 3, 5, 9);
    final copy = await repo.migrateEntry(id);

    expect((await repo.getById(copy))!.createdAt, now);
  });
}
