import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../services/key_value_store.dart';

final settingsStoreProvider = Provider<KeyValueStore>((ref) {
  return FileKeyValueStore(() async {
    final documents = await getApplicationDocumentsDirectory();
    return File(p.join(documents.path, 'settings.json'));
  });
});

const autoBackupEnabledKey = 'autoBackupEnabled';

/// Whether the daily automatic backup is on. It is on unless the user turned
/// it off, including when the setting can't be read.
Future<bool> readAutoBackupEnabled(KeyValueStore store) async {
  try {
    return await store.getBool(autoBackupEnabledKey) ?? true;
  } catch (_) {
    return true;
  }
}

class AutoBackupEnabledNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() =>
      readAutoBackupEnabled(ref.watch(settingsStoreProvider));

  Future<void> set(bool enabled) async {
    await ref
        .read(settingsStoreProvider)
        .setBool(autoBackupEnabledKey, enabled);
    state = AsyncData(enabled);
  }
}

final autoBackupEnabledProvider =
    AsyncNotifierProvider<AutoBackupEnabledNotifier, bool>(
      AutoBackupEnabledNotifier.new,
    );
