import '../../data/database.dart';

/// Where one scheduled entry sits on the day grid.
class PlacedEntry {
  const PlacedEntry({
    required this.entry,
    required this.column,
    required this.columns,
    required this.startMinutes,
    required this.endMinutes,
  });

  final Entry entry;

  /// Which side-by-side column the entry is in, from 0.
  final int column;

  /// How many columns its group of overlapping entries needs.
  final int columns;

  /// Minutes after midnight the block starts and visibly ends. The end
  /// includes the minimum height every block gets, so what looks overlapped
  /// on screen is treated as overlapped here.
  final int startMinutes;
  final int endMinutes;
}

/// The length an entry is shown as when it has no duration of its own.
const defaultEntryMinutes = 30;

/// Lays out [entries] (all on one day) so overlapping ones sit side by side
/// instead of on top of each other. Entries without a scheduled time are
/// ignored.
///
/// [minVisibleMinutes] is the shortest a block is drawn, in minutes.
List<PlacedEntry> layoutDayEntries(
  List<Entry> entries, {
  int minVisibleMinutes = 26,
}) {
  final items = [
    for (final e in entries)
      if (e.timestamp != null)
        (
          entry: e,
          start: e.timestamp!.hour * 60 + e.timestamp!.minute,
          length: _max(e.duration ?? defaultEntryMinutes, minVisibleMinutes),
        ),
  ]..sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      // Longer first, so a long entry claims the first column.
      return byStart != 0 ? byStart : b.length.compareTo(a.length);
    });

  final placed = <PlacedEntry>[];

  // A group is a run of entries where each overlaps something before it.
  var group = <({Entry entry, int start, int end, int column})>[];
  var columnEnds = <int>[];
  var groupEnd = 0;

  void closeGroup() {
    for (final g in group) {
      placed.add(
        PlacedEntry(
          entry: g.entry,
          column: g.column,
          columns: columnEnds.length,
          startMinutes: g.start,
          endMinutes: g.end,
        ),
      );
    }
    group = [];
    columnEnds = [];
  }

  for (final item in items) {
    final end = item.start + item.length;
    if (group.isNotEmpty && item.start >= groupEnd) closeGroup();

    var column = columnEnds.indexWhere((columnEnd) => columnEnd <= item.start);
    if (column == -1) {
      column = columnEnds.length;
      columnEnds.add(end);
    } else {
      columnEnds[column] = end;
    }

    group.add((entry: item.entry, start: item.start, end: end, column: column));
    groupEnd = group.length == 1 ? end : _max(groupEnd, end);
  }
  closeGroup();

  return placed;
}

int _max(int a, int b) => a > b ? a : b;

/// The time a tap at [localY] pixels down the grid means: snapped to 15
/// minutes, and never later than 23:45, so tapping the very bottom can't
/// schedule something for the next day.
DateTime timeForTap(DateTime day, double localY, {required double hourHeight}) {
  final minutes = (localY / hourHeight * 60 / 15).round() * 15;
  final clamped = minutes < 0 ? 0 : (minutes > 23 * 60 + 45 ? 23 * 60 + 45 : minutes);
  return DateTime(day.year, day.month, day.day, clamped ~/ 60, clamped % 60);
}
