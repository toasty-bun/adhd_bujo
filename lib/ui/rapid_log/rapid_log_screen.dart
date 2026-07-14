import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/entry_providers.dart';
import '../../util/date_format.dart';
import '../common/entry_actions.dart';
import '../common/quick_add_bar.dart';
import '../common/visible_entries.dart';
import '../search/search_screen.dart';
import 'widgets/entry_tile.dart';

class RapidLogScreen extends ConsumerWidget {
  const RapidLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entriesAsync = ref.watch(allEntriesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(formatHeaderDate(DateTime.now())),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Search entries',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SearchScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: entriesAsync.when(
              data: (entries) {
                final visible = visibleEntries(entries);
                if (visible.isEmpty) {
                  return const Center(child: Text('Nothing logged yet'));
                }
                return ListView.separated(
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = visible[index];
                    return EntryTile(
                      entry: entry,
                      onAction: (action) =>
                          applyEntryAction(ref, entry, action),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) =>
                  Center(child: Text('Error: $error')),
            ),
          ),
          const QuickAddBar(),
        ],
      ),
    );
  }
}
