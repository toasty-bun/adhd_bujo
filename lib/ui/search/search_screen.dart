import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../providers/collection_providers.dart';
import '../../providers/entry_providers.dart';
import '../../util/date_format.dart';
import '../common/day_entries.dart';
import '../common/entry_actions.dart';
import '../rapid_log/widgets/entry_tile.dart';
import 'search_match.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _queryController = TextEditingController();
  final _selectedTypes = <EntryType>{};

  static const _typeLabels = {
    EntryType.task: 'Task',
    EntryType.event: 'Event',
    EntryType.note: 'Note',
  };

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  String _emptyMessage(String query) {
    if (query.isEmpty && _selectedTypes.isEmpty) return 'Nothing logged yet';
    if (query.isNotEmpty) return 'No entries match "$query"';
    return 'No entries match the selected filters';
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(allEntriesProvider);

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          key: const Key('searchField'),
          controller: _queryController,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search entries',
            border: InputBorder.none,
            suffixIcon: _queryController.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'Clear search',
                    onPressed: () => setState(_queryController.clear),
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Wrap(
              spacing: 8,
              children: EntryType.values.map((type) {
                return FilterChip(
                  label: Text(_typeLabels[type]!),
                  selected: _selectedTypes.contains(type),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _selectedTypes.add(type);
                    } else {
                      _selectedTypes.remove(type);
                    }
                  }),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: entriesAsync.when(
              data: (entries) {
                final query = _queryController.text;
                final results = filterEntries(
                  entries,
                  query: query,
                  types: _selectedTypes,
                );
                if (results.isEmpty) {
                  return Center(child: Text(_emptyMessage(query.trim())));
                }
                return ListView.separated(
                  itemCount: results.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = results[index];
                    return EntryTile(
                      entry: entry,
                      contextLabel: formatRelativeDay(entryDay(entry)),
                      collection: ref.watch(
                        collectionsByIdProvider,
                      )[entry.collectionId],
                      onAction: (action) =>
                          applyEntryAction(context, ref, entry, action),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) =>
                  Center(child: Text('Error: $error')),
            ),
          ),
        ],
      ),
    );
  }
}
