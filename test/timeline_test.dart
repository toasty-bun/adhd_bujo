import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/ui/timeline/widgets/timeline_grid.dart';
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

  // See test/widget_test.dart for why this is needed: disposing the
  // ProviderScope cancels drift query streams, which schedule a
  // zero-duration Timer that flutter_test's pending-timer check trips on
  // unless it's flushed before the test ends.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  Future<void> goToTimelineTab(WidgetTester tester) async {
    await tester.tap(find.text('Timeline'));
    await tester.pumpAndSettle();
  }

  Future<void> openScheduleSheet(WidgetTester tester) async {
    final gridTopLeft = tester.getTopLeft(find.byType(TimelineGrid));
    await tester.tapAt(gridTopLeft + const Offset(70, 20));
    await tester.pumpAndSettle();
  }

  Future<void> scheduleEntry(WidgetTester tester, String content) async {
    await openScheduleSheet(tester);
    await tester.enterText(
      find.byKey(const Key('scheduleEntryTextField')),
      content,
    );
    await tester.tap(find.text('Add to timeline'));
    await tester.pumpAndSettle();
  }

  testWidgets('tapping an empty slot schedules a new entry', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await goToTimelineTab(tester);

    await openScheduleSheet(tester);
    expect(find.textContaining('Schedule for'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('scheduleEntryTextField')),
      'Team standup',
    );
    await tester.tap(find.text('Add to timeline'));
    await tester.pumpAndSettle();

    expect(find.text('Team standup'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets(
      'long-pressing a scheduled entry opens actions and can delete it',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await goToTimelineTab(tester);

    await scheduleEntry(tester, 'Deep work');
    expect(find.text('Deep work'), findsOneWidget);

    await tester.longPress(find.text('Deep work'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Deep work'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('tapping a scheduled entry opens the edit screen',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await goToTimelineTab(tester);

    await scheduleEntry(tester, 'Deep work');
    await tester.tap(find.text('Deep work'));
    await tester.pumpAndSettle();

    expect(find.text('Edit entry'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('entries scheduled today do not show on the next day',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await goToTimelineTab(tester);

    await scheduleEntry(tester, 'Only today');
    expect(find.text('Only today'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();

    expect(find.text('Only today'), findsNothing);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();

    expect(find.text('Only today'), findsOneWidget);

    await disposeApp(tester);
  });
}
