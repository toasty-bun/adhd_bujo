/// Abstraction over platform notification scheduling, so the rest of the
/// app (and its tests) don't depend on a real plugin/platform channel.
abstract class NotificationService {
  Future<void> initialize();

  /// Requests notification permission from the user. Returns whether it was
  /// granted. Platforms without an explicit runtime permission model (e.g.
  /// Windows) should just return true.
  Future<bool> requestPermission();

  /// Schedules (or reschedules, if [id] was already used) a reminder at
  /// [hour]:[minute] that repeats daily, or only on [weekdays] (1 = Monday)
  /// if given.
  Future<void> scheduleDailyReminder({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    Set<int>? weekdays,
  });

  Future<void> cancelReminder(int id);

  /// Schedules (or reschedules, if [id] was already used) a one-time
  /// notification for [at]. Does nothing if [at] has already passed.
  Future<void> scheduleReminderAt({
    required int id,
    required String title,
    required String body,
    required DateTime at,
  });

  /// Cancels the notification with exactly this [id]. Unlike [cancelReminder],
  /// which clears everything a habit reminder may have queued under it.
  Future<void> cancelExactReminder(int id);
}
