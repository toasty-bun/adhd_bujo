import 'package:drift/drift.dart';

import '../database.dart';

part 'collections_dao.g.dart';

@DriftAccessor(tables: [Collections])
class CollectionsDao extends DatabaseAccessor<AppDatabase>
    with _$CollectionsDaoMixin {
  CollectionsDao(super.db);

  Future<int> insertCollection(CollectionsCompanion collection) =>
      into(collections).insert(collection);

  Future<bool> updateCollection(Collection collection) =>
      update(collections).replace(collection);

  Future<int> deleteCollection(int id) =>
      (delete(collections)..where((c) => c.id.equals(id))).go();

  Future<Collection?> getById(int id) =>
      (select(collections)..where((c) => c.id.equals(id))).getSingleOrNull();

  Stream<Collection?> watchById(int id) =>
      (select(collections)..where((c) => c.id.equals(id)))
          .watchSingleOrNull();

  Stream<List<Collection>> watchAll() => select(collections).watch();

  Future<List<Collection>> getAll() => select(collections).get();
}
