import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repositories/backup_repository.dart';
import '../../providers/backup_providers.dart';
import '../../services/auto_backup_service.dart';

/// Export everything to a file, or replace everything from one, and browse the
/// automatic backups kept on this device.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  var _busy = false;

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

  String _describe(BackupSummary s) =>
      '${_plural(s.entries, 'entry', 'entries')}'
      ' and ${_plural(s.collections, 'collection', 'collections')}';

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on BackupFormatException catch (e) {
      _say(e.message);
    } catch (e) {
      _say('Something went wrong: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() => _run(() async {
    final repo = ref.read(backupRepositoryProvider);
    final json = await repo.exportJson();
    final summary = await repo.currentSummary();
    final now = DateTime.now();
    final stamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}'
        '-${now.day.toString().padLeft(2, '0')}';

    final saved = await ref
        .read(backupFilesProvider)
        .save(fileName: 'adhd_bujo_backup_$stamp.json', contents: json);
    if (saved) _say('Backed up ${_describe(summary)}.');
  });

  Future<void> _restoreFromFile() => _run(() async {
    final contents = await ref.read(backupFilesProvider).pick();
    if (contents == null) return;
    await _confirmAndRestore(contents);
  });

  Future<void> _restoreFromStored(StoredBackup backup) => _run(() async {
    final contents = await ref.read(autoBackupServiceProvider).read(backup);
    await _confirmAndRestore(contents);
  });

  Future<void> _confirmAndRestore(String contents) async {
    final repo = ref.read(backupRepositoryProvider);

    // Validate before asking, so a bad file never reaches the dialog.
    final incoming = repo.inspect(contents);
    final current = await repo.currentSummary();
    if (!mounted) return;

    // Waiting for the user's answer isn't "busy".
    setState(() => _busy = false);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace everything?'),
        content: Text(
          'This replaces your current ${_describe(current)} with the '
          '${_describe(incoming)} in the backup. Your current data is saved '
          'as a backup first, so you can undo this from the list below.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final restored = await ref
        .read(autoBackupServiceProvider)
        .restoreSafely(contents);
    ref.invalidate(storedBackupsProvider);
    _say('Restored ${_describe(restored)}.');
  }

  @override
  Widget build(BuildContext context) {
    final stored = ref.watch(storedBackupsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Backup and restore')),
      body: ListView(
        children: [
          if (_busy) const LinearProgressIndicator(),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Your journal lives only on this device. Save a backup file '
              'somewhere safe, and restore it here or on another device.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Export backup'),
            subtitle: const Text('Save all entries and collections to a file'),
            enabled: !_busy,
            onTap: _export,
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Restore from backup'),
            subtitle: const Text('Replace everything with a backup file'),
            enabled: !_busy,
            onTap: _restoreFromFile,
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              'Automatic backups',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Saved on this device once a day, keeping the last '
              '${AutoBackupService.keepDaily}. Restoring also saves a copy '
              'of what it replaces. These help if something goes wrong in the '
              'app; they won\'t survive losing the device, so export a file '
              'now and then too.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          stored.when(
            data: (backups) => backups.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No automatic backups yet.'),
                  )
                : Column(
                    children: [
                      for (final backup in backups)
                        ListTile(
                          key: Key('storedBackup_${backup.name}'),
                          leading: Icon(
                            backup.kind == BackupKind.daily
                                ? Icons.event_available_outlined
                                : Icons.undo,
                          ),
                          title: Text(describeStoredBackup(backup)),
                          subtitle: const Text('Tap to restore'),
                          enabled: !_busy,
                          onTap: () => _restoreFromStored(backup),
                        ),
                    ],
                  ),
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: LinearProgressIndicator(),
            ),
            error: (error, stackTrace) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Couldn\'t list backups: $error'),
            ),
          ),
        ],
      ),
    );
  }
}
