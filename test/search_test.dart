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

  Future<void> addEntry(WidgetTester tester, String content) async {
    await tester.enterText(
      find.byKey(const Key('quickAddField_null')),
      content,
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<void> cycleType(WidgetTester tester, String fromLabel) async {
    await tester.tap(find.byTooltip(fromLabel));
    await tester.pumpAndSettle();
  }

  Future<void> openSearch(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Search entries'));
    await tester.pumpAndSettle();
  }

  testWidgets('typing a query narrows results to matching entries',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await addEntry(tester, 'Buy Milk');
    await addEntry(tester, 'Walk dog');

    await openSearch(tester);

    expect(find.text('Buy Milk'), findsOneWidget);
    expect(find.text('Walk dog'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('searchField')), 'milk');
    await tester.pumpAndSettle();

    expect(find.text('Buy Milk'), findsOneWidget);
    expect(find.text('Walk dog'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('a type filter chip narrows results by entry type',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await addEntry(tester, 'Buy Milk'); // Task (default type).
    await cycleType(tester, 'Task'); // Task -> Event.
    await addEntry(tester, 'Team Meeting');

    await openSearch(tester);

    await tester.tap(find.text('Event'));
    await tester.pumpAndSettle();

    expect(find.text('Team Meeting'), findsOneWidget);
    expect(find.text('Buy Milk'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('no matches shows an empty-state message', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await addEntry(tester, 'Buy Milk');
    await openSearch(tester);

    await tester.enterText(
      find.byKey(const Key('searchField')),
      'nonexistent',
    );
    await tester.pumpAndSettle();

    expect(find.text('No entries match "nonexistent"'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('tapping a result opens it in the edit screen', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await addEntry(tester, 'Buy Milk');
    await openSearch(tester);

    await tester.tap(find.text('Buy Milk'));
    await tester.pumpAndSettle();

    expect(find.text('Edit entry'), findsOneWidget);
    expect(
      find.widgetWithText(TextField, 'Buy Milk'),
      findsOneWidget,
    );

    await disposeApp(tester);
  });
}
