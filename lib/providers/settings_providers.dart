import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../services/entry_reminders.dart';
import 'entry_providers.dart';
import 'notification_providers.dart';
import '../services/key_value_store.dart';

final settingsStoreProvider = Provider<KeyValueStore>((ref) {
  return FileKeyValueStore(() async {
    final documents = await getApplicationDocumentsDirectory();
    return File(p.join(documents.path, 'settings.json'));
  });
});

const autoBackupEnabledKey = 'autoBackupEnabled';
const onboardingSeenKey = 'onboardingSeen';

/// Whether the first-run walkthrough has been dealt with (finished, skipped,
/// or not needed). If the setting can't be read this says yes, so a storage
/// problem never makes the walkthrough nag on every launch.
Future<bool> readOnboardingSeen(KeyValueStore store) async {
  try {
    return await store.getBool(onboardingSeenKey) ?? false;
  } catch (_) {
    return true;
  }
}

/// Records that the walkthrough is done. Failing to save is not worth
/// bothering the user about.
Future<void> markOnboardingSeen(KeyValueStore store) async {
  try {
    await store.setBool(onboardingSeenKey, true);
  } catch (_) {}
}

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

const entryRemindersEnabledKey = 'entryRemindersEnabled';
const entryReminderLeadKey = 'entryReminderLeadMinutes';
const entryReminderPermissionAskedKey = 'entryReminderPermissionAsked';

/// The reminder settings for timed entries: on, ten minutes before, unless
/// the user chose otherwise (or the settings can't be read).
Future<EntryReminderSettings> readEntryReminderSettings(
  KeyValueStore store,
) async {
  try {
    return EntryReminderSettings(
      enabled: await store.getBool(entryRemindersEnabledKey) ?? true,
      leadMinutes:
          await store.getInt(entryReminderLeadKey) ??
          defaultEntryReminderLeadMinutes,
    );
  } catch (_) {
    return const EntryReminderSettings();
  }
}

class EntryReminderSettingsNotifier extends AsyncNotifier<EntryReminderSettings> {
  @override
  Future<EntryReminderSettings> build() =>
      readEntryReminderSettings(ref.watch(settingsStoreProvider));

  Future<void> setEnabled(bool enabled) async {
    final current = await future;
    await ref.read(settingsStoreProvider).setBool(
      entryRemindersEnabledKey,
      enabled,
    );
    state = AsyncData(
      EntryReminderSettings(enabled: enabled, leadMinutes: current.leadMinutes),
    );
  }

  Future<void> setLeadMinutes(int minutes) async {
    final current = await future;
    await ref.read(settingsStoreProvider).setInt(entryReminderLeadKey, minutes);
    state = AsyncData(
      EntryReminderSettings(enabled: current.enabled, leadMinutes: minutes),
    );
  }
}

final entryReminderSettingsProvider =
    AsyncNotifierProvider<EntryReminderSettingsNotifier, EntryReminderSettings>(
      EntryReminderSettingsNotifier.new,
    );

/// Reminders for entries that have a time, kept in step with the journal.
final entryReminderSyncProvider = Provider<EntryReminderSync>((ref) {
  final store = ref.watch(settingsStoreProvider);
  final sync = EntryReminderSync(
    entries: () => ref.read(entryRepositoryProvider).watchAll(),
    notifications: ref.watch(notificationServiceProvider),
    readSettings: () => readEntryReminderSettings(store),
    wasPermissionAsked: () async {
      try {
        return await store.getBool(entryReminderPermissionAskedKey) ?? false;
      } catch (_) {
        return true; // can't tell, so don't ask
      }
    },
    markPermissionAsked: () async {
      try {
        await store.setBool(entryReminderPermissionAskedKey, true);
      } catch (_) {}
    },
  );
  ref.onDispose(sync.stop);
  return sync;
});
