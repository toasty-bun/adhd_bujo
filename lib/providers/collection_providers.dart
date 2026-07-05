import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/repositories/collection_repository.dart';
import 'database_provider.dart';
import 'entry_providers.dart';

final collectionRepositoryProvider = Provider<CollectionRepository>((ref) {
  return CollectionRepository(
    ref.watch(databaseProvider),
    ref.watch(entryRepositoryProvider),
  );
});

final allCollectionsProvider =
    StreamProvider.autoDispose<List<Collection>>((ref) {
  return ref.watch(collectionRepositoryProvider).watchAll();
});

final collectionByIdProvider =
    StreamProvider.autoDispose.family<Collection?, int>((ref, id) {
  return ref.watch(collectionRepositoryProvider).watchById(id);
});
