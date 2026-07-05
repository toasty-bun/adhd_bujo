import 'package:drift/drift.dart';

import '../database.dart';

part 'entries_dao.g.dart';

@DriftAccessor(tables: [Entries])
class EntriesDao extends DatabaseAccessor<AppDatabase>
    with _$EntriesDaoMixin {
  EntriesDao(super.db);

  Future<int> insertEntry(EntriesCompanion entry) =>
      into(entries).insert(entry);

  Future<bool> updateEntry(Entry entry) => update(entries).replace(entry);

  Future<int> updateStatus(int id, EntryStatus status) =>
      (update(entries)..where((e) => e.id.equals(id)))
          .write(EntriesCompanion(status: Value(status)));

  Future<int> deleteEntry(int id) =>
      (delete(entries)..where((e) => e.id.equals(id))).go();

  Future<Entry?> getById(int id) =>
      (select(entries)..where((e) => e.id.equals(id))).getSingleOrNull();

  Stream<Entry?> watchById(int id) =>
      (select(entries)..where((e) => e.id.equals(id))).watchSingleOrNull();

  Stream<List<Entry>> watchAll() => select(entries).watch();

  Stream<List<Entry>> watchByStatus(EntryStatus status) =>
      (select(entries)..where((e) => e.status.equalsValue(status))).watch();

  Stream<List<Entry>> watchByCollection(int collectionId) =>
      (select(entries)..where((e) => e.collectionId.equals(collectionId)))
          .watch();
}
