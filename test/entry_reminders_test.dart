import 'dart:async';

import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/providers/settings_providers.dart';
import 'package:adhd_bujo/services/entry_reminders.dart';
import 'package:adhd_bujo/services/reminder_schedule.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';
import 'fakes/in_memory_key_value_store.dart';

final _now = DateTime(2026, 12, 21, 12, 0);

Entry entry(
  int id, {
  DateTime? at,
  EntryStatus status = EntryStatus.open,
  String? content,
}) => Entry(
  id: id,
  content: content ?? 'Entry $id',
  type: EntryType.event,
  timestamp: at,
  status: status,
  createdAt: DateTime(2026, 12, 21, 8),
);

/// Wraps a fake so one scheduling call can be made to fail.
class _FlakyNotifications extends FakeNotificationService {
  var failNext = false;

  @override
  Future<void> scheduleReminderAt({
    required int id,
    required String title,
    required String body,
    required DateTime at,
  }) async {
    if (failNext) {
      failNext = false;
      throw StateError('the plugin fell over');
    }
    await super.scheduleReminderAt(id: id, title: title, body: body, at: at);
  }
}

void main() {
  const tenMinutes = EntryReminderSettings();

  group('planEntryReminders', () {
    test('plans open entries with a future time, ahead by the lead', () {
      final planned = planEntryReminders(
        [entry(1, at: DateTime(2026, 12, 21, 15, 0), content: 'Dentist')],
        tenMinutes,
        _now,
      );

      expect(planned.keys, [1]);
      expect(planned[1]!.at, DateTime(2026, 12, 21, 14, 50));
      expect(planned[1]!.title, 'Dentist');
      expect(planned[1]!.body, 'In 10 min \u00b7 3:00 PM');
    });

    test('the lead can be none, at the time, or an hour', () {
      final at = DateTime(2026, 12, 21, 15);
      List<DateTime> firing(int lead) => planEntryReminders(
        [entry(1, at: at)],
        EntryReminderSettings(leadMinutes: lead),
        _now,
      ).values.map((p) => p.at).toList();

      expect(firing(0), [at]);
      expect(firing(60), [DateTime(2026, 12, 21, 14)]);
      expect(
        planEntryReminders(
          [entry(1, at: at)],
          const EntryReminderSettings(leadMinutes: 0),
          _now,
        )[1]!.body,
        'Now \u00b7 3:00 PM',
      );
    });

    test('entries that are over or untimed get nothing', () {
      final later = DateTime(2026, 12, 21, 15);
      final planned = planEntryReminders(
        [
          entry(1), // no time
          entry(2, at: later, status: EntryStatus.done),
          entry(3, at: later, status: EntryStatus.dropped),
          entry(4, at: later, status: EntryStatus.migrated),
          entry(5, at: later),
        ],
        tenMinutes,
        _now,
      );

      expect(planned.keys, [5]);
    });

    test('a moment that has passed is skipped, not fired at once', () {
      final planned = planEntryReminders(
        [
          entry(1, at: DateTime(2026, 12, 21, 12, 5)), // fire time 11:55
          entry(2, at: DateTime(2026, 12, 21, 12, 10)), // fire time == now
          entry(3, at: DateTime(2026, 12, 21, 12, 11)), // 12:01, still ahead
          entry(4, at: DateTime(2026, 12, 20, 9)), // yesterday
        ],
        tenMinutes,
        _now,
      );

      expect(planned.keys, [3]);
    });

    test('switched off plans nothing', () {
      expect(
        planEntryReminders(
          [entry(1, at: DateTime(2026, 12, 21, 15))],
          const EntryReminderSettings(enabled: false),
          _now,
        ),
        isEmpty,
      );
    });
  });

  test('describeLead reads naturally', () {
    expect(describeLead(0), 'Now');
    expect(describeLead(5), 'In 5 min');
    expect(describeLead(60), 'In 1 hour');
    expect(describeLead(90), 'In 1 hour 30 min');
    expect(describeLead(120), 'In 2 hours');
  });

  test('entry notification ids never collide with habit reminder ids', () {
    for (var collection = 1; collection <= 5000; collection += 499) {
      for (var day = 0; day < windowsReminderDaysAhead; day++) {
        expect(
          windowsReminderId(collection, day),
          lessThan(entryReminderIdBase),
        );
      }
    }
    expect(entryReminderId(1), greaterThan(windowsReminderId(5000, 29)));
    expect(entryReminderId(1000000), lessThan(2147483647));
  });

  group('EntryReminderSync', () {
    late StreamController<List<Entry>> feed;
    late FakeNotificationService notifications;
    late EntryReminderSettings settings;
    late bool permissionAsked;
    late EntryReminderSync sync;

    EntryReminderSync build(FakeNotificationService n) => EntryReminderSync(
      entries: () => feed.stream,
      notifications: n,
      readSettings: () async => settings,
      wasPermissionAsked: () async => permissionAsked,
      markPermissionAsked: () async => permissionAsked = true,
      clock: () => _now,
    );

    setUp(() {
      feed = StreamController<List<Entry>>();
      notifications = FakeNotificationService();
      settings = tenMinutes;
      permissionAsked = false;
      sync = build(notifications);
    });

    tearDown(() async {
      await sync.stop();
      // Never listened to (some tests don't start the sync), a controller's
      // close() would wait forever, so don't wait for it.
      unawaited(feed.close());
    });

    /// Delivers a list and waits for the sync to finish with it.
    Future<void> emit(List<Entry> entries) async {
      feed.add(entries);
      await Future<void>.delayed(Duration.zero);
      await sync.resync();
    }

    final three = DateTime(2026, 12, 21, 15);
    final four = DateTime(2026, 12, 21, 16);

    test('schedules the first list without asking for permission', () async {
      sync.start();
      await emit([entry(1, at: three)]);

      expect(notifications.oneTime.keys, [entryReminderId(1)]);
      expect(
        notifications.oneTime[entryReminderId(1)]!.at,
        DateTime(2026, 12, 21, 14, 50),
      );
      expect(notifications.permissionRequests, 0);
    });

    test('asks once, when something with a time is first added', () async {
      sync.start();
      await emit([]);
      await emit([entry(1, at: three)]);
      await emit([entry(1, at: three), entry(2, at: four)]);

      expect(notifications.permissionRequests, 1);
      expect(permissionAsked, isTrue);
      expect(notifications.oneTime, hasLength(2));
    });

    test('does not ask again once asked in an earlier run', () async {
      permissionAsked = true;
      sync.start();
      await emit([]);
      await emit([entry(1, at: three)]);

      expect(notifications.permissionRequests, 0);
      expect(notifications.oneTime, hasLength(1));
    });

    test('only what changed is scheduled again', () async {
      sync.start();
      await emit([entry(1, at: three), entry(2, at: four)]);
      expect(notifications.oneTimeScheduleCalls, 2);

      await emit([entry(1, at: three), entry(2, at: four)]); // nothing new
      expect(notifications.oneTimeScheduleCalls, 2);

      await emit([
        entry(1, at: three),
        entry(2, at: DateTime(2026, 12, 21, 17)),
      ]);
      expect(notifications.oneTimeScheduleCalls, 3);
      expect(
        notifications.oneTime[entryReminderId(2)]!.at,
        DateTime(2026, 12, 21, 16, 50),
      );
    });

    test(
      'completing, dropping, deleting or untiming an entry cancels it',
      () async {
        sync.start();
        await emit([
          entry(1, at: three),
          entry(2, at: three),
          entry(3, at: three),
          entry(4, at: three),
        ]);
        expect(notifications.oneTime, hasLength(4));

        await emit([
          entry(1, at: three, status: EntryStatus.done), // done
          entry(2, at: three, status: EntryStatus.dropped), // dropped
          // 3 is gone: deleted
          entry(4), // no longer has a time
        ]);

        expect(notifications.oneTime, isEmpty);
        expect(
          notifications.cancelledExact,
          containsAll([
            for (final i in [1, 2, 3, 4]) entryReminderId(i),
          ]),
        );
      },
    );

    test('changing how early re-plans everything', () async {
      sync.start();
      await emit([entry(1, at: three)]);

      settings = const EntryReminderSettings(leadMinutes: 30);
      await sync.resync();

      expect(
        notifications.oneTime[entryReminderId(1)]!.at,
        DateTime(2026, 12, 21, 14, 30),
      );
      expect(
        notifications.oneTime[entryReminderId(1)]!.body,
        startsWith('In 30 min'),
      );
    });

    test(
      'switching off cancels all, and switching on brings them back',
      () async {
        sync.start();
        await emit([entry(1, at: three), entry(2, at: four)]);

        settings = const EntryReminderSettings(enabled: false);
        await sync.resync();
        expect(notifications.oneTime, isEmpty);

        settings = tenMinutes;
        await sync.resync();
        expect(notifications.oneTime, hasLength(2));
      },
    );

    test('a restart clears what an earlier run left for entries that no '
        'longer qualify', () async {
      sync.start();
      await emit([
        entry(1, at: three, status: EntryStatus.done), // finished while closed
        entry(2, at: three),
        entry(3), // never had a time
      ]);

      expect(notifications.cancelledExact, [entryReminderId(1)]);
      expect(notifications.oneTime.keys, [entryReminderId(2)]);
    });

    test(
      'with reminders off at startup, stale ones are still cleared',
      () async {
        settings = const EntryReminderSettings(enabled: false);
        sync.start();
        await emit([entry(1, at: three), entry(2, at: four)]);

        expect(notifications.oneTime, isEmpty);
        expect(
          notifications.cancelledExact,
          containsAll([entryReminderId(1), entryReminderId(2)]),
        );
      },
    );

    test(
      'a failure leaves the entry to be retried, and does not stop others',
      () async {
        final flaky = _FlakyNotifications();
        await sync.stop();
        sync = build(flaky)..start();

        // The first scheduling call fails; nothing is scheduled yet.
        flaky.failNext = true;
        feed.add([entry(1, at: three)]);
        await Future<void>.delayed(Duration.zero);
        expect(flaky.oneTime, isEmpty);

        // The next change goes through, and picks up the one that failed too.
        await emit([entry(1, at: three), entry(2, at: four)]);
        expect(
          flaky.oneTime.keys,
          unorderedEquals([entryReminderId(1), entryReminderId(2)]),
        );
      },
    );

    test('resync with nothing loaded is harmless', () async {
      await sync.resync();

      expect(notifications.oneTime, isEmpty);
    });

    test('once stopped, it ignores further changes', () async {
      sync.start();
      await emit([entry(1, at: three)]);
      await sync.stop();

      feed.add([entry(1, at: three), entry(2, at: four)]);
      await Future<void>.delayed(Duration.zero);

      expect(notifications.oneTime.keys, [entryReminderId(1)]);
    });
  });

  group('the Reminders sheet', () {
    final today = dateOnly(DateTime.now());
    final tomorrowNine = DateTime(today.year, today.month, today.day + 1, 9);

    late AppDatabase db;
    late EntryRepository repo;
    late FakeNotificationService notifications;
    late InMemoryKeyValueStore store;

    setUpAll(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    });

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = EntryRepository(db);
      notifications = FakeNotificationService();
      store = InMemoryKeyValueStore()..values[onboardingSeenKey] = true;
    });

    tearDown(
      () => db.close().timeout(const Duration(seconds: 2), onTimeout: () {}),
    );

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      await tester.pumpAndSettle();
    }

    /// The app on the Timeline tab with reminder sync running, as in main().
    Future<void> openTimeline(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            notificationServiceProvider.overrideWithValue(notifications),
            settingsStoreProvider.overrideWithValue(store),
          ],
          child: const BujoApp(),
        ),
      );
      ProviderScope.containerOf(
        tester.element(find.byType(BujoApp)),
      ).read(entryReminderSyncProvider).start();
      await settle(tester);
      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();
    }

    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Reminders'));
      await tester.pumpAndSettle();
    }

    // See test/widget_test.dart for why this is needed.
    Future<void> disposeApp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }

    testWidgets('starts on, ten minutes before, and schedules accordingly', (
      tester,
    ) async {
      final id = await repo.createEntry(
        content: 'Dentist',
        type: EntryType.event,
        timestamp: tomorrowNine,
      );
      await openTimeline(tester);

      expect(find.byIcon(Icons.notifications_active_outlined), findsOneWidget);
      await openSheet(tester);

      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const Key('entryRemindersSwitch')),
            )
            .value,
        isTrue,
      );
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('entryReminderLead_10')))
            .selected,
        isTrue,
      );
      expect(
        notifications.oneTime[entryReminderId(id)]!.at,
        tomorrowNine.subtract(const Duration(minutes: 10)),
      );

      await disposeApp(tester);
    });

    testWidgets('choosing another lead saves it and reschedules', (
      tester,
    ) async {
      final id = await repo.createEntry(
        content: 'Dentist',
        type: EntryType.event,
        timestamp: tomorrowNine,
      );
      await openTimeline(tester);
      await openSheet(tester);

      await tester.tap(find.text('30 min before'));
      await settle(tester);

      expect(store.ints[entryReminderLeadKey], 30);
      expect(
        notifications.oneTime[entryReminderId(id)]!.at,
        tomorrowNine.subtract(const Duration(minutes: 30)),
      );

      await disposeApp(tester);
    });

    testWidgets('switching off cancels reminders and changes the bell', (
      tester,
    ) async {
      await repo.createEntry(
        content: 'Dentist',
        type: EntryType.event,
        timestamp: tomorrowNine,
      );
      await openTimeline(tester);
      expect(notifications.oneTime, hasLength(1));
      await openSheet(tester);

      await tester.tap(find.byKey(const Key('entryRemindersSwitch')));
      await settle(tester);

      expect(store.values[entryRemindersEnabledKey], isFalse);
      expect(notifications.oneTime, isEmpty);
      // The lead choices are inert while it's off.
      await tester.tap(find.text('30 min before'));
      await settle(tester);
      expect(store.ints[entryReminderLeadKey], isNull);

      await tester.tapAt(const Offset(5, 5)); // close the sheet
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.notifications_off_outlined), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('turning it back on asks for permission and says if it is '
        'blocked', (tester) async {
      store.values[entryRemindersEnabledKey] = false;
      notifications.permissionGranted = false;
      await openTimeline(tester);
      await openSheet(tester);

      await tester.tap(find.byKey(const Key('entryRemindersSwitch')));
      await settle(tester);

      expect(notifications.permissionRequests, 1);
      expect(
        find.textContaining('Notifications are turned off'),
        findsOneWidget,
      );
      expect(store.values[entryRemindersEnabledKey], isTrue);

      await disposeApp(tester);
    });

    testWidgets('adding a timed entry in the app schedules it', (tester) async {
      await openTimeline(tester);
      expect(notifications.oneTime, isEmpty);

      final id = await repo.createEntry(
        content: 'Call mum',
        type: EntryType.task,
        timestamp: tomorrowNine,
      );
      await settle(tester);

      expect(notifications.oneTime.keys, [entryReminderId(id)]);
      expect(notifications.oneTime[entryReminderId(id)]!.title, 'Call mum');
      // The first thing added with a time is the moment to ask.
      expect(notifications.permissionRequests, 1);

      await disposeApp(tester);
    });

    testWidgets('marking it done cancels the reminder', (tester) async {
      final id = await repo.createEntry(
        content: 'Dentist',
        type: EntryType.event,
        timestamp: tomorrowNine,
      );
      await openTimeline(tester);
      expect(notifications.oneTime, hasLength(1));

      await repo.updateStatus(id, EntryStatus.done);
      await settle(tester);

      expect(notifications.oneTime, isEmpty);

      await disposeApp(tester);
    });
  });
}
