import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/ui/timeline/timeline_layout.dart';
import 'package:flutter_test/flutter_test.dart';

Entry at(int id, int hour, int minute, {int? duration, bool timed = true}) =>
    Entry(
      id: id,
      content: 'e$id',
      type: EntryType.event,
      timestamp: timed ? DateTime(2026, 11, 14, hour, minute) : null,
      duration: duration,
      status: EntryStatus.open,
      createdAt: DateTime(2026, 11, 14),
    );

PlacedEntry placedFor(List<PlacedEntry> all, int id) =>
    all.firstWhere((p) => p.entry.id == id);

void main() {
  group('layoutDayEntries', () {
    test('entries that do not overlap each get the full width', () {
      final placed = layoutDayEntries([
        at(1, 9, 0, duration: 60),
        at(2, 11, 0, duration: 60),
      ]);

      expect(placed.map((p) => p.columns), [1, 1]);
      expect(placed.map((p) => p.column), [0, 0]);
    });

    test('back-to-back entries do not count as overlapping', () {
      final placed = layoutDayEntries([
        at(1, 9, 0, duration: 60),
        at(2, 10, 0, duration: 60),
      ]);

      expect(placed.map((p) => p.columns), [1, 1]);
    });

    test('two entries at the same time sit side by side', () {
      final placed = layoutDayEntries([
        at(1, 9, 0, duration: 30),
        at(2, 9, 0, duration: 60),
      ]);

      expect(placed.map((p) => p.columns), [2, 2]);
      // The longer one claims the first column.
      expect(placedFor(placed, 2).column, 0);
      expect(placedFor(placed, 1).column, 1);
    });

    test('a column is reused once its entry has ended', () {
      // A 9:00-10:00, B 9:30-10:30, C 10:15-11:00: C fits under A.
      final placed = layoutDayEntries([
        at(1, 9, 0, duration: 60),
        at(2, 9, 30, duration: 60),
        at(3, 10, 15, duration: 45),
      ]);

      expect(placed.map((p) => p.columns), [2, 2, 2]);
      expect(placedFor(placed, 1).column, 0);
      expect(placedFor(placed, 2).column, 1);
      expect(placedFor(placed, 3).column, 0);
    });

    test('three at once need three columns, and later entries start fresh', () {
      final placed = layoutDayEntries([
        at(1, 9, 0, duration: 60),
        at(2, 9, 0, duration: 60),
        at(3, 9, 30, duration: 60),
        at(4, 14, 0, duration: 60),
      ]);

      expect(placedFor(placed, 1).columns, 3);
      expect(placedFor(placed, 2).columns, 3);
      expect(placedFor(placed, 3).columns, 3);
      expect(
        {
          for (final id in [1, 2, 3]) placedFor(placed, id).column,
        },
        {0, 1, 2},
      );
      expect(placedFor(placed, 4).columns, 1);
    });

    test('a very short entry still counts as the minimum block height', () {
      // 9:00 for 5 minutes is drawn as 26 minutes tall, so 9:15 collides.
      final placed = layoutDayEntries([
        at(1, 9, 0, duration: 5),
        at(2, 9, 15, duration: 30),
      ]);

      expect(placed.map((p) => p.columns), [2, 2]);
      expect(placedFor(placed, 1).endMinutes, 9 * 60 + 26);
    });

    test('an entry with no duration is treated as 30 minutes', () {
      final placed = layoutDayEntries([at(1, 9, 0)]);

      expect(placed.single.endMinutes - placed.single.startMinutes, 30);
    });

    test('entries without a scheduled time are ignored', () {
      final placed = layoutDayEntries([
        at(1, 0, 0, timed: false),
        at(2, 9, 0, duration: 30),
      ]);

      expect(placed.map((p) => p.entry.id), [2]);
    });

    test('an entry running past midnight is not cut short in the layout', () {
      final placed = layoutDayEntries([at(1, 23, 30, duration: 120)]);

      expect(placed.single.endMinutes, 25 * 60 + 30);
    });

    test('input order does not matter', () {
      final ordered = layoutDayEntries([
        at(1, 9, 0, duration: 60),
        at(2, 9, 30, duration: 60),
      ]);
      final reversed = layoutDayEntries([
        at(2, 9, 30, duration: 60),
        at(1, 9, 0, duration: 60),
      ]);

      expect(placedFor(reversed, 1).column, placedFor(ordered, 1).column);
      expect(placedFor(reversed, 2).column, placedFor(ordered, 2).column);
    });

    test('no entries, no layout', () {
      expect(layoutDayEntries([]), isEmpty);
    });
  });

  group('timeForTap', () {
    final day = DateTime(2026, 11, 14);
    const hour = 64.0;

    test('snaps to the nearest quarter hour', () {
      expect(
        timeForTap(day, 9 * hour + 3, hourHeight: hour),
        DateTime(2026, 11, 14, 9, 0),
      );
      expect(
        timeForTap(day, 9 * hour + 12, hourHeight: hour),
        DateTime(2026, 11, 14, 9, 15),
      );
      expect(
        timeForTap(day, 9.5 * hour, hourHeight: hour),
        DateTime(2026, 11, 14, 9, 30),
      );
    });

    test('tapping the very bottom never reaches the next day', () {
      for (final y in [23.9 * hour, 24 * hour, 24 * hour + 39]) {
        final time = timeForTap(day, y, hourHeight: hour);

        expect(time, DateTime(2026, 11, 14, 23, 45), reason: 'y=$y');
        expect(time.day, 14);
      }
    });

    test('tapping above the top gives midnight', () {
      expect(timeForTap(day, -5, hourHeight: hour), DateTime(2026, 11, 14));
    });
  });
}
