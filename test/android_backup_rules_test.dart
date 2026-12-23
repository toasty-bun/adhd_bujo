import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:seseragi/services/data_directory.dart';

/// The Android backup rules name the app's files by path, so they must be kept
/// in step with the names the app really uses.
void main() {
  const folder = 'app_flutter'; // getApplicationDocumentsDirectory on Android
  final wanted = [
    '$folder/$databaseFileName',
    for (final side in ['-wal', '-shm']) '$folder/$databaseFileName$side',
    '$folder/$settingsFileName',
    '$folder/$backupsFolderName',
  ];

  for (final file in [
    'android/app/src/main/res/xml/backup_rules.xml',
    'android/app/src/main/res/xml/data_extraction_rules.xml',
  ]) {
    test('$file includes every file the app keeps', () {
      final xml = File(file).readAsStringSync();
      for (final path in wanted) {
        expect(xml, contains('path="$path"'), reason: path);
      }
    });
  }

  test('the manifest turns Auto Backup on with those rules', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:allowBackup="true"'));
    expect(manifest, contains('@xml/backup_rules'));
    expect(manifest, contains('@xml/data_extraction_rules'));
  });
}
