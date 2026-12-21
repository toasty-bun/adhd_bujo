import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../providers/entry_providers.dart';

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
      _type = EntryType
          .values[(_type.index + 1) % EntryType.values.length];
    });
  }

  Future<void> _submit() async {
    final content = _controller.text.trim();
    if (content.isEmpty) return;

    final id = await ref.read(entryRepositoryProvider).createEntry(
          content: content,
          type: _type,
          collectionId: widget.collectionId,
          plannedDate: widget.plannedDate,
        );

    _controller.clear();
    _focusNode.requestFocus();
    widget.onAdded?.call(id);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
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
                  onSubmitted: (_) => _submit(),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add),
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
