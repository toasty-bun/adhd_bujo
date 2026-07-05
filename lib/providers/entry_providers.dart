import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/repositories/entry_repository.dart';
import '../util/date_format.dart';
import 'database_provider.dart';

final entryRepositoryProvider = Provider<EntryRepository>((ref) {
  return EntryRepository(ref.watch(databaseProvider));
});

final allEntriesProvider = StreamProvider.autoDispose<List<Entry>>((ref) {
  return ref.watch(entryRepositoryProvider).watchAll();
});

final entriesByStatusProvider = StreamProvider.autoDispose
    .family<List<Entry>, EntryStatus>((ref, status) {
  return ref.watch(entryRepositoryProvider).watchByStatus(status);
});

final entriesByCollectionProvider =
    StreamProvider.autoDispose.family<List<Entry>, int>((ref, collectionId) {
  return ref.watch(entryRepositoryProvider).watchByCollection(collectionId);
});

final entryByIdProvider =
    StreamProvider.autoDispose.family<Entry?, int>((ref, id) {
  return ref.watch(entryRepositoryProvider).watchById(id);
});

/// Entries scheduled at a specific time on [day] (the family key must be
/// date-only, see [dateOnly]). Dropped entries are excluded; open, done and
/// migrated entries still show at the time they were originally scheduled.
final entriesForDayProvider =
    StreamProvider.autoDispose.family<List<Entry>, DateTime>((ref, day) {
  return ref.watch(entryRepositoryProvider).watchAll().map((entries) {
    return entries.where((e) {
      final timestamp = e.timestamp;
      return timestamp != null &&
          isSameDay(timestamp, day) &&
          e.status != EntryStatus.dropped;
    }).toList();
  });
});
