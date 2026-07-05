import '../data/database.dart';
import 'date_format.dart';

class HabitStreakStats {
  const HabitStreakStats({
    required this.currentStreak,
    required this.longestStreak,
    required this.recentHistory,
  });

  /// Consecutive completed days ending today. Today not being done yet
  /// doesn't break this — it just isn't counted until it's done.
  final int currentStreak;

  /// The longest run of consecutive completed days across all recorded
  /// entries (not limited to [recentHistory]'s window).
  final int longestStreak;

  /// Date-only -> completed, for the last [historyDays] days
  /// (chronological order, oldest first), for rendering a history grid.
  final Map<DateTime, bool> recentHistory;
}

HabitStreakStats calculateHabitStreak(
  List<Entry> entries, {
  DateTime? now,
  int historyDays = 35,
}) {
  final today = dateOnly(now ?? DateTime.now());

  final doneDays = <DateTime>{
    for (final e in entries)
      if (e.status == EntryStatus.done) dateOnly(e.createdAt),
  };

  var currentStreak = 0;
  var day = today;
  var isToday = true;
  while (true) {
    if (doneDays.contains(day)) {
      currentStreak++;
    } else if (!isToday) {
      break;
    }
    isToday = false;
    day = day.subtract(const Duration(days: 1));
  }

  final sortedDoneDays = doneDays.toList()..sort();
  var longestStreak = 0;
  var running = 0;
  DateTime? previous;
  for (final d in sortedDoneDays) {
    if (previous != null && d.difference(previous).inDays == 1) {
      running++;
    } else {
      running = 1;
    }
    if (running > longestStreak) longestStreak = running;
    previous = d;
  }
  if (currentStreak > longestStreak) longestStreak = currentStreak;

  final recentHistory = <DateTime, bool>{
    for (var i = historyDays - 1; i >= 0; i--)
      today.subtract(Duration(days: i)): doneDays.contains(
        today.subtract(Duration(days: i)),
      ),
  };

  return HabitStreakStats(
    currentStreak: currentStreak,
    longestStreak: longestStreak,
    recentHistory: recentHistory,
  );
}
