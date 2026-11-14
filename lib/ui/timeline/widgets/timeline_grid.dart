import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../providers/entry_providers.dart';
import '../../../util/date_format.dart';
import '../timeline_layout.dart';
import 'schedule_entry_sheet.dart';
import 'timeline_entry_block.dart';

const _hourHeight = 64.0;
const _labelWidth = 56.0;
const _rightMargin = 8.0;
const _columnGap = 2.0;
const _minBlockHeight = 28.0;
const _dayHeight = 24 * _hourHeight;

/// Room below midnight so a block that starts late in the evening, or runs
/// long, isn't cut off at the edge of the grid.
const _bottomPadding = 40.0;

/// A scrollable day timeline. [day] must already be date-only (midnight),
/// see [dateOnly].
///
/// Overlapping entries sit side by side. On today a line marks the current
/// time. It opens scrolled to about an hour before now (today), the first
/// entry (other days with entries), or 7 AM. When a single entry is added or
/// given a new time and ends up off screen, the grid scrolls to it.
class TimelineGrid extends ConsumerStatefulWidget {
  const TimelineGrid({super.key, required this.day});

  final DateTime day;

  @override
  ConsumerState<TimelineGrid> createState() => _TimelineGridState();
}

class _TimelineGridState extends ConsumerState<TimelineGrid> {
  final _scrollController = ScrollController();
  var _didInitialScroll = false;

  /// Each entry's time as of the last build, to notice what changed. Null
  /// until the first data arrives, so opening a day never counts as a change.
  Map<int, DateTime>? _knownTimes;
  late var _now = DateTime.now();
  Timer? _clockTimer;

  bool get _isToday => isSameDay(widget.day, _now);

  @override
  void initState() {
    super.initState();
    _scheduleClockTick();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  /// Wakes up at each minute boundary so the now-line keeps moving.
  void _scheduleClockTick() {
    final now = DateTime.now();
    final nextMinute = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    _clockTimer = Timer(nextMinute.difference(now), () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _scheduleClockTick();
    });
  }

  double _topFor(int minutes) => minutes / 60 * _hourHeight;

  double _heightFor(PlacedEntry placed) {
    final height = _topFor(placed.endMinutes) - _topFor(placed.startMinutes);
    final wanted = height < _minBlockHeight ? _minBlockHeight : height;
    final room = _dayHeight + _bottomPadding - _topFor(placed.startMinutes);
    return wanted > room ? room : wanted;
  }

  /// Scrolls once, after the first data arrives, to where the user most
  /// likely wants to look.
  void _scrollToStartingPoint(List<PlacedEntry> placed) {
    if (_didInitialScroll) return;
    _didInitialScroll = true;

    final double target;
    if (_isToday) {
      target = _topFor(_now.hour * 60 + _now.minute) - _hourHeight;
    } else if (placed.isNotEmpty) {
      final first = placed
          .map((p) => p.startMinutes)
          .reduce((a, b) => a < b ? a : b);
      target = _topFor(first) - _hourHeight;
    } else {
      target = 7 * _hourHeight;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final max = _scrollController.position.maxScrollExtent;
      _scrollController.jumpTo(target.clamp(0.0, max));
    });
  }

  /// If exactly one entry was added or moved since the last build, makes sure
  /// it can be seen. Several at once (a restore, say) have no single place to
  /// look, and unchanged times (marking something done) never scroll.
  void _revealChanged(List<PlacedEntry> placed) {
    final known = _knownTimes;
    _knownTimes = {
      for (final p in placed) p.entry.id: p.entry.timestamp!,
    };
    if (known == null) return;

    final changed = [
      for (final p in placed)
        if (known[p.entry.id] != p.entry.timestamp) p,
    ];
    if (changed.length != 1) return;

    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(changed.single));
  }

  void _reveal(PlacedEntry placed) {
    if (!mounted || !_scrollController.hasClients) return;

    final position = _scrollController.position;
    final top = _topFor(placed.startMinutes);
    final shown = _heightFor(placed);
    final bottom =
        top + (shown < position.viewportDimension ? shown : position.viewportDimension);
    final visible =
        top >= position.pixels &&
        bottom <= position.pixels + position.viewportDimension;
    if (visible) return;

    // Leave an hour of context above it.
    final target = (top - _hourHeight).clamp(0.0, position.maxScrollExtent);
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(entriesForDayProvider(widget.day));

    return entriesAsync.when(
      data: (entries) {
        final placed = layoutDayEntries(entries);
        _scrollToStartingPoint(placed);
        _revealChanged(placed);
        return SingleChildScrollView(
          controller: _scrollController,
          child: SizedBox(
            height: _dayHeight + _bottomPadding,
            child: _buildGrid(context, placed),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => Center(child: Text('Error: $error')),
    );
  }

  Widget _buildGrid(BuildContext context, List<PlacedEntry> placed) {
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth - _labelWidth - _rightMargin;

        return Stack(
          children: [
            for (var hour = 0; hour < 24; hour++)
              Positioned(
                top: hour * _hourHeight,
                left: 0,
                right: 0,
                height: _hourHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: theme.dividerColor),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4, top: 2),
                    child: SizedBox(
                      width: _labelWidth - 4,
                      child: Text(
                        formatHourLabel(hour),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 0,
              left: _labelWidth,
              right: 0,
              bottom: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  final time = timeForTap(
                    widget.day,
                    details.localPosition.dy,
                    hourHeight: _hourHeight,
                  );
                  showScheduleEntrySheet(context, ref, time);
                },
              ),
            ),
            for (final p in placed) _block(p, available),
            if (_isToday) _nowLine(theme),
          ],
        );
      },
    );
  }

  Widget _block(PlacedEntry p, double available) {
    final columnWidth = available / p.columns;
    return TimelineEntryBlock(
      key: ValueKey(p.entry.id),
      entry: p.entry,
      left: _labelWidth + p.column * columnWidth,
      width: columnWidth - (p.column == p.columns - 1 ? 0 : _columnGap),
      top: _topFor(p.startMinutes),
      height: _heightFor(p),
    );
  }

  Widget _nowLine(ThemeData theme) {
    final color = theme.colorScheme.error;
    return Positioned(
      key: const Key('timelineNowLine'),
      top: _topFor(_now.hour * 60 + _now.minute) - 4,
      left: _labelWidth - 5,
      right: 0,
      height: 8,
      // Purely a marker: taps pass through to the grid underneath.
      child: IgnorePointer(
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            Expanded(child: Container(height: 2, color: color)),
          ],
        ),
      ),
    );
  }
}
