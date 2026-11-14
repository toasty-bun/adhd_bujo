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

  // Disposing the ProviderScope cancels drift's query streams, which
  // schedule a zero-duration cleanup Timer. Force that disposal (and flush
  // the timer) before the test ends, or flutter_test's pending-timer check
  // fails even though the timer would have fired harmlessly on its own.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets('shows bottom nav with three destinations', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(3));

    await disposeApp(tester);
  });

  testWidgets('rapid log starts empty and shows the quick add bar',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('Nothing logged yet'), findsOneWidget);
    expect(find.text('Quick add...'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('quick-adding a task shows it in the list', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Buy milk'), findsOneWidget);
    expect(find.text('Nothing logged yet'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('tapping the leading glyph marks a task done', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Finish report');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.fiber_manual_record));
    await tester.pumpAndSettle();

    final text = tester.widget<Text>(find.text('Finish report'));
    expect(text.style?.decoration, TextDecoration.lineThrough);

    await disposeApp(tester);
  });
}
