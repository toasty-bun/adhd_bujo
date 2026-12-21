import 'dart:async';

import '../data/database.dart';
import '../util/date_format.dart';
import 'notification_service.dart';

/// Notification ids for timed entries start here, far above the ids habit
/// reminders use (a collection id, plus up to a month of million-steps on
/// Windows), so the two never collide.
const entryReminderIdBase = 1000000000;

int entryReminderId(int entryId) => entryReminderIdBase + entryId;

/// How long before a timed entry to be reminded, in minutes. 0 is "at the
/// time".
const entryReminderLeadOptions = [0, 5, 10, 15, 30, 60];

const defaultEntryReminderLeadMinutes = 10;

class EntryReminderSettings {
  const EntryReminderSettings({
    this.enabled = true,
    this.leadMinutes = defaultEntryReminderLeadMinutes,
  });

  final bool enabled;
  final int leadMinutes;
}

/// One notification the app wants scheduled.
class PlannedReminder {
  const PlannedReminder({
    required this.at,
    required this.title,
    required this.body,
  });

  final DateTime at;
  final String title;
  final String body;

  @override
  bool operator ==(Object other) =>
      other is PlannedReminder &&
      other.at == at &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(at, title, body);
}

/// "Now", "In 10 min" or "In 1 hour": how soon the entry is.
String describeLead(int minutes) {
  if (minutes <= 0) return 'Now';
  if (minutes < 60) return 'In $minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  final h = '$hours ${hours == 1 ? 'hour' : 'hours'}';
  return rest == 0 ? 'In $h' : 'In $h $rest min';
}

/// What should be scheduled right now, by entry id.
///
/// Only open entries with a scheduled time qualify (done, dropped and migrated
/// ones are over), and only if the moment to notify hasn't passed: an entry
/// made five minutes before its time, with ten minutes' notice asked for,
/// gets no reminder rather than one that fires at once.
Map<int, PlannedReminder> planEntryReminders(
  List<Entry> entries,
  EntryReminderSettings settings,
  DateTime now,
) {
  if (!settings.enabled) return const {};

  final planned = <int, PlannedReminder>{};
  for (final entry in entries) {
    final time = entry.timestamp;
    if (time == null || entry.status != EntryStatus.open) continue;

    final at = time.subtract(Duration(minutes: settings.leadMinutes));
    if (!at.isAfter(now)) continue;

    planned[entry.id] = PlannedReminder(
      at: at,
      title: entry.content,
      body: '${describeLead(settings.leadMinutes)} \u00b7 ${formatTime(time)}',
    );
  }
  return planned;
}

/// Keeps scheduled notifications in step with the entries: whenever the list
/// changes it schedules what's new or moved and cancels what's gone or over.
///
/// It diffs against what it scheduled itself, so the work per change is small.
/// On the first list of a run it also clears reminders left over from an
/// earlier run for entries that no longer qualify.
class EntryReminderSync {
  EntryReminderSync({
    required this.entries,
    required this.notifications,
    required this.readSettings,
    required this.wasPermissionAsked,
    required this.markPermissionAsked,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Stream<List<Entry>> Function() entries;
  final NotificationService notifications;
  final Future<EntryReminderSettings> Function() readSettings;
  final Future<bool> Function() wasPermissionAsked;
  final Future<void> Function() markPermissionAsked;
  final DateTime Function() _clock;

  StreamSubscription<void>? _subscription;
  List<Entry> _latest = const [];
  var _hasData = false;
  var _isFirstRun = true;
  var _scheduled = <int, PlannedReminder>{};
  Future<void> _queue = Future.value();

  /// Starts following the entries. Safe to call once.
  void start() {
    _subscription ??= entries().listen((list) {
      _latest = list;
      _hasData = true;
      _enqueue();
    });
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
  }

  /// Re-plans from the latest entries, for when a setting changed. Completes
  /// when the work is done.
  Future<void> resync() {
    if (!_hasData) return Future.value();
    return _enqueue();
  }

  /// One change at a time, in order, and one failure never stops the next.
  Future<void> _enqueue() {
    _queue = _queue.then((_) => _apply().catchError((Object _) {}));
    return _queue;
  }

  Future<void> _apply() async {
    final settings = await readSettings();
    final planned = planEntryReminders(_latest, settings, _clock());

    // Anything we scheduled that no longer applies.
    for (final id in _scheduled.keys.where((id) => !planned.containsKey(id))) {
      await notifications.cancelExactReminder(entryReminderId(id));
    }

    // After a restart we don't know what the last run left behind, so clear
    // the ids of every timed entry that doesn't qualify now.
    if (_isFirstRun) {
      for (final entry in _latest) {
        if (entry.timestamp != null && !planned.containsKey(entry.id)) {
          await notifications.cancelExactReminder(entryReminderId(entry.id));
        }
      }
    }

    final changed = [
      for (final e in planned.entries)
        if (_scheduled[e.key] != e.value) e,
    ];

    // The first time the user adds something with a time (not on opening the
    // app with entries already in it) is the moment to ask about
    // notifications, once.
    if (!_isFirstRun && changed.isNotEmpty && !await wasPermissionAsked()) {
      await markPermissionAsked();
      await notifications.requestPermission();
    }

    for (final e in changed) {
      await notifications.scheduleReminderAt(
        id: entryReminderId(e.key),
        title: e.value.title,
        body: e.value.body,
        at: e.value.at,
      );
    }

    _scheduled = planned;
    _isFirstRun = false;
  }
}
