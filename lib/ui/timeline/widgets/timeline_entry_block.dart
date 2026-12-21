import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database.dart';
import '../../common/entry_actions.dart';
import '../../common/entry_actions_sheet.dart';
import '../../edit_entry/edit_entry_screen.dart';

class TimelineEntryBlock extends ConsumerWidget {
  const TimelineEntryBlock({
    super.key,
    required this.entry,
    required this.left,
    required this.width,
    required this.top,
    required this.height,
  });

  final Entry entry;
  final double left;
  final double width;
  final double top;
  final double height;

  Color _color(BuildContext context, ColorScheme scheme) {
    if (entry.status == EntryStatus.dropped) return scheme.surfaceContainerHighest;
    return switch (entry.type) {
      EntryType.task => scheme.primaryContainer,
      EntryType.event => scheme.secondaryContainer,
      EntryType.note => scheme.tertiaryContainer,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final faded = entry.status == EntryStatus.done ||
        entry.status == EntryStatus.dropped ||
        entry.status == EntryStatus.migrated;

    return Positioned(
      top: top,
      left: left,
      width: width,
      height: height,
      child: Opacity(
        opacity: faded ? 0.6 : 1,
        child: Material(
          color: _color(context, scheme),
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => EditEntryScreen(entry: entry)),
            ),
            onLongPress: () async {
              final action = await showEntryActionsSheet(context, entry);
              if (action != null && context.mounted) {
                await applyEntryAction(context, ref, entry, action);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  if (entry.status == EntryStatus.migrated)
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(Icons.arrow_forward, size: 14),
                    ),
                  Expanded(
                    child: Text(
                      entry.content,
                      maxLines: height < 36 ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        decoration: entry.status == EntryStatus.done
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
