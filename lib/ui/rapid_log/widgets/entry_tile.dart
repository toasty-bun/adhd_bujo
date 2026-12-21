import 'package:material_ui/material_ui.dart';

import '../../../data/database.dart';
import '../../../util/date_format.dart';
import '../../common/entry_actions.dart';
import '../../edit_entry/edit_entry_screen.dart';

/// One entry in a list.
///
/// Swipe right to mark it done (or open again), left to drop it; the same
/// actions, and more, are in its menu. [contextLabel] says where it belongs in
/// time ("From Friday"), and [collection] names the collection it is in.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    required this.onAction,
    this.contextLabel,
    this.collection,
  });

  final Entry entry;
  final ValueChanged<EntryAction> onAction;

  /// Shown first in the subtitle, such as "From Friday" or "Tomorrow".
  final String? contextLabel;

  /// The collection the entry is in, if the list should say so.
  final Collection? collection;

  bool get _isDone => entry.status == EntryStatus.done;
  bool get _isDropped => entry.status == EntryStatus.dropped;
  bool get _isMigrated => entry.status == EntryStatus.migrated;

  /// Open and done entries can be ticked and swiped. Migrated and dropped ones
  /// are a record of what happened, not something to act on.
  bool get _canToggle => !_isDropped && !_isMigrated;

  Widget _glyph(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;

    if (_isMigrated) return Icon(Icons.arrow_forward, size: 18, color: color);
    if (_isDropped) return Icon(Icons.close, size: 18, color: color);
    if (_isDone) {
      return Icon(
        Icons.check,
        size: 18,
        color: Theme.of(context).colorScheme.primary,
      );
    }

    return switch (entry.type) {
      EntryType.task => Icon(Icons.fiber_manual_record, size: 10, color: color),
      EntryType.event => Icon(Icons.circle_outlined, size: 14, color: color),
      EntryType.note => Icon(Icons.remove, size: 18, color: color),
    };
  }

  /// The collection is worth naming only if it adds something: a habit's own
  /// task is called exactly what its collection is.
  Collection? get _collectionToShow {
    final c = collection;
    return c == null || c.name == entry.content ? null : c;
  }

  Widget? _subtitle(BuildContext context) {
    final parts = <String>[
      ?contextLabel,
      if (entry.timestamp != null) formatTime(entry.timestamp!),
      if (entry.duration != null) '${entry.duration} min',
    ];
    final shownCollection = _collectionToShow;

    if (shownCollection == null) {
      return parts.isEmpty ? null : Text(parts.join(' · '));
    }
    return Text.rich(
      TextSpan(
        children: [
          if (parts.isNotEmpty) TextSpan(text: '${parts.join(' · ')} · '),
          TextSpan(
            text: '\u25cf ',
            style: TextStyle(color: Color(shownCollection.color)),
          ),
          TextSpan(text: shownCollection.name),
        ],
      ),
    );
  }

  Widget _swipeBackground(
    BuildContext context, {
    required Alignment alignment,
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      color: color,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (alignment == Alignment.centerLeft) ...[
            Icon(icon),
            const SizedBox(width: 8),
            Text(label),
          ] else ...[
            Text(label),
            const SizedBox(width: 8),
            Icon(icon),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final strikethrough = _isDone || _isDropped;

    final tile = ListTile(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => EditEntryScreen(entry: entry)),
      ),
      // Marking done is the most common action, so the bullet is a full-size
      // touch target.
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
          color: strikethrough ? scheme.onSurfaceVariant : null,
        ),
      ),
      subtitle: _subtitle(context),
      trailing: PopupMenuButton<EntryAction>(
        onSelected: onAction,
        itemBuilder: (context) => [
          PopupMenuItem(
            value: EntryAction.toggleStatus,
            child: Text(_isDone ? 'Mark open' : 'Mark done'),
          ),
          if (canMigrateToToday(entry))
            const PopupMenuItem(
              value: EntryAction.migrate,
              child: Text('Move to today'),
            ),
          if (canMoveToDay(entry))
            const PopupMenuItem(
              value: EntryAction.moveToDay,
              child: Text('Move to another day…'),
            ),
          const PopupMenuItem(value: EntryAction.drop, child: Text('Drop')),
          const PopupMenuItem(value: EntryAction.delete, child: Text('Delete')),
        ],
      ),
    );

    if (!_canToggle) return tile;

    // Swiping only asks for the action: the entry stays in the list and
    // updates in place, so the tile springs back (confirmDismiss is false).
    return Dismissible(
      key: ValueKey('swipe_${entry.id}'),
      confirmDismiss: (direction) async {
        onAction(
          direction == DismissDirection.startToEnd
              ? EntryAction.toggleStatus
              : EntryAction.drop,
        );
        return false;
      },
      background: _swipeBackground(
        context,
        alignment: Alignment.centerLeft,
        icon: _isDone ? Icons.undo : Icons.check,
        label: _isDone ? 'Open again' : 'Done',
        color: scheme.primaryContainer,
      ),
      secondaryBackground: _swipeBackground(
        context,
        alignment: Alignment.centerRight,
        icon: Icons.close,
        label: 'Drop',
        color: scheme.surfaceContainerHighest,
      ),
      child: tile,
    );
  }
}
