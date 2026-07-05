import '../../data/database.dart';

/// Entries that still belong on an active list: everything except what's
/// been migrated away or dropped, with done items sorted after open ones.
List<Entry> visibleEntries(List<Entry> entries) {
  final visible = entries
      .where((e) =>
          e.status != EntryStatus.migrated && e.status != EntryStatus.dropped)
      .toList()
    ..sort((a, b) {
      final doneCompare = (a.status == EntryStatus.done ? 1 : 0)
          .compareTo(b.status == EntryStatus.done ? 1 : 0);
      if (doneCompare != 0) return doneCompare;
      return a.createdAt.compareTo(b.createdAt);
    });
  return visible;
}
