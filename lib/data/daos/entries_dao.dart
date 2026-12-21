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

  /// Marks as dropped every still-open task in [collectionId] with exactly
  /// [content] that was created before [before]. A task that has since been
  /// scheduled or planned for [before] or later is left alone.
  Future<int> dropOpenTasksCreatedBefore({
    required int collectionId,
    required String content,
    required DateTime before,
  }) =>
      (update(entries)
            ..where(
              (e) =>
                  e.collectionId.equals(collectionId) &
                  e.content.equals(content) &
                  e.type.equalsValue(EntryType.task) &
                  e.status.equalsValue(EntryStatus.open) &
                  e.createdAt.isSmallerThanValue(before) &
                  (e.plannedDate.isNull() |
                      e.plannedDate.isSmallerThanValue(before)) &
                  (e.timestamp.isNull() |
                      e.timestamp.isSmallerThanValue(before)),
            ))
          .write(const EntriesCompanion(status: Value(EntryStatus.dropped)));

  /// Renames the still-open tasks in [collectionId] called exactly [from]
  /// to [to]. Returns how many were renamed.
  Future<int> renameOpenTasks({
    required int collectionId,
    required String from,
    required String to,
  }) =>
      (update(entries)..where(
            (e) =>
                e.collectionId.equals(collectionId) &
                e.content.equals(from) &
                e.type.equalsValue(EntryType.task) &
                e.status.equalsValue(EntryStatus.open),
          ))
          .write(EntriesCompanion(content: Value(to)));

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
