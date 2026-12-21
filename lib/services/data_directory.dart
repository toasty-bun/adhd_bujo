import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The names the app's own files go by, wherever they are kept.
///
/// The database keeps the name the app had before it was called Seseragi:
/// it is never shown to anyone, and the same name on every platform keeps
/// moving and restoring simple.
const databaseFileName = 'adhd_bujo.sqlite';
const settingsFileName = 'settings.json';
const backupsFolderName = 'backups';

/// SQLite's side files, which belong with the database if it has any.
const _databaseSideFiles = ['-wal', '-shm', '-journal'];

enum DataMigration {
  /// There was nothing to bring across (a first run, or a platform whose
  /// folder was never shared).
  notNeeded,

  /// The data has already been moved (or the new location is already in use).
  alreadyDone,

  /// Files were copied across just now.
  copied,
}

/// Copies the app's files from [from], where early versions kept them, into
/// the app's own folder [to].
///
/// - It only ever **copies**. Nothing is deleted or changed in [from], so the
///   old files stay as a safety net.
/// - The database is copied **last**, and its presence in [to] is what means
///   "done". So a move that is interrupted simply starts over next time, and
///   one that has finished is never repeated, whatever has changed since.
/// - Until then [from] is the source of truth, so files already in [to] from
///   an earlier attempt are overwritten.
/// - Only the app's own files are touched: the database (and its side files),
///   `settings.json`, and the `.json` files in `backups/`. Everything else in
///   [from], which may be someone's Documents folder, is left alone.
Future<DataMigration> migrateDataDirectory({
  required Directory from,
  required Directory to,
}) async {
  if (p.equals(from.path, to.path)) return DataMigration.notNeeded;

  final newDatabase = File(p.join(to.path, databaseFileName));
  if (await newDatabase.exists()) return DataMigration.alreadyDone;

  final oldDatabase = File(p.join(from.path, databaseFileName));
  final oldSettings = File(p.join(from.path, settingsFileName));
  final oldBackups = Directory(p.join(from.path, backupsFolderName));
  if (!await oldDatabase.exists() &&
      !await oldSettings.exists() &&
      !await oldBackups.exists()) {
    return DataMigration.notNeeded;
  }

  await to.create(recursive: true);

  if (await oldSettings.exists()) {
    await _copyFile(oldSettings, File(p.join(to.path, settingsFileName)));
  }

  if (await oldBackups.exists()) {
    final newBackups = Directory(p.join(to.path, backupsFolderName));
    await newBackups.create(recursive: true);
    await for (final entity in oldBackups.list()) {
      if (entity is File && p.extension(entity.path) == '.json') {
        await _copyFile(
          entity,
          File(p.join(newBackups.path, p.basename(entity.path))),
        );
      }
    }
  }

  if (await oldDatabase.exists()) {
    for (final suffix in _databaseSideFiles) {
      final side = File('${oldDatabase.path}$suffix');
      if (await side.exists()) {
        await _copyFile(side, File('${newDatabase.path}$suffix'));
      }
    }
    // Last, so that its arrival means everything before it is in place.
    await _copyFile(oldDatabase, newDatabase);
  }

  return DataMigration.copied;
}

/// Copies [source] to [target] through a temporary name, checking the size, so
/// a half-written file can never sit under a real name.
Future<void> _copyFile(File source, File target) async {
  final temp = File('${target.path}.copying');
  await source.copy(temp.path);
  if (await temp.length() != await source.length()) {
    await temp.delete();
    throw FileSystemException('Copy came out a different size', source.path);
  }
  await temp.rename(target.path);
}

/// The folder the app keeps its data in.
///
/// On Windows, macOS and Linux that is the app's own folder (the
/// `getApplicationDocumentsDirectory` of those platforms is the person's
/// shared Documents folder, which is no place for a database or a file called
/// `settings.json`), with any data left in Documents by earlier versions
/// copied across first. On Android and iOS the documents directory is already
/// private to the app, so nothing moves.
///
/// If the move can't be done, the old folder is used for this run and the
/// move is tried again next time, so a failure never costs anyone their data.
Future<Directory> resolveDataDirectory({
  required Future<Directory> Function() documents,
  required Future<Directory> Function() appFolder,
  required bool usesAppFolder,
  void Function(Object error)? onError,
}) async {
  final old = await documents();
  if (!usesAppFolder) return old;

  try {
    final folder = await appFolder();
    await migrateDataDirectory(from: old, to: folder);
    return folder;
  } catch (error) {
    onError?.call(error);
    return old;
  }
}

Future<Directory>? _resolved;

/// [resolveDataDirectory] for this device, worked out once per run.
Future<Directory> appDataDirectory() => _resolved ??= resolveDataDirectory(
  documents: getApplicationDocumentsDirectory,
  appFolder: () async {
    final folder = await getApplicationSupportDirectory();
    await folder.create(recursive: true);
    return folder;
  },
  usesAppFolder: switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.macOS ||
    TargetPlatform.linux => true,
    _ => false,
  },
  onError: (error) => debugPrint('Could not move app data: $error'),
);

/// Forgets the remembered folder, for tests.
@visibleForTesting
void resetAppDataDirectoryForTesting() => _resolved = null;
