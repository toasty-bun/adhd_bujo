import 'package:drift/drift.dart';

import '../../util/date_format.dart';
import '../daos/collections_dao.dart';
import '../database.dart';
import 'entry_repository.dart';

/// App-facing operations on [Collections], on top of [CollectionsDao].
///
/// Deleting a collection unlinks (rather than deletes) its entries, enforced
/// by the `ON DELETE SET NULL` foreign key on [Entries.collectionId].
class CollectionRepository {
  CollectionRepository(AppDatabase db, this._entryRepository)
      : _dao = db.collectionsDao;

  final CollectionsDao _dao;
  final EntryRepository _entryRepository;

  Future<int> createCollection({
    required String name,
    required int color,
    required CollectionTemplateType templateType,
  }) async {
    final id = await _dao.insertCollection(
      CollectionsCompanion.insert(
        name: name,
        color: color,
        templateType: templateType,
      ),
    );

    if (templateType == CollectionTemplateType.habit) {
      final collection = await _dao.getById(id);
      if (collection != null) await _generateEntryIfDue(collection);
    }

    return id;
  }

  Future<bool> updateCollection(Collection collection) =>
      _dao.updateCollection(collection);

  Future<int> deleteCollection(int id) => _dao.deleteCollection(id);

  Future<Collection?> getById(int id) => _dao.getById(id);
  Stream<Collection?> watchById(int id) => _dao.watchById(id);
  Stream<List<Collection>> watchAll() => _dao.watchAll();

  /// Generates today's task for every habit collection that hasn't already
  /// had one generated today. Safe to call repeatedly (e.g. on every app
  /// launch) — collections that are already up to date are skipped.
  Future<void> generateDueHabitEntries() async {
    final collections = await _dao.getAll();
    for (final collection in collections) {
      if (collection.templateType == CollectionTemplateType.habit) {
        await _generateEntryIfDue(collection);
      }
    }
  }

  Future<void> _generateEntryIfDue(Collection collection) async {
    final today = dateOnly(DateTime.now());
    final last = collection.lastGeneratedDate;
    if (last != null && isSameDay(last, today)) return;

    await _entryRepository.createEntry(
      content: collection.name,
      type: EntryType.task,
      collectionId: collection.id,
    );

    await _dao.updateCollection(
      collection.copyWith(lastGeneratedDate: Value(today)),
    );
  }
}
