import 'package:adhd_bujo/data/repositories/backup_repository.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:adhd_bujo/ui/app.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('the app is called Seseragi', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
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

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
      'Seseragi',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    await db.close().timeout(const Duration(seconds: 2), onTimeout: () {});
  });

  group('backups across the rename', () {
    late AppDatabase db;
    late BackupRepository backup;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      final notifications = FakeNotificationService();
      final entries = EntryRepository(db);
      backup = BackupRepository(
        db,
        notifications,
        CollectionRepository(db, entries, notifications),
      );
    });

    tearDown(() => db.close());

    test('a backup made under the old name is still read', () {
      const oldFile = '''
{"format":"adhd_bujo_backup","version":1,"collections":[],"entries":[]}''';

      expect(backup.inspect(oldFile).entries, 0);
    });

    test(
      'new backups keep the same marker, so old versions can read them',
      () async {
        expect(
          await backup.exportJson(),
          contains('"format": "adhd_bujo_backup"'),
        );
      },
    );

    test('a file that is not a backup is refused in the app\'s name', () {
      expect(
        () => backup.inspect('{"hello": "world"}'),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This is not a Seseragi backup file.',
          ),
        ),
      );
    });
  });
}
