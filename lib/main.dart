import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/backup_providers.dart';
import 'providers/collection_providers.dart';
import 'providers/notification_providers.dart';
import 'providers/settings_providers.dart';
import 'ui/app.dart';
import 'ui/common/day_rollover_refresher.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();
  await container.read(notificationServiceProvider).initialize();

  final collectionRepository = container.read(collectionRepositoryProvider);
  await collectionRepository.generateDueHabitEntries();
  await collectionRepository.rescheduleAllReminders();

  // Notifications for entries with a time follow the journal from here on.
  container.read(entryReminderSyncProvider).start();

  final autoBackup = container.read(autoBackupServiceProvider);
  // A failing backup must never get in the way of opening the journal.
  Future<void> backUp() =>
      autoBackup.backupIfDue().then((_) {}).catchError((_) {});
  await backUp();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: DayRolloverRefresher(
        onNewDay: () async {
          await collectionRepository.generateDueHabitEntries();
          await collectionRepository.rescheduleAllReminders();
          await backUp();
        },
        child: const BujoApp(),
      ),
    ),
  );
}
