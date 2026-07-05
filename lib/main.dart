import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/collection_providers.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();
  await container.read(collectionRepositoryProvider).generateDueHabitEntries();

  runApp(
    UncontrolledProviderScope(container: container, child: const BujoApp()),
  );
}
