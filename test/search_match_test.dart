import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/ui/search/search_match.dart';
import 'package:flutter_test/flutter_test.dart';

Entry _entry({
  required int id,
  required String content,
  EntryType type = EntryType.task,
  DateTime? timestamp,
  required DateTime createdAt,
}) {
  return Entry(
    id: id,
    content: content,
    type: type,
    status: EntryStatus.open,
    timestamp: timestamp,
    createdAt: createdAt,
  );
}

void main() {
  final day = DateTime(2026, 7, 13);

  group('matchesSearchQuery', () {
    test('matches a case-insensitive substring', () {
      final entry = _entry(id: 1, content: 'Buy Milk', createdAt: day);
      expect(matchesSearchQuery(entry, 'milk'), isTrue);
      expect(matchesSearchQuery(entry, 'MILK'), isTrue);
      expect(matchesSearchQuery(entry, 'buy m'), isTrue);
    });

    test('does not match unrelated text', () {
      final entry = _entry(id: 1, content: 'Buy Milk', createdAt: day);
      expect(matchesSearchQuery(entry, 'bread'), isFalse);
    });

    test('blank or whitespace-only query matches everything', () {
      final entry = _entry(id: 1, content: 'Buy Milk', createdAt: day);
      expect(matchesSearchQuery(entry, ''), isTrue);
      expect(matchesSearchQuery(entry, '   '), isTrue);
    });
  });

  group('filterEntries', () {
    test('filters by text query', () {
      final entries = [
        _entry(id: 1, content: 'Buy Milk', createdAt: day),
        _entry(id: 2, content: 'Walk dog', createdAt: day),
      ];
      final results = filterEntries(entries, query: 'milk', types: {});
      expect(results.map((e) => e.id), [1]);
    });

    test('empty type set means all types are included', () {
      final entries = [
        _entry(id: 1, content: 'A', type: EntryType.task, createdAt: day),
        _entry(id: 2, content: 'B', type: EntryType.event, createdAt: day),
        _entry(id: 3, content: 'C', type: EntryType.note, createdAt: day),
      ];
      final results = filterEntries(entries, query: '', types: {});
      expect(results.length, 3);
    });

    test('type filter is ANDed with the text query', () {
      final entries = [
        _entry(id: 1, content: 'Milk', type: EntryType.task, createdAt: day),
        _entry(id: 2, content: 'Milk', type: EntryType.note, createdAt: day),
        _entry(id: 3, content: 'Bread', type: EntryType.task, createdAt: day),
      ];
      final results = filterEntries(
        entries,
        query: 'milk',
        types: {EntryType.task},
      );
      expect(results.map((e) => e.id), [1]);
    });

    test('non-empty type set restricts to the selected types', () {
      final entries = [
        _entry(id: 1, content: 'A', type: EntryType.task, createdAt: day),
        _entry(id: 2, content: 'B', type: EntryType.event, createdAt: day),
        _entry(id: 3, content: 'C', type: EntryType.note, createdAt: day),
      ];
      final results = filterEntries(
        entries,
        query: '',
        types: {EntryType.task, EntryType.note},
      );
      expect(results.map((e) => e.id).toSet(), {1, 3});
    });

    test('sorts most-recent-first by timestamp, falling back to createdAt',
        () {
      final entries = [
        _entry(
          id: 1,
          content: 'Oldest timestamp',
          timestamp: day.subtract(const Duration(days: 2)),
          createdAt: day,
        ),
        _entry(
          id: 2,
          content: 'No timestamp, newest createdAt',
          createdAt: day.add(const Duration(days: 1)),
        ),
        _entry(
          id: 3,
          content: 'Newest timestamp',
          timestamp: day.add(const Duration(days: 5)),
          createdAt: day,
        ),
      ];
      final results = filterEntries(entries, query: '', types: {});
      expect(results.map((e) => e.id), [3, 2, 1]);
    });
  });
}
