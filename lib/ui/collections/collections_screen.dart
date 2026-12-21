import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/collection_providers.dart';
import '../backup/backup_screen.dart';
import '../onboarding/walkthrough_screen.dart';
import 'collection_detail_screen.dart';
import 'widgets/collection_tile.dart';
import 'widgets/create_collection_sheet.dart';

class CollectionsScreen extends ConsumerWidget {
  const CollectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collectionsAsync = ref.watch(allCollectionsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Collections'),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: 'How it works',
            onPressed: () => WalkthroughScreen.show(context),
          ),
          IconButton(
            icon: const Icon(Icons.backup_outlined),
            tooltip: 'Backup and restore',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BackupScreen()),
            ),
          ),
        ],
      ),
      body: collectionsAsync.when(
        data: (collections) {
          if (collections.isEmpty) {
            return const Center(child: Text('No collections yet'));
          }
          return ListView.separated(
            itemCount: collections.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final collection = collections[index];
              return CollectionTile(
                collection: collection,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        CollectionDetailScreen(collectionId: collection.id),
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(child: Text('Error: $error')),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showCreateCollectionSheet(context, ref),
        tooltip: 'New collection',
        child: const Icon(Icons.add),
      ),
    );
  }
}
