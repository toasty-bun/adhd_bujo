import 'package:adhd_bujo/services/notification_service.dart';

class ScheduledReminder {
  const ScheduledReminder({
    required this.title,
    required this.body,
    required this.hour,
    required this.minute,
    this.weekdays,
  });

  final String title;
  final String body;
  final int hour;
  final int minute;

  /// Null means every day.
  final Set<int>? weekdays;
}

class ScheduledOnce {
  const ScheduledOnce({
    required this.title,
    required this.body,
    required this.at,
  });

  final String title;
  final String body;
  final DateTime at;
}

/// In-memory [NotificationService] double for tests — no platform channels
/// involved, so it works in both repository and widget tests.
class FakeNotificationService implements NotificationService {
  bool permissionGranted = true;
  bool initializeCalled = false;
  final Map<int, ScheduledReminder> scheduled = {};
  final List<int> cancelled = [];

  /// One-time reminders by notification id.
  final Map<int, ScheduledOnce> oneTime = {};
  final List<int> cancelledExact = [];
  int permissionRequests = 0;
  int oneTimeScheduleCalls = 0;

  @override
  Future<void> initialize() async {
    initializeCalled = true;
  }

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionGranted;
  }

  @override
  Future<void> scheduleReminderAt({
    required int id,
    required String title,
    required String body,
    required DateTime at,
  }) async {
    oneTimeScheduleCalls++;
    oneTime[id] = ScheduledOnce(title: title, body: body, at: at);
  }

  @override
  Future<void> cancelExactReminder(int id) async {
    oneTime.remove(id);
    cancelledExact.add(id);
  }

  @override
  Future<void> scheduleDailyReminder({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    Set<int>? weekdays,
  }) async {
    scheduled[id] = ScheduledReminder(
      title: title,
      body: body,
      hour: hour,
      minute: minute,
      weekdays: weekdays,
    );
  }

  @override
  Future<void> cancelReminder(int id) async {
    scheduled.remove(id);
    cancelled.add(id);
  }
}
