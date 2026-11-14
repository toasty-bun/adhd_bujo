import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// Where backups are written to and read from. A seam so tests don't need a
/// platform file dialog.
abstract class BackupFiles {
  /// Asks the user where to save [contents] as [fileName]. Returns false if
  /// they cancelled.
  Future<bool> save({required String fileName, required String contents});

  /// Asks the user to choose a backup file and returns its text, or null if
  /// they cancelled.
  Future<String?> pick();
}

class FilePickerBackupFiles implements BackupFiles {
  const FilePickerBackupFiles();

  @override
  Future<bool> save({
    required String fileName,
    required String contents,
  }) async {
    final saved = await FilePicker.saveFile(
      dialogTitle: 'Save backup',
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(contents)),
      mimeType: 'application/json',
    );
    return saved != null;
  }

  @override
  Future<String?> pick() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Choose a backup file',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (file == null) return null;
    return utf8.decode(await file.readAsBytes());
  }
}
