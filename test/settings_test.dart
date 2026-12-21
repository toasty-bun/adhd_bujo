import 'dart:io';

import 'package:adhd_bujo/providers/settings_providers.dart';
import 'package:adhd_bujo/services/key_value_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'fakes/in_memory_key_value_store.dart';

class _BrokenStore implements KeyValueStore {
  @override
  Future<bool?> getBool(String key) async => throw StateError('disk on fire');

  @override
  Future<void> setBool(String key, bool value) async =>
      throw StateError('disk on fire');

  @override
  Future<int?> getInt(String key) async => throw StateError('disk on fire');

  @override
  Future<void> setInt(String key, int value) async =>
      throw StateError('disk on fire');
}

void main() {
  group('FileKeyValueStore', () {
    late Directory temp;
    late File file;
    late FileKeyValueStore store;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('bujo_settings_test');
      // Inside a folder that doesn't exist yet, as on first launch.
      file = File(p.join(temp.path, 'data', 'settings.json'));
      store = FileKeyValueStore(() async => file);
    });

    tearDown(() => temp.delete(recursive: true));

    test('reads null before anything is stored', () async {
      expect(await store.getBool('a'), isNull);
    });

    test('stores and reads back booleans, keeping other keys', () async {
      await store.setBool('a', true);
      await store.setBool('b', false);
      await store.setBool('a', false);

      expect(await store.getBool('a'), isFalse);
      expect(await store.getBool('b'), isFalse);
      expect(await store.getBool('c'), isNull);
    });

    test(
      'a damaged file reads as empty and is repaired by the next write',
      () async {
        await file.parent.create(recursive: true);
        await file.writeAsString('{"a": tru');

        expect(await store.getBool('a'), isNull);

        await store.setBool('a', true);
        expect(await store.getBool('a'), isTrue);
      },
    );

    test(
      'a file holding something other than an object reads as empty',
      () async {
        await file.parent.create(recursive: true);
        await file.writeAsString('[1, 2, 3]');

        expect(await store.getBool('a'), isNull);
      },
    );

    test('a value of the wrong type reads as null', () async {
      await file.parent.create(recursive: true);
      await file.writeAsString('{"a": "yes"}');

      expect(await store.getBool('a'), isNull);
    });

    test('leaves no temp file behind', () async {
      await store.setBool('a', true);

      expect(file.parent.listSync().map((e) => p.basename(e.path)), [
        'settings.json',
      ]);
    });
  });

  group('readAutoBackupEnabled', () {
    test('is on by default', () async {
      expect(await readAutoBackupEnabled(InMemoryKeyValueStore()), isTrue);
    });

    test('follows the stored value', () async {
      final store = InMemoryKeyValueStore();

      await store.setBool(autoBackupEnabledKey, false);
      expect(await readAutoBackupEnabled(store), isFalse);

      await store.setBool(autoBackupEnabledKey, true);
      expect(await readAutoBackupEnabled(store), isTrue);
    });

    test('stays on if the setting cannot be read', () async {
      expect(await readAutoBackupEnabled(_BrokenStore()), isTrue);
    });
  });
}
