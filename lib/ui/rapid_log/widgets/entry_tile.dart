import 'package:material_ui/material_ui.dart';

import '../../../data/database.dart';
import '../../../util/date_format.dart';
import '../../common/entry_actions.dart';
import '../../edit_entry/edit_entry_screen.dart';

class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    required this.onAction,
  });

  final Entry entry;
  final ValueChanged<EntryAction> onAction;

  bool get _isDone => entry.status == EntryStatus.done;
  bool get _isDropped => entry.status == EntryStatus.dropped;
  bool get _isMigrated => entry.status == EntryStatus.migrated;
  bool get _canToggle => !_isDropped && !_isMigrated;

  Widget _glyph(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;

    if (_isMigrated) return Icon(Icons.arrow_forward, size: 18, color: color);
    if (_isDropped) return Icon(Icons.close, size: 18, color: color);
    if (_isDone) {
      return Icon(Icons.check, size: 18, color: Theme.of(context).colorScheme.primary);
    }

    return switch (entry.type) {
      EntryType.task => Icon(Icons.fiber_manual_record, size: 10, color: color),
      EntryType.event => Icon(Icons.circle_outlined, size: 14, color: color),
      EntryType.note => Icon(Icons.remove, size: 18, color: color),
    };
  }

  String? _subtitle() {
    final parts = <String>[];
    final timestamp = entry.timestamp;
    if (timestamp != null) parts.add(formatTime(timestamp));
    final duration = entry.duration;
    if (duration != null) parts.add('$duration min');
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final strikethrough = _isDone || _isDropped;
    final subtitle = _subtitle();

    return ListTile(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => EditEntryScreen(entry: entry)),
      ),
      // Marking done is the most common action, so the bullet is a full-size
      // touch target. Migrated and dropped entries are a record, not
      // something to tick off, so their symbol does nothing.
      horizontalTitleGap: 8,
      leading: Semantics(
        button: _canToggle,
        label: _canToggle ? (_isDone ? 'Mark open' : 'Mark done') : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _canToggle ? () => onAction(EntryAction.toggleStatus) : null,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(child: _glyph(context)),
          ),
        ),
      ),
      title: Text(
        entry.content,
        style: TextStyle(
          decoration: strikethrough ? TextDecoration.lineThrough : null,
          color: strikethrough
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : null,
        ),
      ),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: PopupMenuButton<EntryAction>(
        onSelected: onAction,
        itemBuilder: (context) => [
          PopupMenuItem(
            value: EntryAction.toggleStatus,
            child: Text(_isDone ? 'Mark open' : 'Mark done'),
          ),
          const PopupMenuItem(
            value: EntryAction.migrate,
            child: Text('Migrate'),
          ),
          if (canMoveToDay(entry))
            const PopupMenuItem(
              value: EntryAction.moveToDay,
              child: Text('Move to day…'),
            ),
          const PopupMenuItem(value: EntryAction.drop, child: Text('Drop')),
          const PopupMenuItem(
            value: EntryAction.delete,
            child: Text('Delete'),
          ),
        ],
      ),
    );
  }
}
