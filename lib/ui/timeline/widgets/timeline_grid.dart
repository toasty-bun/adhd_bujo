import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/entry_providers.dart';
import '../../../util/date_format.dart';
import 'schedule_entry_sheet.dart';
import 'timeline_entry_block.dart';

const _startHour = 0;
const _endHour = 24;
const _hourHeight = 64.0;
const _labelWidth = 56.0;
const _minBlockHeight = 28.0;

/// A scrollable day timeline. [day] must already be date-only (midnight),
/// see [dateOnly].
class TimelineGrid extends ConsumerStatefulWidget {
  const TimelineGrid({super.key, required this.day});

  final DateTime day;

  @override
  ConsumerState<TimelineGrid> createState() => _TimelineGridState();
}

class _TimelineGridState extends ConsumerState<TimelineGrid> {
  late final _scrollController =
      ScrollController(initialScrollOffset: 7 * _hourHeight);

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  double _topFor(DateTime timestamp) {
    final minutesFromStart = (timestamp.hour - _startHour) * 60 + timestamp.minute;
    return minutesFromStart / 60 * _hourHeight;
  }

  double _heightFor(int? duration) {
    final minutes = duration ?? 30;
    return (minutes / 60 * _hourHeight).clamp(_minBlockHeight, double.infinity);
  }

  DateTime _timeFromLocalY(double localY) {
    final totalMinutes = localY / _hourHeight * 60;
    final snapped = (totalMinutes / 15).round() * 15;
    return DateTime(
      widget.day.year,
      widget.day.month,
      widget.day.day,
      _startHour,
    ).add(Duration(minutes: snapped));
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(entriesForDayProvider(widget.day));

    return entriesAsync.when(
      data: (entries) {
        const totalHeight = (_endHour - _startHour) * _hourHeight;
        return SingleChildScrollView(
          controller: _scrollController,
          child: SizedBox(
            height: totalHeight,
            child: Stack(
              children: [
                for (var hour = _startHour; hour < _endHour; hour++)
                  Positioned(
                    top: (hour - _startHour) * _hourHeight,
                    left: 0,
                    right: 0,
                    height: _hourHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: Theme.of(context).dividerColor),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4, top: 2),
                        child: SizedBox(
                          width: _labelWidth - 4,
                          child: Text(
                            formatHourLabel(hour),
                            style: Theme.of(context).textTheme.bodySmall,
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
                      final time = _timeFromLocalY(details.localPosition.dy);
                      showScheduleEntrySheet(context, ref, time);
                    },
                  ),
                ),
                for (final entry in entries)
                  if (entry.timestamp != null)
                    TimelineEntryBlock(
                      entry: entry,
                      left: _labelWidth,
                      top: _topFor(entry.timestamp!),
                      height: _heightFor(entry.duration),
                    ),
              ],
            ),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => Center(child: Text('Error: $error')),
    );
  }
}
