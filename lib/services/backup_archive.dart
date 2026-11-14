import 'dart:io';

import 'package:path/path.dart' as p;

/// A place that holds named backup files, so the automatic-backup logic can be
/// tested without a real file system.
abstract class BackupArchive {
  /// Names of all stored backup files (not full paths), in no particular order.
  Future<List<String>> list();

  /// Stores [contents] under [name], replacing any existing file of that name.
  Future<void> write(String name, String contents);

  Future<String> read(String name);

  Future<void> delete(String name);
}

/// A [BackupArchive] backed by a folder. The folder is created on first write.
class DirectoryBackupArchive implements BackupArchive {
  DirectoryBackupArchive(this._directory);

  final Future<Directory> Function() _directory;

  Future<File> _file(String name) async =>
      File(p.join((await _directory()).path, name));

  @override
  Future<List<String>> list() async {
    final dir = await _directory();
    if (!await dir.exists()) return const [];
    return [
      await for (final entity in dir.list())
        if (entity is File && p.extension(entity.path) == '.json')
          p.basename(entity.path),
    ];
  }

  @override
  Future<void> write(String name, String contents) async {
    final dir = await _directory();
    await dir.create(recursive: true);
    // Write beside the target and rename, so a crash mid-write can't leave a
    // truncated backup under a real name.
    final temp = File(p.join(dir.path, '$name.tmp'));
    await temp.writeAsString(contents, flush: true);
    await temp.rename(p.join(dir.path, name));
  }

  @override
  Future<String> read(String name) async => (await _file(name)).readAsString();

  @override
  Future<void> delete(String name) async {
    final file = await _file(name);
    if (await file.exists()) await file.delete();
  }
}
