import 'package:adhd_bujo/services/backup_archive.dart';

/// A [BackupArchive] that keeps its files in a map, so tests need no disk.
class InMemoryBackupArchive implements BackupArchive {
  final Map<String, String> files = {};

  @override
  Future<List<String>> list() async => files.keys.toList();

  @override
  Future<void> write(String name, String contents) async {
    files[name] = contents;
  }

  @override
  Future<String> read(String name) async =>
      files[name] ?? (throw StateError('No such backup: $name'));

  @override
  Future<void> delete(String name) async {
    files.remove(name);
  }
}
