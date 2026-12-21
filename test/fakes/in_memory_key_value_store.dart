import 'package:adhd_bujo/services/key_value_store.dart';

/// A [KeyValueStore] that keeps values in a map, so tests need no disk.
class InMemoryKeyValueStore implements KeyValueStore {
  final Map<String, bool> values = {};
  final Map<String, int> ints = {};

  @override
  Future<bool?> getBool(String key) async => values[key];

  @override
  Future<void> setBool(String key, bool value) async {
    values[key] = value;
  }

  @override
  Future<int?> getInt(String key) async => ints[key];

  @override
  Future<void> setInt(String key, int value) async {
    ints[key] = value;
  }
}
