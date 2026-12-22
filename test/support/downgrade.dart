import 'package:sqlite3/sqlite3.dart';

void removeSyncSchema(Database db) {
  for (final r in db.select(
    "SELECT type, name FROM sqlite_master WHERE type IN ('trigger', 'table') "
    "AND (name LIKE 'sync_%' OR name = 'shared_settings') "
    "AND name <> 'sync_state' ORDER BY type DESC",
  )) {
    db.execute('DROP ${r['type']} ${r['name']}');
  }
}
