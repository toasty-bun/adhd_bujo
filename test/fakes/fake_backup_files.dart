import 'package:adhd_bujo/services/backup_files.dart';

/// In-memory [BackupFiles] double: records what was saved and returns a canned
/// file from [pick], so no platform file dialog is involved.
class FakeBackupFiles implements BackupFiles {
  String? pickResult;
  bool saveResult = true;
  final List<({String fileName, String contents})> saved = [];

  @override
  Future<bool> save({
    required String fileName,
    required String contents,
  }) async {
    saved.add((fileName: fileName, contents: contents));
    return saveResult;
  }

  @override
  Future<String?> pick() async => pickResult;
}
