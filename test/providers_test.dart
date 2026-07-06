import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/providers/collection_providers.dart';
import 'package:adhd_bujo/providers/database_provider.dart';
import 'package:adhd_bujo/providers/entry_providers.dart';
import 'package:adhd_bujo/providers/notification_providers.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  late ProviderContainer container;

  setUpAll(() {
    // Each test opens its own in-memory AppDatabase; drift's "multiple
    // databases" warning assumes that's always a mistake, which it isn't here.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(
          AppDatabase.forTesting(NativeDatabase.memory()),
        ),
        notificationServiceProvider.overrideWithValue(
          FakeNotificationService(),
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  test('allEntriesProvider reflects entries created through the repository',
      () async {
    final sub = container.listen(allEntriesProvider, (_, _) {});
    addTearDown(sub.close);
    await container.read(allEntriesProvider.future);

    final repo = container.read(entryRepositoryProvider);
    await repo.createEntry(content: 'Buy milk', type: EntryType.task);
    await pumpEventQueue();

    final result = container.read(allEntriesProvider);
    expect(result.value, hasLength(1));
    expect(result.value!.single.content, 'Buy milk');
  });

  test('entriesByStatusProvider only returns matching entries', () async {
    final repo = container.read(entryRepositoryProvider);
    final openId =
        await repo.createEntry(content: 'Open task', type: EntryType.task);
    final doneId =
        await repo.createEntry(content: 'Done task', type: EntryType.task);
    await repo.updateStatus(doneId, EntryStatus.done);

    final sub = container.listen(
      entriesByStatusProvider(EntryStatus.open),
      (_, _) {},
    );
    addTearDown(sub.close);
    final open =
        await container.read(entriesByStatusProvider(EntryStatus.open).future);

    expect(open.map((e) => e.id), [openId]);
    expect(doneId, isNot(openId));
  });

  test('entriesByCollectionProvider tracks entries linked to a collection',
      () async {
    final collectionRepo = container.read(collectionRepositoryProvider);
    final entryRepo = container.read(entryRepositoryProvider);

    final collectionId = await collectionRepo.createCollection(
      name: 'Drink Water',
      color: 0xFF2196F3,
      templateType: CollectionTemplateType.custom,
    );

    final sub = container.listen(
      entriesByCollectionProvider(collectionId),
      (_, _) {},
    );
    addTearDown(sub.close);
    await container.read(entriesByCollectionProvider(collectionId).future);

    await entryRepo.createEntry(
      content: 'Glass #1',
      type: EntryType.task,
      collectionId: collectionId,
    );
    await pumpEventQueue();

    final linked = container.read(entriesByCollectionProvider(collectionId));
    expect(linked.value, hasLength(1));
    expect(linked.value!.single.content, 'Glass #1');
  });

  test('allCollectionsProvider reflects collections created through the repository',
      () async {
    final sub = container.listen(allCollectionsProvider, (_, _) {});
    addTearDown(sub.close);
    await container.read(allCollectionsProvider.future);

    final repo = container.read(collectionRepositoryProvider);
    await repo.createCollection(
      name: 'Drink Water',
      color: 0xFF2196F3,
      templateType: CollectionTemplateType.habit,
    );
    await pumpEventQueue();

    final result = container.read(allCollectionsProvider);
    expect(result.value, hasLength(1));
    expect(result.value!.single.name, 'Drink Water');
  });
}
