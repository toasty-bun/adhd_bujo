import '../../data/database.dart';

/// Whether [entry]'s content matches [query] as a case-insensitive
/// substring. A blank (or whitespace-only) [query] matches everything.
bool matchesSearchQuery(Entry entry, String query) {
  final trimmed = query.trim().toLowerCase();
  if (trimmed.isEmpty) return true;
  return entry.content.toLowerCase().contains(trimmed);
}

/// Narrows [entries] to those matching [query] and, if [types] is
/// non-empty, whose type is in [types]. Results are sorted most-recent
/// first by [Entry.timestamp] (falling back to [Entry.createdAt]).
List<Entry> filterEntries(
  List<Entry> entries, {
  required String query,
  required Set<EntryType> types,
}) {
  final filtered = entries.where((e) {
    if (types.isNotEmpty && !types.contains(e.type)) return false;
    return matchesSearchQuery(e, query);
  }).toList()
    ..sort((a, b) =>
        (b.timestamp ?? b.createdAt).compareTo(a.timestamp ?? a.createdAt));
  return filtered;
}
