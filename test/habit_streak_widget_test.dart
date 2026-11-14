import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  Widget buildApp() {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(
          AppDatabase.forTesting(NativeDatabase.memory()),
        ),
        notificationServiceProvider.overrideWithValue(
          FakeNotificationService(),
        ),
      ],
      child: const BujoApp(),
    );
  }

  // See test/widget_test.dart for why this is needed.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets(
      'habit collection streak view updates when the daily task is completed',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // Create a habit collection (auto-generates today's task, open).
    await tester.tap(find.text('Collections'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('New collection'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('createCollectionNameField')),
      'Drink Water',
    );
    await tester.tap(find.text('Habit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    // Streak badge on the list should not show yet (0-day streak).
    expect(find.text('0'), findsNothing);

    await tester.tap(find.text('Drink Water'));
    await tester.pumpAndSettle();

    expect(find.text('0 days'), findsOneWidget);
    expect(find.text('Best: 0'), findsOneWidget);

    // Mark today's auto-generated task done.
    await tester.tap(find.byIcon(Icons.fiber_manual_record));
    await tester.pumpAndSettle();

    expect(find.text('1 day'), findsOneWidget);
    expect(find.text('Best: 1'), findsOneWidget);

    // Back on the list, the streak badge should now show.
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);

    await disposeApp(tester);
  });
}
