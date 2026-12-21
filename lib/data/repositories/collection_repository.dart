import 'package:drift/drift.dart';

import '../../services/notification_service.dart';
import '../../util/date_format.dart';
import '../../util/habit_days.dart';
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
  }) : _db = db,
       _dao = db.collectionsDao,
       _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final CollectionsDao _dao;
  final EntryRepository _entryRepository;
  final NotificationService _notificationService;
  final DateTime Function() _clock;

  Future<int> createCollection({
    required String name,
    required int color,
    required CollectionTemplateType templateType,
    Set<int>? habitWeekdays,
  }) async {
    final id = await _dao.insertCollection(
      CollectionsCompanion.insert(
        name: name,
        color: color,
        templateType: templateType,
        habitWeekdays: Value(
          templateType == CollectionTemplateType.habit
              ? weekdaysToMask(habitWeekdays)
              : null,
        ),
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

  /// Changes a collection's name, color and kind in one go.
  ///
  /// - **Renaming a habit** also renames its open daily tasks, so they stay
  ///   the habit's (a habit's task is matched to it by name), and moves its
  ///   reminder's title. Done tasks keep the name they had: that's history.
  /// - **Habit to custom** stops the daily tasks and removes the reminder and
  ///   the days. Existing entries stay as ordinary entries.
  /// - **Custom to habit** starts it: today's task appears if it runs today.
  ///
  /// [habitWeekdays] (1 = Monday) only matters if the result is a habit. A
  /// blank [name] changes nothing.
  Future<void> editCollection(
    int id, {
    required String name,
    required int color,
    required CollectionTemplateType templateType,
    Set<int>? habitWeekdays,
  }) async {
    final newName = name.trim();
    final before = await _dao.getById(id);
    if (before == null || newName.isEmpty) return;

    final wasHabit = before.templateType == CollectionTemplateType.habit;
    final isHabit = templateType == CollectionTemplateType.habit;

    final updated = before.copyWith(
      name: newName,
      color: color,
      templateType: templateType,
      habitWeekdays: Value(isHabit ? weekdaysToMask(habitWeekdays) : null),
      reminderMinutesSinceMidnight: isHabit
          ? Value(before.reminderMinutesSinceMidnight)
          : const Value(null),
    );

    await _db.transaction(() async {
      await _dao.updateCollection(updated);
      if (wasHabit && isHabit && newName != before.name) {
        await _entryRepository.renameOpenTasks(
          collectionId: id,
          from: before.name,
          to: newName,
        );
      }
    });

    if (!isHabit) {
      await _notificationService.cancelReminder(id);
    } else {
      await _generateEntryIfDue(updated);
      await _scheduleReminderFor(updated);
    }
  }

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

  /// Changes which days a habit runs on ([days] uses 1 = Monday; an empty set
  /// or all seven means every day). Today's task appears if today is now one of
  /// them, and the reminder, if there is one, follows the new days.
  Future<void> setHabitWeekdays(int collectionId, Set<int> days) async {
    final collection = await _dao.getById(collectionId);
    if (collection == null) return;

    final updated = collection.copyWith(
      habitWeekdays: Value(weekdaysToMask(days)),
    );
    await _dao.updateCollection(updated);
    await _generateEntryIfDue(updated);
    await _scheduleReminderFor(updated);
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
    await _scheduleReminderFor(
      collection.copyWith(
        reminderMinutesSinceMidnight: Value(minutesSinceMidnight),
      ),
    );
    return true;
  }

  Future<void> clearReminder(int collectionId) async {
    final collection = await _dao.getById(collectionId);
    if (collection == null) return;

    await _dao.updateCollection(
      collection.copyWith(reminderMinutesSinceMidnight: const Value(null)),
    );
    await _notificationService.cancelReminder(collectionId);
  }

  /// Re-schedules every habit collection's reminder. Safe to call repeatedly
  /// (on launch, on resume, at midnight). On Windows, which can't repeat a
  /// notification natively, this is what keeps a rolling window of upcoming
  /// days queued.
  Future<void> rescheduleAllReminders() async {
    final collections = await _dao.getAll();
    for (final collection in collections) {
      if (collection.templateType == CollectionTemplateType.habit) {
        await _scheduleReminderFor(collection);
      }
    }
  }

  /// Schedules [collection]'s reminder on the days it runs, if it has one.
  Future<void> _scheduleReminderFor(Collection collection) async {
    final minutes = collection.reminderMinutesSinceMidnight;
    if (minutes == null) return;

    await _notificationService.scheduleDailyReminder(
      id: collection.id,
      title: collection.name,
      body: 'Time for your habit: ${collection.name}',
      hour: minutes ~/ 60,
      minute: minutes % 60,
      weekdays: collection.habitWeekdays == null
          ? null
          : maskToWeekdays(collection.habitWeekdays),
    );
  }

  Future<void> _generateEntryIfDue(Collection collection) async {
    final now = _clock();
    final today = dateOnly(now);

    // Whatever was left open from an earlier day is stale, whether or not the
    // habit runs today.
    await _entryRepository.dropStaleOpenTasks(
      collectionId: collection.id,
      content: collection.name,
      before: today,
    );

    if (!habitRunsOn(collection.habitWeekdays, today.weekday)) return;

    final last = collection.lastGeneratedDate;
    if (last != null && isSameDay(last, today)) return;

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
