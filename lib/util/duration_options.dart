/// The durations offered when scheduling, in minutes.
const defaultDurationOptions = [15, 30, 45, 60, 90, 120, 180, 240];

/// The options to show in a duration picker whose current value is [current].
///
/// A dropdown must contain its current value, but an entry can carry a
/// duration the picker doesn't list (one restored from a backup, say). Such a
/// value is added and kept, not replaced, so opening an entry never fails and
/// saving it never changes a duration the user didn't touch.
List<int> durationOptionsFor(int? current) {
  if (current == null || defaultDurationOptions.contains(current)) {
    return defaultDurationOptions;
  }
  return [...defaultDurationOptions, current]..sort();
}
