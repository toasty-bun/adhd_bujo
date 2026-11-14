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

  late FakeNotificationService notifications;

  Widget buildApp() {
    notifications = FakeNotificationService();
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(
          AppDatabase.forTesting(NativeDatabase.memory()),
        ),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
      child: const BujoApp(),
    );
  }

  // See test/widget_test.dart for why this is needed.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  Future<void> createHabitAndOpen(WidgetTester tester) async {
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

    await tester.tap(find.text('Drink Water'));
    await tester.pumpAndSettle();
  }

  testWidgets('setting a reminder shows the picked time and schedules it',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await createHabitAndOpen(tester);

    expect(find.text('Set reminder'), findsOneWidget);

    await tester.tap(find.text('Set reminder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK')); // accept default time
    await tester.pumpAndSettle();

    expect(find.text('Set reminder'), findsNothing);
    expect(find.textContaining('Reminder at'), findsOneWidget);
    expect(notifications.scheduled, hasLength(1));

    await disposeApp(tester);
  });

  testWidgets('clearing a reminder reverts to the set-reminder button',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await createHabitAndOpen(tester);

    await tester.tap(find.text('Set reminder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Remove reminder'));
    await tester.pumpAndSettle();

    expect(find.text('Set reminder'), findsOneWidget);
    expect(find.textContaining('Reminder at'), findsNothing);
    expect(notifications.scheduled, isEmpty);

    await disposeApp(tester);
  });
}
