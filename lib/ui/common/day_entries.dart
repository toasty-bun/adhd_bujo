import '../../data/database.dart';
import '../../util/date_format.dart';
import 'visible_entries.dart';

/// The day an entry belongs to: the day it is scheduled for, else the day it
/// is planned for, else the day it was logged.
DateTime entryDay(Entry e) =>
    dateOnly(e.timestamp ?? e.plannedDate ?? e.createdAt);

/// Entries that belong to [day], ready to display.
///
/// On the current day (`isToday`) migrated and dropped entries are hidden,
/// like on any active list. On other days they stay visible (after the open
/// and done ones) so the day reads as a record of what happened.
List<Entry> entriesForDayView(
  List<Entry> entries,
  DateTime day, {
  required bool isToday,
}) {
  final onDay = entries.where((e) => isSameDay(entryDay(e), day)).toList();
  if (isToday) return visibleEntries(onDay);

  int rank(Entry e) => switch (e.status) {
        EntryStatus.open => 0,
        EntryStatus.done => 1,
        EntryStatus.migrated => 2,
        EntryStatus.dropped => 3,
      };
  return onDay
    ..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      return byRank != 0 ? byRank : a.createdAt.compareTo(b.createdAt);
    });
}

/// A day's entries split into those with a time, in time order, and the rest.
class DayGroups {
  const DayGroups({required this.scheduled, required this.anytime});

  final List<Entry> scheduled;
  final List<Entry> anytime;
}

/// Splits [dayEntries] (already chosen and ordered by [entriesForDayView]) so
/// the day reads as a plan: what has a time, earliest first, then the rest in
/// the order given.
DayGroups groupDayEntries(List<Entry> dayEntries) {
  final scheduled = [
    for (final e in dayEntries)
      if (e.timestamp != null) e,
  ]..sort((a, b) {
      final byTime = a.timestamp!.compareTo(b.timestamp!);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  final anytime = [
    for (final e in dayEntries)
      if (e.timestamp == null) e,
  ];
  return DayGroups(scheduled: scheduled, anytime: anytime);
}

/// Open tasks that belong to [day] but have no time yet: the day's to-dos
/// waiting to be given a slot. Oldest first.
List<Entry> unscheduledTasksFor(List<Entry> entries, DateTime day) {
  return entries
      .where((e) =>
          e.type == EntryType.task &&
          e.status == EntryStatus.open &&
          e.timestamp == null &&
          isSameDay(entryDay(e), day))
      .toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
}

/// Open tasks from days before [day]: the ones waiting for the migrate-or-drop
/// decision. Oldest first.
List<Entry> unfinishedBefore(List<Entry> entries, DateTime day) {
  return entries
      .where((e) =>
          e.type == EntryType.task &&
          e.status == EntryStatus.open &&
          entryDay(e).isBefore(day))
      .toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
}
