import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/providers/settings_providers.dart';
import 'package:adhd_bujo/services/key_value_store.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/ui/onboarding/walkthrough_screen.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';
import 'fakes/in_memory_key_value_store.dart';

class _BrokenStore implements KeyValueStore {
  @override
  Future<bool?> getBool(String key) async => throw StateError('disk on fire');

  @override
  Future<void> setBool(String key, bool value) async =>
      throw StateError('disk on fire');

  @override
  Future<int?> getInt(String key) async => throw StateError('disk on fire');

  @override
  Future<void> setInt(String key, int value) async =>
      throw StateError('disk on fire');
}

const _firstTitle = 'Write it down, move on';
const _lastTitle = 'It stays on your device';

void main() {
  late AppDatabase db;
  late InMemoryKeyValueStore store;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = InMemoryKeyValueStore();
  });

  tearDown(() => db.close());

  group('settings helpers', () {
    test('the walkthrough is unseen until marked', () async {
      expect(await readOnboardingSeen(store), isFalse);

      await markOnboardingSeen(store);

      expect(await readOnboardingSeen(store), isTrue);
      expect(store.values[onboardingSeenKey], isTrue);
    });

    test('a store that cannot be read counts as seen, never nags', () async {
      expect(await readOnboardingSeen(_BrokenStore()), isTrue);
    });

    test('failing to save is swallowed', () async {
      await markOnboardingSeen(_BrokenStore()); // does not throw
    });
  });

  /// The first-run check reads the database outside any widget, so no frame
  /// is scheduled to drive it. Advance the fake clock (for drift's timers) and
  /// give the real event loop a moment, a few times, before settling.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    await tester.pumpAndSettle();
  }

  // See test/widget_test.dart for why this is needed.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  group('WalkthroughScreen', () {
    Future<void> openIt(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => WalkthroughScreen.show(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('starts on the first page with Next and Skip', (tester) async {
      await openIt(tester);

      expect(find.text(_firstTitle), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.byKey(const Key('walkthroughSkip')), findsOneWidget);
    });

    testWidgets('Next walks through every page and ends with Get started', (
      tester,
    ) async {
      await openIt(tester);

      for (final title in [
        'See your day',
        'Let habits come to you',
        _lastTitle,
      ]) {
        await tester.tap(find.byKey(const Key('walkthroughNext')));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
      }

      expect(find.text('Get started'), findsOneWidget);
      expect(find.byKey(const Key('walkthroughSkip')), findsNothing);

      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();

      expect(find.byType(WalkthroughScreen), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('Skip closes it from the first page', (tester) async {
      await openIt(tester);

      await tester.tap(find.byKey(const Key('walkthroughSkip')));
      await tester.pumpAndSettle();

      expect(find.byType(WalkthroughScreen), findsNothing);
    });

    testWidgets('swiping moves between pages', (tester) async {
      await openIt(tester);

      await tester.fling(find.text(_firstTitle), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('See your day'), findsOneWidget);

      await tester.fling(find.text('See your day'), const Offset(400, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text(_firstTitle), findsOneWidget);
    });
  });

  group('first run', () {
    Future<void> launch(WidgetTester tester, {KeyValueStore? settings}) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            notificationServiceProvider.overrideWithValue(
              FakeNotificationService(),
            ),
            settingsStoreProvider.overrideWithValue(settings ?? store),
          ],
          child: const BujoApp(),
        ),
      );
      await settle(tester);
    }

    testWidgets('a new user sees it, and finishing it marks it seen', (
      tester,
    ) async {
      await launch(tester);

      expect(find.byType(WalkthroughScreen), findsOneWidget);
      expect(find.text(_firstTitle), findsOneWidget);

      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const Key('walkthroughNext')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();

      expect(find.byType(WalkthroughScreen), findsNothing);
      expect(find.text('Nothing logged yet'), findsOneWidget);
      expect(store.values[onboardingSeenKey], isTrue);

      await disposeApp(tester);
    });

    testWidgets('skipping also marks it seen, and the next launch is quiet', (
      tester,
    ) async {
      await launch(tester);
      await tester.tap(find.byKey(const Key('walkthroughSkip')));
      await tester.pumpAndSettle();
      expect(store.values[onboardingSeenKey], isTrue);

      await disposeApp(tester);
      await launch(tester); // same store, same (still empty) journal

      expect(find.byType(WalkthroughScreen), findsNothing);
      expect(find.text('Nothing logged yet'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('backing out counts as done', (tester) async {
      await launch(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(WalkthroughScreen), findsNothing);
      expect(store.values[onboardingSeenKey], isTrue);

      await disposeApp(tester);
    });

    testWidgets('someone with entries already is not shown it', (tester) async {
      await EntryRepository(
        db,
      ).createEntry(content: 'Existing task', type: EntryType.task);

      await launch(tester);

      expect(find.byType(WalkthroughScreen), findsNothing);
      expect(find.text('Existing task'), findsOneWidget);
      // Marked, so it never appears later even if they clear their journal.
      expect(store.values[onboardingSeenKey], isTrue);

      await disposeApp(tester);
    });

    testWidgets('someone with only a collection is not shown it', (
      tester,
    ) async {
      final entries = EntryRepository(db);
      final notifications = FakeNotificationService();
      await CollectionRepository(db, entries, notifications).createCollection(
        name: 'Reading list',
        color: 1,
        templateType: CollectionTemplateType.custom,
      );

      await launch(tester);

      expect(find.byType(WalkthroughScreen), findsNothing);
      expect(store.values[onboardingSeenKey], isTrue);

      await disposeApp(tester);
    });

    testWidgets(
      'an already-seen flag keeps it away even for an empty journal',
      (tester) async {
        store.values[onboardingSeenKey] = true;

        await launch(tester);

        expect(find.byType(WalkthroughScreen), findsNothing);

        await disposeApp(tester);
      },
    );

    testWidgets('a settings store that fails never shows it', (tester) async {
      await launch(tester, settings: _BrokenStore());

      expect(find.byType(WalkthroughScreen), findsNothing);
      expect(find.text('Nothing logged yet'), findsOneWidget);

      await disposeApp(tester);
    });
  });

  group('re-opening it', () {
    testWidgets('the help button on Collections shows it again', (
      tester,
    ) async {
      store.values[onboardingSeenKey] = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            notificationServiceProvider.overrideWithValue(
              FakeNotificationService(),
            ),
            settingsStoreProvider.overrideWithValue(store),
          ],
          child: const BujoApp(),
        ),
      );
      await settle(tester);
      await tester.tap(find.text('Collections'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('How it works'));
      await tester.pumpAndSettle();
      expect(find.text(_firstTitle), findsOneWidget);

      await tester.tap(find.byKey(const Key('walkthroughSkip')));
      await tester.pumpAndSettle();

      expect(find.byType(WalkthroughScreen), findsNothing);
      expect(find.text('No collections yet'), findsOneWidget);

      await disposeApp(tester);
    });
  });
}
