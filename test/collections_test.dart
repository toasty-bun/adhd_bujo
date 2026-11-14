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

  Future<void> goToCollectionsTab(WidgetTester tester) async {
    await tester.tap(find.text('Collections'));
    await tester.pumpAndSettle();
  }

  Future<void> createCollection(
    WidgetTester tester,
    String name, {
    bool habit = false,
  }) async {
    await tester.tap(find.byTooltip('New collection'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('createCollectionNameField')),
      name,
    );
    if (habit) {
      await tester.tap(find.text('Habit'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
  }

  testWidgets('collections tab starts empty', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await goToCollectionsTab(tester);

    expect(find.text('No collections yet'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('creating a collection shows it in the list with its template',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await goToCollectionsTab(tester);

    await createCollection(tester, 'Drink Water', habit: true);

    expect(find.text('Drink Water'), findsOneWidget);
    expect(find.text('Habit'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets(
      'opening a collection and quick-adding links an entry to it',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await goToCollectionsTab(tester);

    await createCollection(tester, 'Drink Water');
    await tester.tap(find.text('Drink Water'));
    await tester.pumpAndSettle();

    expect(find.text('No entries yet'), findsOneWidget);

    // First collection created in a fresh in-memory db, so its id is 1;
    // QuickAddBar keys its field by collectionId to stay unique alongside
    // the Rapid Log tab's own quick-add field, which stays mounted
    // underneath this pushed route.
    await tester.enterText(
      find.byKey(const Key('quickAddField_1')),
      'Glass #1',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Glass #1'), findsOneWidget);
    expect(find.text('No entries yet'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('deleting a collection removes it from the list',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await goToCollectionsTab(tester);

    await createCollection(tester, 'Drink Water');
    await tester.tap(find.text('Drink Water'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Drink Water'), findsNothing);
    expect(find.text('No collections yet'), findsOneWidget);

    await disposeApp(tester);
  });
}
