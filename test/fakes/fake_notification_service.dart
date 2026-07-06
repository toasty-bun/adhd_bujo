import 'package:adhd_bujo/services/notification_service.dart';

class ScheduledReminder {
  const ScheduledReminder({
    required this.title,
    required this.body,
    required this.hour,
    required this.minute,
  });

  final String title;
  final String body;
  final int hour;
  final int minute;
}

/// In-memory [NotificationService] double for tests — no platform channels
/// involved, so it works in both repository and widget tests.
class FakeNotificationService implements NotificationService {
  bool permissionGranted = true;
  bool initializeCalled = false;
  final Map<int, ScheduledReminder> scheduled = {};
  final List<int> cancelled = [];

  @override
  Future<void> initialize() async {
    initializeCalled = true;
  }

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<void> scheduleDailyReminder({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
  }) async {
    scheduled[id] = ScheduledReminder(
      title: title,
      body: body,
      hour: hour,
      minute: minute,
    );
  }

  @override
  Future<void> cancelReminder(int id) async {
    scheduled.remove(id);
    cancelled.add(id);
  }
}
