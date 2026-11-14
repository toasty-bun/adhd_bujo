import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:adhd_bujo/util/date_format.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

  Future<void> openTomorrowEntry(WidgetTester tester, String content) async {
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
    await tester.tap(find.byTooltip('Next day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(content));
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  Future<Entry> onlyEntry() => db.select(db.entries).getSingle();

  testWidgets('the edit screen shows and can clear a planned day',
      (tester) async {
    await repo.createEntry(
      content: 'Plan ahead',
      type: EntryType.task,
      plannedDate: tomorrow,
    );
    await openTomorrowEntry(tester, 'Plan ahead');

    expect(
      find.text('Planned for ${formatHeaderDate(tomorrow)}'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Remove planned day'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('planDayButton')), findsOneWidget);

    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    expect((await onlyEntry()).plannedDate, isNull);

    await disposeApp(tester);
  });

  testWidgets('removing a scheduled time keeps the entry on its day',
      (tester) async {
    await repo.createEntry(
      content: 'Dentist',
      type: EntryType.event,
      timestamp: tomorrow.add(const Duration(hours: 9)),
      duration: 30,
    );
    await openTomorrowEntry(tester, 'Dentist');

    await tester.tap(find.byTooltip('Remove time'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    final stored = await onlyEntry();
    expect(stored.timestamp, isNull);
    expect(stored.plannedDate, tomorrow);

    await disposeApp(tester);
  });

  testWidgets('saving with a scheduled time does not also store a planned day',
      (tester) async {
    await repo.createEntry(
      content: 'Dentist',
      type: EntryType.event,
      timestamp: tomorrow.add(const Duration(hours: 9)),
      plannedDate: tomorrow,
      duration: 30,
    );
    await openTomorrowEntry(tester, 'Dentist');

    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    final stored = await onlyEntry();
    expect(stored.timestamp, isNotNull);
    expect(stored.plannedDate, isNull);

    await disposeApp(tester);
  });
}
