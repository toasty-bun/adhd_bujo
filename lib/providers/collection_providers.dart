import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/repositories/collection_repository.dart';
import 'database_provider.dart';
import 'entry_providers.dart';
import 'notification_providers.dart';

final collectionRepositoryProvider = Provider<CollectionRepository>((ref) {
  return CollectionRepository(
    ref.watch(databaseProvider),
    ref.watch(entryRepositoryProvider),
    ref.watch(notificationServiceProvider),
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

/// Every collection, by id, for labelling entries with the collection they
/// belong to. Empty until the collections have loaded.
final collectionsByIdProvider = Provider.autoDispose<Map<int, Collection>>((
  ref,
) {
  final collections = ref.watch(allCollectionsProvider).value ?? const [];
  return {for (final c in collections) c.id: c};
});
