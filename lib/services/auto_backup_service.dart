import '../data/repositories/backup_repository.dart';
import '../util/date_format.dart';
import 'backup_archive.dart';

enum BackupKind {
  /// The once-a-day automatic backup.
  daily,

  /// Taken right before a restore replaced the data, as an undo.
  beforeRestore,
}

class StoredBackup {
  const StoredBackup({
    required this.name,
    required this.kind,
    required this.time,
  });

  final String name;
  final BackupKind kind;

  /// The day (for [BackupKind.daily]) or the moment ([BackupKind.beforeRestore])
  /// the backup was taken.
  final DateTime time;
}

/// Keeps a rolling set of backups in a [BackupArchive]: one per day, plus a
/// safety copy before every restore.
///
/// This protects against mistakes and bugs (a bad restore, a bad update). It
/// lives on the same device as the journal, so it is not a defence against
/// losing the device; the manual export is for that.
class AutoBackupService {
  AutoBackupService(
    this._backup,
    this._archive, {
    DateTime Function()? clock,
    Future<bool> Function()? isEnabled,
  }) : _clock = clock ?? DateTime.now,
       _isEnabled = isEnabled ?? (() async => true);

  final BackupRepository _backup;
  final BackupArchive _archive;
  final DateTime Function() _clock;

  /// Whether the user wants daily backups. Asked every time, so switching it
  /// takes effect at once. It does not affect [backupBeforeRestore].
  final Future<bool> Function() _isEnabled;

  /// How many daily backups are kept.
  static const keepDaily = 14;

  /// How many before-restore backups are kept.
  static const keepBeforeRestore = 5;

  static const _dailyPrefix = 'auto_';
  static const _beforeRestorePrefix = 'before_restore_';

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _day(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

  static String dailyName(DateTime day) => '$_dailyPrefix${_day(day)}.json';

  static String beforeRestoreName(DateTime at) =>
      '$_beforeRestorePrefix'
      '${_day(at)}_${_two(at.hour)}${_two(at.minute)}${_two(at.second)}.json';

  /// Writes today's backup unless the setting is off, one already exists, or
  /// there is nothing to back up. Returns whether a backup was written.
  ///
  /// An empty journal is never backed up: after an accident that emptied the
  /// data, the pruning that follows a new backup must not push out the good
  /// ones.
  Future<bool> backupIfDue() async {
    if (!await _isEnabled()) return false;

    final now = _clock();
    final name = dailyName(now);
    if ((await _archive.list()).contains(name)) return false;
    if (!await _hasData()) return false;

    await _archive.write(name, await _backup.exportJson(now: now));
    await _prune(BackupKind.daily, keepDaily);
    return true;
  }

  /// Saves the current data as an undo point before it is replaced. Returns
  /// its name, or null if there was nothing to save.
  Future<String?> backupBeforeRestore() async {
    if (!await _hasData()) return null;

    final now = _clock();
    final name = beforeRestoreName(now);
    await _archive.write(name, await _backup.exportJson(now: now));
    await _prune(BackupKind.beforeRestore, keepBeforeRestore);
    return name;
  }

  /// Restores [json], saving the current data first. The file is validated
  /// before anything is written, so an unusable file leaves both the data and
  /// the saved backups untouched.
  Future<BackupSummary> restoreSafely(String json) async {
    _backup.inspect(json);
    await backupBeforeRestore();
    return _backup.restoreFromJson(json);
  }

  /// All stored backups, newest first.
  Future<List<StoredBackup>> list() async {
    final backups = [for (final name in await _archive.list()) ?_parse(name)]
      ..sort((a, b) => b.time.compareTo(a.time));
    return backups;
  }

  Future<String> read(StoredBackup backup) => _archive.read(backup.name);

  /// Deletes every stored backup, daily and before-restore alike. Returns how
  /// many were deleted. Files this service doesn't recognise are left alone.
  Future<int> deleteAll() async {
    final all = await list();
    for (final backup in all) {
      await _archive.delete(backup.name);
    }
    return all.length;
  }

  Future<bool> _hasData() async {
    final summary = await _backup.currentSummary();
    return summary.entries > 0 || summary.collections > 0;
  }

  Future<void> _prune(BackupKind kind, int keep) async {
    final ofKind = [
      for (final b in await list())
        if (b.kind == kind) b,
    ];
    for (final old in ofKind.skip(keep)) {
      await _archive.delete(old.name);
    }
  }

  static StoredBackup? _parse(String name) {
    final daily = RegExp(
      r'^auto_(\d{4})-(\d{2})-(\d{2})\.json$',
    ).firstMatch(name);
    if (daily != null) {
      return StoredBackup(
        name: name,
        kind: BackupKind.daily,
        time: DateTime(
          int.parse(daily[1]!),
          int.parse(daily[2]!),
          int.parse(daily[3]!),
        ),
      );
    }
    final safety = RegExp(
      r'^before_restore_(\d{4})-(\d{2})-(\d{2})_(\d{2})(\d{2})(\d{2})\.json$',
    ).firstMatch(name);
    if (safety != null) {
      return StoredBackup(
        name: name,
        kind: BackupKind.beforeRestore,
        time: DateTime(
          int.parse(safety[1]!),
          int.parse(safety[2]!),
          int.parse(safety[3]!),
          int.parse(safety[4]!),
          int.parse(safety[5]!),
          int.parse(safety[6]!),
        ),
      );
    }
    return null;
  }
}

/// A short label for a stored backup, for lists.
String describeStoredBackup(StoredBackup backup) => switch (backup.kind) {
  BackupKind.daily => 'Daily · ${formatHeaderDate(backup.time)}',
  BackupKind.beforeRestore =>
    'Before a restore · '
        '${formatHeaderDate(backup.time)}, ${formatTime(backup.time)}',
};
