import '../data/database.dart';
import 'date_format.dart';
import 'habit_days.dart';

class HabitStreakStats {
  const HabitStreakStats({
    required this.currentStreak,
    required this.longestStreak,
    required this.recentHistory,
    required this.recentScheduled,
  });

  /// Consecutive completed days ending today. Today not being done yet
  /// doesn't break this \u2014 it just isn't counted until it's done. Days the
  /// habit doesn't run on neither count nor break it.
  final int currentStreak;

  /// The longest such run across all recorded entries (not limited to
  /// [recentHistory]'s window).
  final int longestStreak;

  /// Date-only -> completed, for the last [historyDays] days
  /// (chronological order, oldest first), for rendering a history grid.
  final Map<DateTime, bool> recentHistory;

  /// Date-only -> whether the habit runs that day, for the same days.
  final Map<DateTime, bool> recentScheduled;
}

/// Streaks for a habit's [entries].
///
/// [weekdays] is the habit's schedule (see `util/habit_days.dart`; null is
/// every day). A day it doesn't run on is skipped over: it can't break a
/// streak, and if the habit was done on it anyway that still counts. Judging
/// every past day by the current schedule is an approximation if the schedule
/// has changed.
HabitStreakStats calculateHabitStreak(
  List<Entry> entries, {
  DateTime? now,
  int historyDays = 35,
  int? weekdays,
}) {
  final today = dateOnly(now ?? DateTime.now());
  bool runsOn(DateTime day) => habitRunsOn(weekdays, day.weekday);
  DateTime before(DateTime d) => DateTime(d.year, d.month, d.day - 1);
  DateTime after(DateTime d) => DateTime(d.year, d.month, d.day + 1);

  final doneDays = <DateTime>{
    for (final e in entries)
      if (e.status == EntryStatus.done) dateOnly(e.createdAt),
  };

  var currentStreak = 0;
  var day = today;
  while (true) {
    if (doneDays.contains(day)) {
      currentStreak++;
    } else if (day != today && runsOn(day)) {
      break; // a day it should have been done, and wasn't
    }
    day = before(day);
    // Every habit runs on at least one weekday, so this always ends; the bound
    // also stops it walking back through empty years.
    if (today.difference(day).inDays > 366 * 20) break;
  }

  var longestStreak = 0;
  if (doneDays.isNotEmpty) {
    final sorted = doneDays.toList()..sort();
    var running = 0;
    for (var d = sorted.first; !d.isAfter(sorted.last); d = after(d)) {
      if (doneDays.contains(d)) {
        running++;
        if (running > longestStreak) longestStreak = running;
      } else if (runsOn(d)) {
        running = 0;
      }
    }
  }
  if (currentStreak > longestStreak) longestStreak = currentStreak;

  final history = <DateTime, bool>{};
  final scheduled = <DateTime, bool>{};
  for (var i = historyDays - 1; i >= 0; i--) {
    final d = DateTime(today.year, today.month, today.day - i);
    history[d] = doneDays.contains(d);
    scheduled[d] = runsOn(d);
  }

  return HabitStreakStats(
    currentStreak: currentStreak,
    longestStreak: longestStreak,
    recentHistory: history,
    recentScheduled: scheduled,
  );
}
