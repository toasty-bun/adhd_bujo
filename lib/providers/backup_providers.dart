import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../data/repositories/backup_repository.dart';
import '../services/auto_backup_service.dart';
import '../services/backup_archive.dart';
import '../services/data_directory.dart';
import '../services/backup_files.dart';
import 'collection_providers.dart';
import 'database_provider.dart';
import 'notification_providers.dart';
import 'settings_providers.dart';

final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  return BackupRepository(
    ref.watch(databaseProvider),
    ref.watch(notificationServiceProvider),
    ref.watch(collectionRepositoryProvider),
  );
});

final backupFilesProvider = Provider<BackupFiles>((ref) {
  return const FilePickerBackupFiles();
});

/// Where automatic backups live: a private `backups` folder next to the
/// database.
final backupArchiveProvider = Provider<BackupArchive>((ref) {
  return DirectoryBackupArchive(() async {
    final folder = await appDataDirectory();
    return Directory(p.join(folder.path, backupsFolderName));
  });
});

final autoBackupServiceProvider = Provider<AutoBackupService>((ref) {
  return AutoBackupService(
    ref.watch(backupRepositoryProvider),
    ref.watch(backupArchiveProvider),
    isEnabled: () => readAutoBackupEnabled(ref.read(settingsStoreProvider)),
  );
});

/// The stored automatic backups, newest first. Invalidate after anything that
/// adds or removes one.
final storedBackupsProvider = FutureProvider.autoDispose<List<StoredBackup>>((
  ref,
) {
  return ref.watch(autoBackupServiceProvider).list();
});
