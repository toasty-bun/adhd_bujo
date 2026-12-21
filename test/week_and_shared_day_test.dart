import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/providers/selected_day_provider.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/ui/edit_entry/edit_entry_screen.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  group('the shared selected day', () {
    test('picking today means following today', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(selectedDayProvider.notifier);

      notifier.select(DateTime.now());
      expect(container.read(selectedDayProvider), isNull);

      final now = DateTime.now();
      // Midday, three days on, so the time of day can't change the date.
      notifier.select(DateTime(now.year, now.month, now.day + 3, 12, 30));
      final picked = container.read(selectedDayProvider)!;
      expect(picked, DateTime(now.year, now.month, now.day + 3));

      notifier.jumpToToday();
      expect(container.read(selectedDayProvider), isNull);
    });

    test('the effective day follows today unless one was chosen', () {
      final now = DateTime(2026, 12, 21, 15);

      expect(effectiveDay(null, now: now), DateTime(2026, 12, 21));
      expect(
        effectiveDay(DateTime(2026, 12, 25), now: now),
        DateTime(2026, 12, 25),
      );
    });
  });

  group('formatDayRange', () {
    final today = DateTime(2026, 12, 21);

    test('within one month', () {
      expect(
        formatDayRange(
          DateTime(2026, 12, 14),
          DateTime(2026, 12, 20),
          today: today,
        ),
        'Dec 14 \u2013 20',
      );
    });

    test('across months', () {
      expect(
        formatDayRange(
          DateTime(2026, 11, 28),
          DateTime(2026, 12, 4),
          today: today,
        ),
        'Nov 28 \u2013 Dec 4',
      );
    });

    test('across a year end, the year is shown', () {
      expect(
        formatDayRange(
          DateTime(2026, 12, 28),
          DateTime(2027, 1, 3),
          today: today,
        ),
        'Dec 28 \u2013 Jan 3, 2027',
      );
    });

    test('a range in another year shows the year', () {
      expect(
        formatDayRange(
          DateTime(2027, 2, 1),
          DateTime(2027, 2, 7),
          today: today,
        ),
        'Feb 1 \u2013 7, 2027',
      );
    });
  });

  group('in the app', () {
    final today = dateOnly(DateTime.now());
    DateTime inDays(int n) => DateTime(today.year, today.month, today.day + n);

    late AppDatabase db;
    late EntryRepository repo;

    setUpAll(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    });

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = EntryRepository(db);
    });

    tearDown(
      () => db.close().timeout(const Duration(seconds: 2), onTimeout: () {}),
    );

    /// [tall] gives the test a phone-sized-in-both-directions screen, so a
    /// lazily built list has all of its days on screen.
    Future<void> pumpApp(WidgetTester tester, {bool tall = false}) async {
      if (tall) {
        tester.view.physicalSize = const Size(800, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
      }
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
    }

    // See test/widget_test.dart for why this is needed.
    Future<void> disposeApp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }

    Future<void> goTo(WidgetTester tester, String tab) async {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
    }

    Future<void> tapTooltip(WidgetTester tester, String tooltip) async {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pumpAndSettle();
    }

    Future<int> plan(String content, int dayOffset, {int? hour}) =>
        repo.createEntry(
          content: content,
          type: EntryType.task,
          plannedDate: hour == null ? inDays(dayOffset) : null,
          timestamp: hour == null
              ? null
              : inDays(dayOffset).add(Duration(hours: hour)),
        );

    Finder section(DateTime d) =>
        find.byKey(Key('weekDay_${d.year}-${d.month}-${d.day}'));

    double top(WidgetTester tester, String text) =>
        tester.getTopLeft(find.text(text)).dy;

    group('one day across Today and Timeline', () {
      testWidgets('moving on Today moves Timeline too, and back', (
        tester,
      ) async {
        await pumpApp(tester);

        await tapTooltip(tester, 'Next day');
        await tapTooltip(tester, 'Next day');
        expect(find.text(formatHeaderDate(inDays(2))), findsOneWidget);

        await goTo(tester, 'Timeline');
        expect(find.text(formatHeaderDate(inDays(2))), findsOneWidget);

        await tapTooltip(tester, 'Previous day');
        await goTo(tester, 'Today');
        expect(find.text(formatHeaderDate(inDays(1))), findsOneWidget);

        await disposeApp(tester);
      });

      testWidgets('jumping to today on one resets both', (tester) async {
        await pumpApp(tester);
        await tapTooltip(tester, 'Next day');
        await goTo(tester, 'Timeline');

        await tapTooltip(tester, 'Jump to today');
        expect(find.text(formatHeaderDate(today)), findsOneWidget);

        await goTo(tester, 'Today');
        expect(find.text(formatHeaderDate(today)), findsOneWidget);
        expect(find.byTooltip('Jump to today'), findsNothing);

        await disposeApp(tester);
      });
    });

    group('the Week tab', () {
      testWidgets('shows seven days from today, with their range', (
        tester,
      ) async {
        await pumpApp(tester, tall: true);
        await goTo(tester, 'Week');

        expect(find.text(formatDayRange(today, inDays(6))), findsOneWidget);
        for (var i = 0; i < 7; i++) {
          expect(section(inDays(i)), findsOneWidget, reason: 'day $i');
        }
        expect(section(inDays(7)), findsNothing);
        expect(find.text('  Today'), findsNothing); // label is part of a span
        expect(find.textContaining('Today', findRichText: true), findsWidgets);

        await disposeApp(tester);
      });

      testWidgets('lists each day\'s entries, timed first and in time order', (
        tester,
      ) async {
        await plan('Anytime errand', 1);
        await plan('Afternoon call', 1, hour: 15);
        await plan('Morning run', 1, hour: 7);
        await plan('Today thing', 0);
        await pumpApp(tester, tall: true);
        await goTo(tester, 'Week');

        expect(find.text('Today thing'), findsOneWidget);
        expect(
          top(tester, 'Morning run'),
          lessThan(top(tester, 'Afternoon call')),
        );
        expect(
          top(tester, 'Afternoon call'),
          lessThan(top(tester, 'Anytime errand')),
        );
        expect(find.text('7:00 AM'), findsOneWidget);
        expect(find.text('3:00 PM'), findsOneWidget);

        await disposeApp(tester);
      });

      testWidgets('empty days say so', (tester) async {
        await plan('Only one', 2);
        await pumpApp(tester, tall: true);
        await goTo(tester, 'Week');

        expect(find.text('Nothing planned'), findsNWidgets(6));

        await disposeApp(tester);
      });

      testWidgets('a busy day shows five and counts the rest', (tester) async {
        for (var i = 0; i < 7; i++) {
          await plan('Busy $i', 1);
        }
        await pumpApp(tester, tall: true);
        await goTo(tester, 'Week');

        expect(find.text('+ 2 more'), findsOneWidget);
        expect(find.textContaining('Busy'), findsNWidgets(5));

        await disposeApp(tester);
      });

      testWidgets('tapping a day opens it on Today', (tester) async {
        await plan('Planned for the 3rd', 3);
        await pumpApp(tester, tall: true);
        await goTo(tester, 'Week');

        await tester.tap(find.text(formatHeaderDate(inDays(3))));
        await tester.pumpAndSettle();

        // Now on Today, looking at that day.
        expect(find.byTooltip('Previous day'), findsOneWidget);
        expect(find.text(formatHeaderDate(inDays(3))), findsOneWidget);
        expect(find.text('Planned for the 3rd'), findsOneWidget);

        await disposeApp(tester);
      });

      testWidgets('the chosen day is marked in the week', (tester) async {
        await pumpApp(tester, tall: true);
        await goTo(tester, 'Week');
        await tester.tap(find.text(formatHeaderDate(inDays(2))));
        await tester.pumpAndSettle();
        await goTo(tester, 'Week');

        Color? marker(DateTime d) {
          final box = tester.widget<Container>(
            find
                .descendant(of: section(d), matching: find.byType(Container))
                .first,
          );
          final border = (box.decoration! as BoxDecoration).border! as Border;
          return border.left.color;
        }

        final primary = Theme.of(
          tester.element(section(inDays(2))),
        ).colorScheme.primary;
        expect(marker(inDays(2)), primary);
        expect(marker(inDays(4)), isNot(primary));

        await disposeApp(tester);
      });

      testWidgets('the plus adds to that day without leaving the week', (
        tester,
      ) async {
        await pumpApp(tester, tall: true);
        await goTo(tester, 'Week');

        await tester.tap(
          find.byKey(
            Key(
              'weekAdd_${inDays(2).year}-${inDays(2).month}-${inDays(2).day}',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Add to ${formatHeaderDate(inDays(2))}'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('weekAddField')),
          'Dentist',
        );
        await tester.tap(find.text('Event'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();

        final stored = (await db.select(db.entries).get()).single;
        expect(stored.content, 'Dentist');
        expect(stored.type, EntryType.event);
        expect(stored.plannedDate, inDays(2));
        expect(find.text('Dentist'), findsOneWidget); // listed in the week
        expect(find.text('Nothing planned'), findsNWidgets(6));

        await disposeApp(tester);
      });

      testWidgets('an empty note is not added', (tester) async {
        await pumpApp(tester, tall: true);
        await goTo(tester, 'Week');
        await tester.tap(
          find.byKey(Key('weekAdd_${today.year}-${today.month}-${today.day}')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();

        expect(await db.select(db.entries).get(), isEmpty);

        await disposeApp(tester);
      });

      testWidgets('weeks can be paged, and you can jump back', (tester) async {
        await pumpApp(tester, tall: true);
        await goTo(tester, 'Week');
        expect(find.byTooltip('Jump to this week'), findsNothing);

        await tapTooltip(tester, 'Next week');
        expect(
          find.text(formatDayRange(inDays(7), inDays(13))),
          findsOneWidget,
        );
        expect(section(inDays(7)), findsOneWidget);
        expect(find.byTooltip('Jump to this week'), findsOneWidget);

        await tapTooltip(tester, 'Previous week');
        await tapTooltip(tester, 'Previous week');
        expect(
          find.text(formatDayRange(inDays(-7), inDays(-1))),
          findsOneWidget,
        );

        await tapTooltip(tester, 'Jump to this week');
        expect(find.text(formatDayRange(today, inDays(6))), findsOneWidget);
        expect(find.byTooltip('Jump to this week'), findsNothing);

        await disposeApp(tester);
      });

      testWidgets('tapping an entry opens it for editing', (tester) async {
        await plan('Call mum', 1);
        await pumpApp(tester, tall: true);
        await goTo(tester, 'Week');

        await tester.tap(find.text('Call mum'));
        await tester.pumpAndSettle();

        expect(find.byType(EditEntryScreen), findsOneWidget);

        await disposeApp(tester);
      });

      testWidgets('there are four tabs', (tester) async {
        await pumpApp(tester, tall: true);

        expect(find.byType(NavigationDestination), findsNWidgets(4));
        for (final label in ['Today', 'Timeline', 'Week', 'Collections']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }

        await disposeApp(tester);
      });
    });
  });
}
