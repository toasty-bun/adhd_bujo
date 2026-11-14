import 'package:drift/drift.dart';

import '../../services/notification_service.dart';
import '../../util/date_format.dart';
import '../daos/collections_dao.dart';
import '../database.dart';
import 'entry_repository.dart';

/// App-facing operations on [Collections], on top of [CollectionsDao].
///
/// Deleting a collection unlinks (rather than deletes) its entries, enforced
/// by the `ON DELETE SET NULL` foreign key on [Entries.collectionId].
class CollectionRepository {
  CollectionRepository(
    AppDatabase db,
    this._entryRepository,
    this._notificationService, {
    DateTime Function()? clock,
  })  : _dao = db.collectionsDao,
        _clock = clock ?? DateTime.now;

  final CollectionsDao _dao;
  final EntryRepository _entryRepository;
  final NotificationService _notificationService;
  final DateTime Function() _clock;

  Future<int> createCollection({
    required String name,
    required int color,
    required CollectionTemplateType templateType,
  }) async {
    final id = await _dao.insertCollection(
      CollectionsCompanion.insert(
        name: name,
        color: color,
        templateType: templateType,
      ),
    );

    if (templateType == CollectionTemplateType.habit) {
      final collection = await _dao.getById(id);
      if (collection != null) await _generateEntryIfDue(collection);
    }

    return id;
  }

  Future<bool> updateCollection(Collection collection) =>
      _dao.updateCollection(collection);

  Future<int> deleteCollection(int id) async {
    await _notificationService.cancelReminder(id);
    return _dao.deleteCollection(id);
  }

  Future<Collection?> getById(int id) => _dao.getById(id);
  Stream<Collection?> watchById(int id) => _dao.watchById(id);
  Stream<List<Collection>> watchAll() => _dao.watchAll();

  /// Generates today's task for every habit collection that hasn't already
  /// had one generated today. Safe to call repeatedly (on launch, on resume,
  /// and at midnight) — collections that are already up to date are skipped.
  ///
  /// Missed days are not back-filled: a habit skipped for a week gets one
  /// task for today, not seven stale ones (the streak view already shows the
  /// gap). Any earlier still-open task for the habit is dropped so unfinished
  /// days don't pile up in the log.
  Future<void> generateDueHabitEntries() async {
    final collections = await _dao.getAll();
    for (final collection in collections) {
      if (collection.templateType == CollectionTemplateType.habit) {
        await _generateEntryIfDue(collection);
      }
    }
  }

  /// Sets (or changes) a collection's daily reminder time. Requests
  /// notification permission first; returns false without changing anything
  /// if permission is denied.
  Future<bool> setReminder(
    int collectionId, {
    required int hour,
    required int minute,
  }) async {
    final granted = await _notificationService.requestPermission();
    if (!granted) return false;

    final collection = await _dao.getById(collectionId);
    if (collection == null) return false;

    final minutesSinceMidnight = hour * 60 + minute;
    await _dao.updateCollection(
      collection.copyWith(
        reminderMinutesSinceMidnight: Value(minutesSinceMidnight),
      ),
    );
    await _notificationService.scheduleDailyReminder(
      id: collectionId,
      title: collection.name,
      body: 'Time for your habit: ${collection.name}',
      hour: hour,
      minute: minute,
    );
    return true;
  }

  Future<void> clearReminder(int collectionId) async {
    final collection = await _dao.getById(collectionId);
    if (collection == null) return;

    await _dao.updateCollection(
      collection.copyWith(
        reminderMinutesSinceMidnight: const Value(null),
      ),
    );
    await _notificationService.cancelReminder(collectionId);
  }

  /// Re-schedules every habit collection's reminder. Safe to call repeatedly
  /// (e.g. on every app launch) — this is also how Windows reminders keep
  /// working day to day, since that platform's plugin doesn't support a
  /// native daily-repeat schedule the way Android/iOS do.
  Future<void> rescheduleAllReminders() async {
    final collections = await _dao.getAll();
    for (final collection in collections) {
      final minutes = collection.reminderMinutesSinceMidnight;
      if (collection.templateType == CollectionTemplateType.habit &&
          minutes != null) {
        await _notificationService.scheduleDailyReminder(
          id: collection.id,
          title: collection.name,
          body: 'Time for your habit: ${collection.name}',
          hour: minutes ~/ 60,
          minute: minutes % 60,
        );
      }
    }
  }

  Future<void> _generateEntryIfDue(Collection collection) async {
    final today = dateOnly(_clock());
    final last = collection.lastGeneratedDate;
    if (last != null && isSameDay(last, today)) return;

    await _entryRepository.dropStaleOpenTasks(
      collectionId: collection.id,
      content: collection.name,
      before: today,
    );

    await _entryRepository.createEntry(
      content: collection.name,
      type: EntryType.task,
      collectionId: collection.id,
    );

    await _dao.updateCollection(
      collection.copyWith(lastGeneratedDate: Value(today)),
    );
  }
}
