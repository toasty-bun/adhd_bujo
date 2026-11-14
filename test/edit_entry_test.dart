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

  Future<void> quickAddTask(WidgetTester tester, String content) async {
    await tester.enterText(find.byType(TextField), content);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  testWidgets('editing content updates the entry in the rapid log',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await quickAddTask(tester, 'Buy milk');
    await tester.tap(find.text('Buy milk'));
    await tester.pumpAndSettle();

    expect(find.text('Edit entry'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('editEntryContentField')),
      'Buy oat milk',
    );
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    expect(find.text('Edit entry'), findsNothing);
    expect(find.text('Buy oat milk'), findsOneWidget);
    expect(find.text('Buy milk'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('adding a time via the edit screen schedules the entry',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await quickAddTask(tester, 'Team standup');
    await tester.tap(find.text('Team standup'));
    await tester.pumpAndSettle();

    expect(find.text('Add time'), findsOneWidget);

    await tester.tap(find.text('Add time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK')); // accept default date
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK')); // accept default time
    await tester.pumpAndSettle();

    expect(find.text('Add time'), findsNothing);
    expect(find.textContaining('min'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    await disposeApp(tester);
  });

  testWidgets('deleting from the edit screen menu removes the entry and pops',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await quickAddTask(tester, 'Throwaway note');
    await tester.tap(find.text('Throwaway note'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Edit entry'), findsNothing);
    expect(find.text('Throwaway note'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets(
      'assigning a collection from the edit screen links the entry to it',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // Create a collection first.
    await tester.tap(find.text('Collections'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('New collection'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('createCollectionNameField')),
      'Drink Water',
    );
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    // Quick-add an unlinked entry from the Rapid Log tab.
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    await quickAddTask(tester, 'Glass #1');

    // Open its edit screen and assign it to the collection just created
    // (id 1, since it's the first collection in a fresh in-memory db).
    await tester.tap(find.text('Glass #1'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('collectionDropdown')));
    await tester.pumpAndSettle();
    // DropdownButton's popup route reports a hit-test-miss warning here due
    // to its internal positioning layers (RenderIgnorePointer/RenderOffstage
    // used for the popup's open animation), but the tap correctly reaches
    // the item's InkWell via the real gesture arena regardless — confirmed
    // by the "No entries yet" assertion below actually going from true to
    // false only when this tap runs.
    await tester.tap(
      find.byKey(const Key('collectionOption_1')).last,
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    // Confirm it now shows up inside the collection.
    await tester.tap(find.text('Collections'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Drink Water'));
    await tester.pumpAndSettle();

    // "Glass #1" also stays mounted in the Rapid Log tab underneath (it
    // shows all entries regardless of collection), so also assert the
    // empty-state is gone to actually prove the assignment took effect
    // rather than just finding a bleed-through match from that other tab.
    expect(find.text('No entries yet'), findsNothing);
    expect(find.text('Glass #1'), findsOneWidget);

    await disposeApp(tester);
  });
}
