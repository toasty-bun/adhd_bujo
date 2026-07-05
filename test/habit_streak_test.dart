import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/util/habit_streak.dart';
import 'package:flutter_test/flutter_test.dart';

Entry _doneEntry(DateTime createdAt) {
  return Entry(
    id: 0,
    content: 'Drink Water',
    type: EntryType.task,
    status: EntryStatus.done,
    createdAt: createdAt,
  );
}

Entry _openEntry(DateTime createdAt) {
  return Entry(
    id: 0,
    content: 'Drink Water',
    type: EntryType.task,
    status: EntryStatus.open,
    createdAt: createdAt,
  );
}

void main() {
  final today = DateTime(2026, 7, 5);

  test('no entries means no streak', () {
    final stats = calculateHabitStreak([], now: today);
    expect(stats.currentStreak, 0);
    expect(stats.longestStreak, 0);
  });

  test('today done counts as a 1-day streak', () {
    final stats = calculateHabitStreak([_doneEntry(today)], now: today);
    expect(stats.currentStreak, 1);
    expect(stats.longestStreak, 1);
  });

  test('today not done yet does not break yesterday\'s streak', () {
    final entries = [
      _doneEntry(today.subtract(const Duration(days: 1))),
      _doneEntry(today.subtract(const Duration(days: 2))),
      _openEntry(today),
    ];
    final stats = calculateHabitStreak(entries, now: today);
    expect(stats.currentStreak, 2);
  });

  test('a gap breaks the current streak', () {
    final entries = [
      _doneEntry(today),
      // gap at today - 1
      _doneEntry(today.subtract(const Duration(days: 2))),
    ];
    final stats = calculateHabitStreak(entries, now: today);
    expect(stats.currentStreak, 1);
  });

  test('longest streak reflects the best run even after it ended', () {
    final entries = [
      // A 3-day streak from 10 to 8 days ago, then a gap, then today alone.
      _doneEntry(today.subtract(const Duration(days: 10))),
      _doneEntry(today.subtract(const Duration(days: 9))),
      _doneEntry(today.subtract(const Duration(days: 8))),
      _doneEntry(today),
    ];
    final stats = calculateHabitStreak(entries, now: today);
    expect(stats.currentStreak, 1);
    expect(stats.longestStreak, 3);
  });

  test('recentHistory spans the requested window in chronological order',
      () {
    final stats = calculateHabitStreak(
      [_doneEntry(today)],
      now: today,
      historyDays: 5,
    );
    expect(stats.recentHistory.length, 5);
    final days = stats.recentHistory.keys.toList();
    expect(days.first, today.subtract(const Duration(days: 4)));
    expect(days.last, today);
    expect(stats.recentHistory[today], isTrue);
  });
}
