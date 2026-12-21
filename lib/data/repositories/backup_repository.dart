import 'dart:convert';

import 'package:drift/drift.dart';

import '../../services/notification_service.dart';
import '../database.dart';
import '../../util/habit_days.dart';
import 'collection_repository.dart';

/// Thrown when a backup file can't be read: not JSON, not a Seseragi backup,
/// from a newer app version, or internally inconsistent. Nothing is changed
/// in the database when this is thrown.
class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// How much data a backup holds (or the database currently holds).
class BackupSummary {
  const BackupSummary({required this.entries, required this.collections});

  final int entries;
  final int collections;
}

/// The marker inside a backup file. It predates the app's name and stays as it
/// is, so every backup ever made is still recognised.
const _formatName = 'adhd_bujo_backup';

/// Version of the backup *file* format. Independent of the database schema
/// version: bump it only when this layout changes incompatibly.
const backupFormatVersion = 1;

/// Exports everything to a single JSON document and restores from one.
///
/// Enums are written by name (not by their stored index) and dates as local
/// wall-clock ISO-8601 text, so a backup stays readable and survives schema
/// changes and moving between time zones: a journal day stays the same day.
class BackupRepository {
  BackupRepository(this._db, this._notifications, this._collections);

  final AppDatabase _db;
  final NotificationService _notifications;
  final CollectionRepository _collections;

  Future<BackupSummary> currentSummary() async {
    final entries = await _db.select(_db.entries).get();
    final collections = await _db.select(_db.collections).get();
    return BackupSummary(
      entries: entries.length,
      collections: collections.length,
    );
  }

  /// A JSON document with every collection and entry.
  Future<String> exportJson({DateTime? now}) async {
    final collections = await (_db.select(
      _db.collections,
    )..orderBy([(c) => OrderingTerm.asc(c.id)])).get();
    final entries = await (_db.select(
      _db.entries,
    )..orderBy([(e) => OrderingTerm.asc(e.id)])).get();

    final document = <String, Object?>{
      'format': _formatName,
      'version': backupFormatVersion,
      'schemaVersion': _db.schemaVersion,
      'exportedAt': _date(now ?? DateTime.now()),
      'collections': [
        for (final c in collections)
          {
            'id': c.id,
            'name': c.name,
            'color': c.color,
            'templateType': c.templateType.name,
            'createdAt': _date(c.createdAt),
            'lastGeneratedDate': _dateOrNull(c.lastGeneratedDate),
            'reminderMinutesSinceMidnight': c.reminderMinutesSinceMidnight,
            // Null for every day, else the weekdays as numbers, 1 = Monday.
            'habitWeekdays': c.habitWeekdays == null
                ? null
                : (maskToWeekdays(c.habitWeekdays).toList()..sort()),
          },
      ],
      'entries': [
        for (final e in entries)
          {
            'id': e.id,
            'content': e.content,
            'type': e.type.name,
            'status': e.status.name,
            'timestamp': _dateOrNull(e.timestamp),
            'plannedDate': _dateOrNull(e.plannedDate),
            'duration': e.duration,
            'collectionId': e.collectionId,
            'createdAt': _date(e.createdAt),
          },
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(document);
  }

  /// Checks that [json] is a usable backup and says what is in it, without
  /// touching the database.
  BackupSummary inspect(String json) {
    final backup = _parse(json);
    return BackupSummary(
      entries: backup.entries.length,
      collections: backup.collections.length,
    );
  }

  /// Replaces everything in the database with the contents of [json].
  ///
  /// The file is fully validated first and the swap happens in one
  /// transaction, so a bad or interrupted restore leaves existing data as it
  /// was. Reminders are then rebuilt to match the restored habits.
  Future<BackupSummary> restoreFromJson(String json) async {
    final backup = _parse(json);

    final oldCollectionIds = [
      for (final c in await _db.select(_db.collections).get()) c.id,
    ];

    await _db.transaction(() async {
      await _db.delete(_db.entries).go();
      await _db.delete(_db.collections).go();

      for (final c in backup.collections) {
        await _db.into(_db.collections).insert(c);
      }
      for (final e in backup.entries) {
        await _db.into(_db.entries).insert(e);
      }
    });

    for (final id in oldCollectionIds) {
      await _notifications.cancelReminder(id);
    }
    await _collections.generateDueHabitEntries();
    await _collections.rescheduleAllReminders();

    return BackupSummary(
      entries: backup.entries.length,
      collections: backup.collections.length,
    );
  }

  // --- parsing -----------------------------------------------------------

  _ParsedBackup _parse(String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      throw const BackupFormatException('This file is not valid JSON.');
    }
    if (decoded is! Map<String, Object?> || decoded['format'] != _formatName) {
      throw const BackupFormatException(
        'This is not a Seseragi backup file.',
      );
    }

    final version = decoded['version'];
    if (version is! int) {
      throw const BackupFormatException('The backup has no version number.');
    }
    if (version > backupFormatVersion) {
      throw const BackupFormatException(
        'This backup was made by a newer version of the app. '
        'Update the app and try again.',
      );
    }

    final collections = <CollectionsCompanion>[];
    final collectionIds = <int>{};
    for (final raw in _list(decoded, 'collections')) {
      final map = _map(raw, 'collection');
      final id = _int(map, 'id');
      if (!collectionIds.add(id)) {
        throw BackupFormatException('Collection id $id appears twice.');
      }
      collections.add(
        CollectionsCompanion.insert(
          id: Value(id),
          name: _string(map, 'name'),
          color: _int(map, 'color'),
          templateType: _enum(
            map,
            'templateType',
            CollectionTemplateType.values,
          ),
          createdAt: Value(_requiredDate(map, 'createdAt')),
          lastGeneratedDate: Value(_optionalDate(map, 'lastGeneratedDate')),
          reminderMinutesSinceMidnight: Value(
            _optionalInt(map, 'reminderMinutesSinceMidnight'),
          ),
          habitWeekdays: Value(_optionalWeekdays(map, 'habitWeekdays')),
        ),
      );
    }

    final entries = <EntriesCompanion>[];
    final entryIds = <int>{};
    for (final raw in _list(decoded, 'entries')) {
      final map = _map(raw, 'entry');
      final id = _int(map, 'id');
      if (!entryIds.add(id)) {
        throw BackupFormatException('Entry id $id appears twice.');
      }
      final collectionId = _optionalInt(map, 'collectionId');
      if (collectionId != null && !collectionIds.contains(collectionId)) {
        throw BackupFormatException(
          'Entry $id belongs to collection $collectionId, '
          'which is not in the backup.',
        );
      }
      entries.add(
        EntriesCompanion.insert(
          id: Value(id),
          content: _string(map, 'content'),
          type: _enum(map, 'type', EntryType.values),
          status: _enum(map, 'status', EntryStatus.values),
          timestamp: Value(_optionalDate(map, 'timestamp')),
          plannedDate: Value(_optionalDate(map, 'plannedDate')),
          duration: Value(_optionalDuration(map, 'duration')),
          collectionId: Value(collectionId),
          createdAt: Value(_requiredDate(map, 'createdAt')),
        ),
      );
    }

    return _ParsedBackup(collections, entries);
  }
}

class _ParsedBackup {
  const _ParsedBackup(this.collections, this.entries);

  final List<CollectionsCompanion> collections;
  final List<EntriesCompanion> entries;
}

String _date(DateTime value) => value.toLocal().toIso8601String();

String? _dateOrNull(DateTime? value) => value == null ? null : _date(value);

List<Object?> _list(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is! List<Object?>) {
    throw BackupFormatException('The backup is missing its "$key" list.');
  }
  return value;
}

Map<String, Object?> _map(Object? value, String what) {
  if (value is! Map<String, Object?>) {
    throw BackupFormatException('A $what in the backup is malformed.');
  }
  return value;
}

int _int(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is! int) {
    throw BackupFormatException('"$key" must be a whole number.');
  }
  return value;
}

int? _optionalInt(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value == null) return null;
  if (value is! int) {
    throw BackupFormatException('"$key" must be a whole number or empty.');
  }
  return value;
}

/// The days of a habit's schedule: absent or empty (every day), or a list of
/// weekday numbers 1-7 (Monday is 1). Backups made before schedules existed
/// have no such field, and read as every day.
int? _optionalWeekdays(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value == null) return null;
  if (value is! List<Object?>) {
    throw BackupFormatException('"$key" must be a list of weekdays.');
  }
  final days = <int>{};
  for (final day in value) {
    if (day is! int || day < 1 || day > 7) {
      throw BackupFormatException(
        '"$key" can only hold the numbers 1 (Monday) to 7 (Sunday).',
      );
    }
    days.add(day);
  }
  return weekdaysToMask(days);
}

/// A length in minutes: empty, or a whole number greater than zero.
int? _optionalDuration(Map<String, Object?> map, String key) {
  final value = _optionalInt(map, key);
  if (value != null && value <= 0) {
    throw BackupFormatException('"$key" must be more than zero minutes.');
  }
  return value;
}

String _string(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is! String) {
    throw BackupFormatException('"$key" must be text.');
  }
  return value;
}

T _enum<T extends Enum>(Map<String, Object?> map, String key, List<T> values) {
  final name = _string(map, key);
  for (final value in values) {
    if (value.name == name) return value;
  }
  throw BackupFormatException('Unknown $key "$name".');
}

DateTime _parseDate(String key, Object? raw) {
  if (raw is! String) {
    throw BackupFormatException('"$key" must be a date.');
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    throw BackupFormatException('"$key" is not a valid date: $raw');
  }
  return parsed.toLocal();
}

DateTime _requiredDate(Map<String, Object?> map, String key) =>
    _parseDate(key, map[key]);

DateTime? _optionalDate(Map<String, Object?> map, String key) {
  final raw = map[key];
  return raw == null ? null : _parseDate(key, raw);
}
