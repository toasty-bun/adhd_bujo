import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../providers/entry_providers.dart';
import '../../util/date_format.dart';
import '../../util/quick_add_parser.dart';
import 'entry_actions.dart';

/// The bar for jotting something down.
///
/// A day or time in the text ("call mum tomorrow 3pm") is understood, shown as
/// a chip while typing, and used when you add it. Tap the chip's cross to add
/// the text exactly as typed instead.
class QuickAddBar extends ConsumerStatefulWidget {
  const QuickAddBar({
    super.key,
    this.collectionId,
    this.plannedDate,
    this.onAdded,
  });

  /// When set, new entries are linked to this collection.
  final int? collectionId;

  /// When set, new entries are planned for this (future) day rather than
  /// logged on the current one.
  final DateTime? plannedDate;

  /// Called with the new entry's id, so a list can bring it into view.
  final ValueChanged<int>? onAdded;

  @override
  ConsumerState<QuickAddBar> createState() => _QuickAddBarState();
}

class _QuickAddBarState extends ConsumerState<QuickAddBar> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  EntryType _type = EntryType.task;

  static const _icons = {
    EntryType.task: Icons.check_box_outlined,
    EntryType.event: Icons.circle_outlined,
    EntryType.note: Icons.notes_outlined,
  };

  static const _labels = {
    EntryType.task: 'Task',
    EntryType.event: 'Event',
    EntryType.note: 'Note',
  };

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _cycleType() {
    setState(() {
      _type = EntryType.values[(_type.index + 1) % EntryType.values.length];
    });
  }

  /// Whether to take "tomorrow", "3pm" and so on literally for this entry.
  var _ignoreParse = false;

  /// What the text says about a day or time, or null if nothing (or if the
  /// user chose to add it as typed).
  QuickAddParse? get _parse {
    if (_ignoreParse) return null;
    final parsed = parseQuickAdd(
      _controller.text,
      now: DateTime.now(),
      defaultDay: widget.plannedDate,
    );
    return parsed.hasSchedule ? parsed : null;
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final parse = _parse;
    final today = dateOnly(DateTime.now());
    final viewed = widget.plannedDate == null
        ? today
        : dateOnly(widget.plannedDate!);

    var plannedDate = widget.plannedDate;
    DateTime? timestamp;
    if (parse != null) {
      timestamp = parse.time;
      // A time fixes the day by itself; a bare day plans it, unless it is
      // today, which is simply where things are logged.
      plannedDate = parse.time != null || isSameDay(parse.day!, today)
          ? null
          : parse.day;
    }
    final content = parse?.content ?? text;

    final messenger = ScaffoldMessenger.maybeOf(context);
    final repo = ref.read(entryRepositoryProvider);
    final id = await repo.createEntry(
      content: content,
      type: _type,
      timestamp: timestamp,
      collectionId: widget.collectionId,
      plannedDate: plannedDate,
    );

    _controller.clear();
    _ignoreParse = false;
    _focusNode.requestFocus();
    setState(() {});
    widget.onAdded?.call(id);

    // If it went to another day it has left this list, so say where it went.
    if (parse != null && !isSameDay(parse.day!, viewed)) {
      showUndoSnackBar(
        messenger,
        'Added \u201c$content\u201d \u00b7 ${parse.describe()}',
        () => repo.deleteEntry(id),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final parse = _parse;

    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (parse != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 4),
                  child: InputChip(
                    key: const Key('quickAddPreview'),
                    avatar: Icon(
                      parse.time != null ? Icons.schedule : Icons.event,
                      size: 18,
                    ),
                    label: Text(parse.describe()),
                    deleteButtonTooltipMessage: 'Add as typed',
                    onDeleted: () => setState(() => _ignoreParse = true),
                  ),
                ),
              Row(
                children: [
                  IconButton(
                    tooltip: _labels[_type],
                    icon: Icon(_icons[_type]),
                    onPressed: _cycleType,
                  ),
                  Expanded(
                    child: TextField(
                      key: Key('quickAddField_${widget.collectionId}'),
                      controller: _controller,
                      focusNode: _focusNode,
                      decoration: const InputDecoration(
                        hintText: 'Quick add...',
                        border: InputBorder.none,
                      ),
                      textInputAction: TextInputAction.done,
                      onChanged: (value) => setState(() {
                        // Starting over means starting to be understood again.
                        if (value.trim().isEmpty) _ignoreParse = false;
                      }),
                      onSubmitted: (_) => _submit(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add),
                    tooltip: 'Add',
                    onPressed: _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
