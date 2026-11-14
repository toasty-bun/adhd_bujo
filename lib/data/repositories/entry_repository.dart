import 'package:drift/drift.dart';

import '../../util/date_format.dart';
import '../daos/entries_dao.dart';
import '../database.dart';

/// App-facing operations on [Entries], on top of the generated [EntriesDao].
class EntryRepository {
  EntryRepository(this._db) : _dao = _db.entriesDao;

  final AppDatabase _db;
  final EntriesDao _dao;

  Future<int> createEntry({
    required String content,
    required EntryType type,
    DateTime? timestamp,
    DateTime? plannedDate,
    int? duration,
    int? collectionId,
  }) {
    return _dao.insertEntry(
      EntriesCompanion.insert(
        content: content,
        type: type,
        status: EntryStatus.open,
        timestamp: Value(timestamp),
        plannedDate: Value(plannedDate == null ? null : dateOnly(plannedDate)),
        duration: Value(duration),
        collectionId: Value(collectionId),
      ),
    );
  }

  Future<int> updateStatus(int id, EntryStatus status) =>
      _dao.updateStatus(id, status);

  Future<bool> updateEntry(Entry entry) => _dao.updateEntry(entry);

  /// Moves an entry to [day], keeping it the same entry (unlike migrating,
  /// which leaves a migrated original behind).
  ///
  /// An entry with a scheduled time keeps its time of day on the new date;
  /// one without is planned for [day].
  Future<void> moveToDay(int id, DateTime day) async {
    final entry = await _dao.getById(id);
    if (entry == null) throw StateError('Entry $id does not exist');

    final target = dateOnly(day);
    final timestamp = entry.timestamp;
    await _dao.updateEntry(
      timestamp == null
          ? entry.copyWith(plannedDate: Value(target))
          : entry.copyWith(
              timestamp: Value(
                DateTime(
                  target.year,
                  target.month,
                  target.day,
                  timestamp.hour,
                  timestamp.minute,
                ),
              ),
              plannedDate: const Value(null),
            ),
    );
  }

  /// Gives an entry a time on the timeline. Its day becomes [time]'s day, so
  /// any separately planned day is cleared. The entry keeps its duration, or
  /// gets [defaultDuration] minutes if it had none.
  Future<void> scheduleAt(
    int id,
    DateTime time, {
    int defaultDuration = 30,
  }) async {
    final entry = await _dao.getById(id);
    if (entry == null) throw StateError('Entry $id does not exist');

    await _dao.updateEntry(
      entry.copyWith(
        timestamp: Value(time),
        plannedDate: const Value(null),
        duration: Value(entry.duration ?? defaultDuration),
      ),
    );
  }

  Future<int> deleteEntry(int id) => _dao.deleteEntry(id);

  /// Drops the still-open task entries named [content] in [collectionId] that
  /// were created before [before]. Returns how many were dropped.
  Future<int> dropStaleOpenTasks({
    required int collectionId,
    required String content,
    required DateTime before,
  }) =>
      _dao.dropOpenTasksCreatedBefore(
        collectionId: collectionId,
        content: content,
        before: before,
      );

  /// Marks [id] as migrated and creates a new open entry carrying over its
  /// content, type and collection, per the bullet journal migration ritual.
  Future<int> migrateEntry(int id, {DateTime? newTimestamp}) {
    return _db.transaction(() async {
      final original = await _dao.getById(id);
      if (original == null) {
        throw StateError('Entry $id does not exist');
      }

      await _dao.updateStatus(id, EntryStatus.migrated);

      return _dao.insertEntry(
        EntriesCompanion.insert(
          content: original.content,
          type: original.type,
          status: EntryStatus.open,
          timestamp: Value(newTimestamp),
          duration: Value(original.duration),
          collectionId: Value(original.collectionId),
        ),
      );
    });
  }

  Future<Entry?> getById(int id) => _dao.getById(id);
  Stream<Entry?> watchById(int id) => _dao.watchById(id);
  Stream<List<Entry>> watchAll() => _dao.watchAll();
  Stream<List<Entry>> watchByStatus(EntryStatus status) =>
      _dao.watchByStatus(status);
  Stream<List<Entry>> watchByCollection(int collectionId) =>
      _dao.watchByCollection(collectionId);
}
