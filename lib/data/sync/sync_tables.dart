class SyncTable {
  const SyncTable(this.name, this.keys, this.values, {this.time = '1'});

  final String name;
  final List<String> keys;
  final List<String> values;
  final String time;

  bool get personal => keys.first == 'profile_id';

  String keyOf(String row) =>
      "json_array('$name', ${keys.map((k) => '$row$k').join(', ')})";
}

const syncTables = [
  SyncTable('profiles', ['id'], ['name', 'color', 'ord']),
  SyncTable(
    'my_list',
    ['profile_id', 'kind', 'group_id'],
    ['added'],
    time: 'added',
  ),
  SyncTable('favorites', ['profile_id', 'group_id'], ['ord']),
  SyncTable(
    'progress',
    ['profile_id', 'kind', 'group_id', 'season', 'episode'],
    ['item_id', 'position', 'duration', 'finished', 'updated', 'hidden'],
    time: 'updated',
  ),
  SyncTable('version_choice', ['profile_id', 'kind', 'group_id'], ['item_id']),
  SyncTable('corrections', ['kind', 'group_id'], ['tmdb_id']),
  SyncTable(
    'feedback',
    ['profile_id', 'kind', 'group_id'],
    ['value', 'updated'],
    time: 'updated',
  ),
  SyncTable('shared_settings', ['name'], ['value']),
];

String syncSchema() {
  const now = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";
  final out = StringBuffer('''
CREATE TABLE shared_settings(name TEXT PRIMARY KEY, value TEXT NOT NULL) WITHOUT ROWID;
CREATE TABLE sync_journal(
  key TEXT PRIMARY KEY, updated INTEGER NOT NULL, dirty INTEGER NOT NULL)
  WITHOUT ROWID;
CREATE INDEX sync_dirty ON sync_journal(dirty) WHERE dirty = 1;
CREATE TABLE sync_cursor(space TEXT NOT NULL, seq INTEGER NOT NULL);
''');
  for (final t in syncTables) {
    out.writeln(
      'INSERT INTO sync_journal SELECT ${t.keyOf('')}, ${t.time}, 1 FROM ${t.name};',
    );
    for (final (event, row) in [
      ('INSERT', 'NEW.'),
      ('UPDATE', 'NEW.'),
      ('DELETE', 'OLD.'),
    ]) {
      final key = t.keyOf(row);
      out.writeln('''
CREATE TRIGGER sync_${t.name}_${event.toLowerCase()} AFTER $event ON ${t.name} BEGIN
  INSERT INTO sync_journal SELECT $key, 0, 1
    WHERE NOT EXISTS(SELECT 1 FROM sync_journal WHERE key = $key);
  UPDATE sync_journal SET updated = max($now, updated + 1), dirty = 1 WHERE key = $key;
END;''');
    }
  }
  return out.toString();
}
