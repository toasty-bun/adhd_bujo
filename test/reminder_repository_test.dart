import 'package:adhd_bujo/data/database.dart';
import 'package:adhd_bujo/data/repositories/collection_repository.dart';
import 'package:adhd_bujo/data/repositories/entry_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_notification_service.dart';

void main() {
  late AppDatabase db;
  late EntryRepository entries;
  late CollectionRepository collections;
  late FakeNotificationService notifications;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    entries = EntryRepository(db);
    notifications = FakeNotificationService();
    collections = CollectionRepository(db, entries, notifications);
  });

  tearDown(() async {
    await db.close();
  });

  Future<int> createHabit() => collections.createCollection(
        name: 'Drink Water',
        color: 0xFF2196F3,
        templateType: CollectionTemplateType.habit,
      );

  test('setReminder schedules a notification and persists the time',
      () async {
    final id = await createHabit();

    final success = await collections.setReminder(id, hour: 9, minute: 30);

    expect(success, isTrue);
    expect(notifications.scheduled[id]?.hour, 9);
    expect(notifications.scheduled[id]?.minute, 30);

    final collection = await collections.getById(id);
    expect(collection!.reminderMinutesSinceMidnight, 9 * 60 + 30);
  });

  test('setReminder returns false and changes nothing when permission denied',
      () async {
    final id = await createHabit();
    notifications.permissionGranted = false;

    final success = await collections.setReminder(id, hour: 9, minute: 30);

    expect(success, isFalse);
    expect(notifications.scheduled, isEmpty);

    final collection = await collections.getById(id);
    expect(collection!.reminderMinutesSinceMidnight, isNull);
  });

  test('clearReminder cancels the notification and clears the stored time',
      () async {
    final id = await createHabit();
    await collections.setReminder(id, hour: 9, minute: 30);

    await collections.clearReminder(id);

    expect(notifications.scheduled, isEmpty);
    expect(notifications.cancelled, contains(id));

    final collection = await collections.getById(id);
    expect(collection!.reminderMinutesSinceMidnight, isNull);
  });

  test('deleteCollection cancels any reminder for that collection', () async {
    final id = await createHabit();
    await collections.setReminder(id, hour: 9, minute: 30);

    await collections.deleteCollection(id);

    expect(notifications.cancelled, contains(id));
  });

  test('rescheduleAllReminders re-schedules every habit with a saved time',
      () async {
    final id = await createHabit();
    await collections.setReminder(id, hour: 9, minute: 30);
    notifications.scheduled.clear();

    await collections.rescheduleAllReminders();

    expect(notifications.scheduled[id]?.hour, 9);
    expect(notifications.scheduled[id]?.minute, 30);
  });

  test('rescheduleAllReminders skips habits without a saved reminder time',
      () async {
    await createHabit();

    await collections.rescheduleAllReminders();

    expect(notifications.scheduled, isEmpty);
  });
}
