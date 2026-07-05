import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';

/// The single [AppDatabase] instance for the app, closed when disposed.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
