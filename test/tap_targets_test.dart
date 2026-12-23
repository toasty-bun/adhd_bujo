import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seseragi/data/database.dart';
import 'package:seseragi/data/repositories/entry_repository.dart';
import 'package:seseragi/providers/database_provider.dart';
import 'package:seseragi/providers/notification_providers.dart';
import 'package:seseragi/ui/app.dart';
import 'package:seseragi/ui/collections/widgets/collection_palette.dart';
import 'package:seseragi/util/date_format.dart';

import 'fakes/fake_notification_service.dart';

/// Android asks for touch targets of at least 48 x 48 dp.
const _min = 48.0;

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('the collection color swatches are full-size touch targets', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CollectionColorPicker(
            selected: collectionPalette.first,
            onChanged: (_) {},
          ),
        ),
      ),
    );

    for (final color in collectionPalette) {
      final size = tester.getSize(
        find.byKey(Key('paletteColor_${color.toARGB32()}')),
      );
      expect(size.width, greaterThanOrEqualTo(_min));
      expect(size.height, greaterThanOrEqualTo(_min));
    }
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('a tap on the edge of a swatch still picks it', (tester) async {
    Color? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CollectionColorPicker(
            selected: collectionPalette.first,
            onChanged: (c) => picked = c,
          ),
        ),
      ),
    );

    final key = Key('paletteColor_${collectionPalette[2].toARGB32()}');
    // 20 dp from the centre is outside the 32 dp circle but inside the target.
    await tester.tapAt(tester.getCenter(find.byKey(key)) + const Offset(20, 0));
    expect(picked, collectionPalette[2]);
  });

  testWidgets('the Not scheduled rows and their clock buttons are 48 dp tall', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await EntryRepository(db).createEntry(
      content: 'Call mum',
      type: EntryType.task,
      plannedDate: dateOnly(DateTime.now()).add(const Duration(days: 1)),
    );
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

    final row = find.byKey(const Key('unscheduledTask_1'));
    expect(tester.getSize(row).height, greaterThanOrEqualTo(_min));
    final clock = find.byKey(const Key('scheduleTask_1'));
    expect(tester.getSize(clock).width, greaterThanOrEqualTo(_min));
    expect(tester.getSize(clock).height, greaterThanOrEqualTo(_min));

    // See test/widget_test.dart for why this is needed.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    await db.close();
  });
}
