import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/ui/timeline/widgets/timeline_grid.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  final today = dateOnly(DateTime.now());
  final tomorrow = today.add(const Duration(days: 1));

  late AppDatabase db;
  late EntryRepository repo;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = EntryRepository(db);
  });

  Future<void> addEvent(
    String content,
    DateTime day,
    int hour,
    int minute, {
    int duration = 60,
  }) => repo.createEntry(
    content: content,
    type: EntryType.event,
    timestamp: DateTime(day.year, day.month, day.day, hour, minute),
    duration: duration,
  );

  Future<void> openTimeline(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          notificationServiceProvider.overrideWithValue(
            FakeNotificationService(),
          ),
        ],
        child: const BujoApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Timeline'));
    await tester.pumpAndSettle();
  }

  Future<void> nextDay(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Next day'));
    await tester.pumpAndSettle();
  }

  // See test/widget_test.dart for why this is needed.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets('overlapping entries are both visible, side by side', (
    tester,
  ) async {
    await addEvent('Standup', tomorrow, 15, 0);
    await addEvent('Dentist', tomorrow, 15, 0);
    await openTimeline(tester);
    await nextDay(tester);

    final standup = tester.getRect(
      find
          .ancestor(of: find.text('Standup'), matching: find.byType(Material))
          .first,
    );
    final dentist = tester.getRect(
      find
          .ancestor(of: find.text('Dentist'), matching: find.byType(Material))
          .first,
    );

    expect(standup.top, dentist.top);
    expect(standup.overlaps(dentist), isFalse);
    final grid = tester.getRect(find.byType(TimelineGrid));
    expect(standup.width, lessThan(grid.width / 2));
    expect(dentist.width, lessThan(grid.width / 2));

    await disposeApp(tester);
  });

  testWidgets('a lone entry still takes the full width', (tester) async {
    await addEvent('Solo', tomorrow, 15, 0);
    await openTimeline(tester);
    await nextDay(tester);

    final solo = tester.getRect(
      find
          .ancestor(of: find.text('Solo'), matching: find.byType(Material))
          .first,
    );
    final grid = tester.getRect(find.byType(TimelineGrid));

    expect(solo.width, greaterThan(grid.width * 0.8));

    await disposeApp(tester);
  });

  testWidgets('a day with entries opens scrolled to the first one', (
    tester,
  ) async {
    await addEvent('Late afternoon', tomorrow, 16, 0);
    await openTimeline(tester);
    await nextDay(tester);

    final grid = tester.getRect(find.byType(TimelineGrid));
    final block = tester.getRect(find.text('Late afternoon'));

    expect(grid.contains(block.center), isTrue);

    await disposeApp(tester);
  });

  testWidgets('an empty other day opens at 7 AM', (tester) async {
    await openTimeline(tester);
    await nextDay(tester);

    final grid = tester.getRect(find.byType(TimelineGrid));
    final label = tester.getRect(find.text('7 AM'));

    expect(label.top - grid.top, lessThan(8));
    expect(label.top - grid.top, greaterThanOrEqualTo(0));

    await disposeApp(tester);
  });

  testWidgets('today shows a now line, other days do not', (tester) async {
    await openTimeline(tester);

    expect(find.byKey(const Key('timelineNowLine')), findsOneWidget);

    await nextDay(tester);
    expect(find.byKey(const Key('timelineNowLine')), findsNothing);

    await tester.tap(find.byTooltip('Jump to today'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('timelineNowLine')), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('the now line does not swallow taps meant for the grid', (
    tester,
  ) async {
    await openTimeline(tester);

    final line = tester.getRect(find.byKey(const Key('timelineNowLine')));
    await tester.tapAt(Offset(line.center.dx + 40, line.center.dy));
    await tester.pumpAndSettle();

    expect(find.textContaining('Schedule for'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('jump to today appears only away from today', (tester) async {
    await openTimeline(tester);
    expect(find.byTooltip('Jump to today'), findsNothing);

    await nextDay(tester);
    expect(find.text(formatHeaderDate(tomorrow)), findsOneWidget);
    expect(find.byTooltip('Jump to today'), findsOneWidget);

    await tester.tap(find.byTooltip('Jump to today'));
    await tester.pumpAndSettle();
    expect(find.text(formatHeaderDate(today)), findsOneWidget);
    expect(find.byTooltip('Jump to today'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('tapping the title opens a date picker that changes the day', (
    tester,
  ) async {
    await openTimeline(tester);

    await tester.tap(find.text(formatHeaderDate(today)));
    await tester.pumpAndSettle();
    // Pick the 28th of the current month (always a valid, visible day).
    await tester.tap(find.text('28').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final picked = DateTime(today.year, today.month, 28);
    expect(find.text(formatHeaderDate(picked)), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('tapping the very bottom of the grid schedules 11:45 PM, not '
      'the next day', (tester) async {
    await openTimeline(tester);

    await tester.fling(
      find.byType(SingleChildScrollView),
      const Offset(0, -4000),
      2000,
    );
    await tester.pumpAndSettle();

    final grid = tester.getRect(find.byType(TimelineGrid));
    await tester.tapAt(Offset(grid.left + 100, grid.bottom - 6));
    await tester.pumpAndSettle();

    expect(find.text('Schedule for 11:45 PM'), findsOneWidget);

    await disposeApp(tester);
  });
}
