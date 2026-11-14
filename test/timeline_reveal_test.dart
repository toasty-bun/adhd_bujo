import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/ui/timeline/widgets/timeline_grid.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  final tomorrow = dateOnly(DateTime.now()).add(const Duration(days: 1));
  DateTime at(int hour, [int minute = 0]) =>
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, hour, minute);

  late AppDatabase db;
  late EntryRepository repo;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = EntryRepository(db);
  });

  Future<int> addTask(String content, {DateTime? time}) => repo.createEntry(
    content: content,
    type: EntryType.task,
    timestamp: time,
    duration: time == null ? null : 30,
    plannedDate: time == null ? tomorrow : null,
  );

  /// Opens tomorrow's timeline. Without entries it starts at 7 AM, with some
  /// an hour before the first one.
  Future<void> openTomorrow(WidgetTester tester) async {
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
    await tester.tap(find.byTooltip('Next day'));
    await tester.pumpAndSettle();
  }

  // See test/widget_test.dart for why this is needed.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  bool onScreen(WidgetTester tester, Finder finder) => tester
      .getRect(find.byType(TimelineGrid))
      .contains(tester.getRect(finder).center);

  /// How far the grid is scrolled. Screen positions can't be compared
  /// across a change that also resizes the grid (scheduling a task removes
  /// the "Not scheduled" panel above it), so read the offset itself.
  double scrollOffset(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byType(TimelineGrid),
          matching: find.byType(Scrollable),
        ),
      )
      .position
      .pixels;

  testWidgets('scheduling a task off screen scrolls to it', (tester) async {
    final id = await addTask('Late task');
    await openTomorrow(tester);

    await repo.scheduleAt(id, at(20));
    await tester.pumpAndSettle();

    expect(find.text('Late task'), findsOneWidget);
    expect(onScreen(tester, find.text('Late task')), isTrue);

    await disposeApp(tester);
  });

  testWidgets('scheduling something already on screen does not scroll', (
    tester,
  ) async {
    final id = await addTask('Morning task');
    await openTomorrow(tester);
    final before = scrollOffset(tester);

    await repo.scheduleAt(id, at(10));
    await tester.pumpAndSettle();

    expect(onScreen(tester, find.text('Morning task')), isTrue);
    expect(scrollOffset(tester), before);

    await disposeApp(tester);
  });

  testWidgets('moving an entry to an off-screen time scrolls to it', (
    tester,
  ) async {
    final id = await addTask('Movable', time: at(9));
    await openTomorrow(tester);
    expect(onScreen(tester, find.text('Movable')), isTrue);

    final entry = (await repo.getById(id))!;
    await repo.updateEntry(entry.copyWith(timestamp: Value(at(21))));
    await tester.pumpAndSettle();

    expect(onScreen(tester, find.text('Movable')), isTrue);

    await disposeApp(tester);
  });

  testWidgets('changes that leave times alone never scroll', (tester) async {
    await addTask('Early', time: at(9));
    final late = await addTask('Late', time: at(20));
    await openTomorrow(tester);
    final before = scrollOffset(tester);

    // Marking an off-screen entry done changes its status, not its time.
    await repo.updateStatus(late, EntryStatus.done);
    await tester.pumpAndSettle();

    expect(scrollOffset(tester), before);

    await disposeApp(tester);
  });

  testWidgets('several entries changing at once do not scroll', (tester) async {
    await addTask('Early', time: at(9));
    await openTomorrow(tester);
    final before = scrollOffset(tester);

    // As in a restore: more than one new entry in a single update.
    await db.transaction(() async {
      await addTask('Evening one', time: at(19));
      await addTask('Evening two', time: at(21));
    });
    await tester.pumpAndSettle();

    expect(scrollOffset(tester), before);

    await disposeApp(tester);
  });

  testWidgets('opening a day never scrolls to a "change"', (tester) async {
    await addTask('Afternoon', time: at(15));
    await addTask('Evening', time: at(21));
    await openTomorrow(tester);

    // It opens at the first entry (an hour above 3 PM), not at the last.
    expect(onScreen(tester, find.text('Afternoon')), isTrue);
    expect(onScreen(tester, find.text('Evening')), isFalse);

    await disposeApp(tester);
  });
}
