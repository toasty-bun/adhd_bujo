import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/backup_repository.dart';
import '../services/backup_files.dart';
import 'collection_providers.dart';
import 'database_provider.dart';
import 'notification_providers.dart';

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
