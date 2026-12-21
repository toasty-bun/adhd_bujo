import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  final today = dateOnly(DateTime.now());
  final tomorrow = DateTime(today.year, today.month, today.day + 1);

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

  Future<void> pumpApp(WidgetTester tester) async {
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

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<List<Entry>> stored() => db.select(db.entries).get();

  testWidgets('a day or time in the text shows as a chip while typing', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('quickAddPreview')), findsNothing);

    await type(tester, 'Call mum');
    expect(find.byKey(const Key('quickAddPreview')), findsNothing);

    await type(tester, 'Call mum tomorrow 3pm');
    expect(find.byKey(const Key('quickAddPreview')), findsOneWidget);
    expect(find.text('Tomorrow \u00b7 3:00 PM'), findsOneWidget);

    await type(tester, 'Call mum on friday');
    expect(find.text('Friday'), findsOneWidget);

    await type(tester, 'Call mum');
    expect(find.byKey(const Key('quickAddPreview')), findsNothing);

    await disposeApp(tester);
  });

  testWidgets(
    'adding it puts the entry on that day and time, minus the words',
    (tester) async {
      await pumpApp(tester);

      await type(tester, 'Call mum tomorrow at 3pm');
      await submit(tester);

      final entry = (await stored()).single;
      expect(entry.content, 'Call mum');
      expect(
        entry.timestamp,
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 15),
      );
      expect(entry.plannedDate, isNull);

      // It left today, and the field is ready for the next one.
      expect(find.text('Call mum'), findsNothing);
      expect(find.text('Nothing logged yet'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
      expect(find.byKey(const Key('quickAddPreview')), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets('when it goes to another day, a message says so and can undo', (
    tester,
  ) async {
    await pumpApp(tester);

    await type(tester, 'Call mum tomorrow 3pm');
    await submit(tester);

    expect(
      find.text('Added \u201cCall mum\u201d \u00b7 Tomorrow \u00b7 3:00 PM'),
      findsOneWidget,
    );

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(await stored(), isEmpty);

    await disposeApp(tester);
  });

  testWidgets('a day alone plans the entry for that day', (tester) async {
    await pumpApp(tester);

    await type(tester, 'Pay rent on friday');
    await submit(tester);

    final entry = (await stored()).single;
    expect(entry.content, 'Pay rent');
    expect(entry.timestamp, isNull);
    final planned = entry.plannedDate!;
    expect(planned.weekday, DateTime.friday);
    expect(planned.isAfter(today), isTrue);
    expect(planned.difference(today).inDays, inInclusiveRange(1, 7));

    await disposeApp(tester);
  });

  testWidgets('"today" is just today: no planned day, no message', (
    tester,
  ) async {
    await pumpApp(tester);

    await type(tester, 'Pay rent today');
    await submit(tester);

    final entry = (await stored()).single;
    expect(entry.content, 'Pay rent');
    expect(entry.plannedDate, isNull);
    expect(entry.timestamp, isNull);
    expect(find.text('Pay rent'), findsOneWidget);
    expect(find.textContaining('Added'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('the chip\'s cross adds the text exactly as typed', (
    tester,
  ) async {
    await pumpApp(tester);

    await type(tester, 'Call mum tomorrow 3pm');
    await tester.tap(find.byTooltip('Add as typed'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quickAddPreview')), findsNothing);

    // Editing the text further doesn't bring it back...
    await type(tester, 'Call mum tomorrow 3pm please');
    expect(find.byKey(const Key('quickAddPreview')), findsNothing);

    await submit(tester);
    final entry = (await stored()).single;
    expect(entry.content, 'Call mum tomorrow 3pm please');
    expect(entry.timestamp, isNull);
    expect(entry.plannedDate, isNull);

    // ...but the next entry is understood again.
    await type(tester, 'Pay rent tomorrow');
    expect(find.byKey(const Key('quickAddPreview')), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('plain text is added as before', (tester) async {
    await pumpApp(tester);

    await type(tester, 'Buy milk');
    await submit(tester);

    final entry = (await stored()).single;
    expect(entry.content, 'Buy milk');
    expect(entry.timestamp, isNull);
    expect(entry.plannedDate, isNull);
    expect(find.text('Buy milk'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('the entry type chosen with the icon is kept', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Task')); // task -> event
    await tester.pumpAndSettle();

    await type(tester, 'Dentist tomorrow 9am');
    await submit(tester);

    expect((await stored()).single.type, EntryType.event);

    await disposeApp(tester);
  });

  testWidgets('on a future day, a time alone means that day', (tester) async {
    // Two days ahead, so it can be neither "today" nor "tomorrow" by default.
    final inTwoDays = DateTime(today.year, today.month, today.day + 2);
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Next day'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next day'));
    await tester.pumpAndSettle();

    await type(tester, 'Call mum 3pm');
    expect(
      find.text('${formatRelativeDay(inTwoDays)} \u00b7 3:00 PM'),
      findsOneWidget,
    );
    await submit(tester);

    final entry = (await stored()).single;
    expect(
      entry.timestamp,
      DateTime(inTwoDays.year, inTwoDays.month, inTwoDays.day, 15),
    );
    // It stayed on the day being viewed, so it is simply there: no message.
    expect(find.text('Call mum'), findsOneWidget);
    expect(find.textContaining('Added'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('inside a collection it keeps the collection too', (
    tester,
  ) async {
    final notifications = FakeNotificationService();
    final collectionId = await CollectionRepository(db, repo, notifications)
        .createCollection(
          name: 'Health',
          color: 0xFF43A047,
          templateType: CollectionTemplateType.custom,
        );
    await pumpApp(tester);
    await tester.tap(find.text('Collections'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Health'));
    await tester.pumpAndSettle();

    await type(tester, 'Book dentist tomorrow');
    expect(find.text('Tomorrow'), findsOneWidget);
    await submit(tester);

    final entry = (await stored()).single;
    expect(entry.content, 'Book dentist');
    expect(entry.collectionId, collectionId);
    expect(entry.plannedDate, tomorrow);

    await disposeApp(tester);
  });
}
