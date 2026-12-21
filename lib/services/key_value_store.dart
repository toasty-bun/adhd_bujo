import 'dart:convert';
import 'dart:io';

/// A tiny persistent store for app settings, kept behind an interface so tests
/// don't touch the disk.
abstract class KeyValueStore {
  /// The stored value, or null if it was never set (or can't be read).
  Future<bool?> getBool(String key);

  Future<void> setBool(String key, bool value);

  Future<int?> getInt(String key);

  Future<void> setInt(String key, int value);
}

/// Stores settings as a small JSON object in one file. A missing or damaged
/// file simply reads as "nothing set", so settings can never stop the app from
/// starting.
class FileKeyValueStore implements KeyValueStore {
  FileKeyValueStore(this._file);

  final Future<File> Function() _file;

  Future<Map<String, Object?>> _load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return {};
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, Object?> ? decoded : {};
    } on FormatException {
      return {};
    }
  }

  @override
  Future<bool?> getBool(String key) async {
    final value = (await _load())[key];
    return value is bool ? value : null;
  }

  @override
  Future<void> setBool(String key, bool value) => _set(key, value);

  @override
  Future<int?> getInt(String key) async {
    final value = (await _load())[key];
    return value is int ? value : null;
  }

  @override
  Future<void> setInt(String key, int value) => _set(key, value);

  Future<void> _set(String key, Object value) async {
    final file = await _file();
    final settings = await _load()
      ..[key] = value;
    await file.parent.create(recursive: true);
    // Write beside the target and rename so a crash can't leave a half file.
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(settings), flush: true);
    await temp.rename(file.path);
  }
}
