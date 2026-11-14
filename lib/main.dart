import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/collection_providers.dart';
import 'providers/notification_providers.dart';
import 'ui/app.dart';
import 'ui/common/day_rollover_refresher.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();
  await container.read(notificationServiceProvider).initialize();

  final collectionRepository = container.read(collectionRepositoryProvider);
  await collectionRepository.generateDueHabitEntries();
  await collectionRepository.rescheduleAllReminders();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: DayRolloverRefresher(
        onNewDay: () async {
          await collectionRepository.generateDueHabitEntries();
          await collectionRepository.rescheduleAllReminders();
        },
        child: const BujoApp(),
      ),
    ),
  );
}
