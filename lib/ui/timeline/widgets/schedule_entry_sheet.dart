import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database.dart';
import '../../../providers/entry_providers.dart';
import '../../../util/date_format.dart';

const _durationOptions = [15, 30, 45, 60, 90, 120];

Future<void> showScheduleEntrySheet(
  BuildContext context,
  WidgetRef ref,
  DateTime time,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _ScheduleEntrySheet(ref: ref, time: time),
  );
}

class _ScheduleEntrySheet extends StatefulWidget {
  const _ScheduleEntrySheet({required this.ref, required this.time});

  final WidgetRef ref;
  final DateTime time;

  @override
  State<_ScheduleEntrySheet> createState() => _ScheduleEntrySheetState();
}

class _ScheduleEntrySheetState extends State<_ScheduleEntrySheet> {
  final _controller = TextEditingController();
  EntryType _type = EntryType.event;
  int _duration = 30;

  static const _labels = {
    EntryType.task: 'Task',
    EntryType.event: 'Event',
    EntryType.note: 'Note',
  };

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final content = _controller.text.trim();
    if (content.isEmpty) return;

    await widget.ref.read(entryRepositoryProvider).createEntry(
          content: content,
          type: _type,
          timestamp: widget.time,
          duration: _duration,
        );

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Schedule for ${formatTime(widget.time)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('scheduleEntryTextField'),
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'What is it?'),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SegmentedButton<EntryType>(
                  segments: EntryType.values
                      .map(
                        (type) => ButtonSegment(
                          value: type,
                          label: Text(_labels[type]!),
                        ),
                      )
                      .toList(),
                  selected: {_type},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) =>
                      setState(() => _type = selection.first),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('Duration'),
              const SizedBox(width: 12),
              DropdownButton<int>(
                value: _duration,
                items: _durationOptions
                    .map(
                      (minutes) => DropdownMenuItem(
                        value: minutes,
                        child: Text('$minutes min'),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _duration = value);
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _submit,
            child: const Text('Add to timeline'),
          ),
        ],
      ),
    );
  }
}
