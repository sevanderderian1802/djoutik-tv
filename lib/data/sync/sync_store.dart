import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'sync_tables.dart';

class SyncChange {
  const SyncChange(this.key, this.value, this.updated);

  final String key;
  final List<Object?>? value;
  final int updated;
}

class SyncScope {
  const SyncScope(this.space, this.source, {required this.shared});

  final String space;
  final String source;
  final bool shared;

  List<Object?> get _arguments => [shared ? 1 : 0, source];
}

class SyncStore {
  SyncStore(this._db);

  final Database _db;

  static final _byName = {for (final t in syncTables) t.name: t};

  T _write<T>(T Function() body) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final result = body();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  static final _shared = syncTables
      .where((t) => !t.personal && t.name != 'profiles')
      .map((t) => "'${t.name}'")
      .join(', ');

  static final _scope =
      '''
(CASE WHEN json_extract(key, '\$[0]') IN ($_shared) THEN ?
 ELSE EXISTS(SELECT 1 FROM profile_source p
   WHERE p.profile_id = json_extract(key, '\$[1]') AND p.source = ?) END)''';

  int cursor(SyncScope scope) {
    final row = _db.select('SELECT seq FROM sync_cursor WHERE space = ?', [
      scope.space,
    ]).firstOrNull;
    if (row != null) return row['seq'] as int;
    _write(() {
      _db.execute('INSERT INTO sync_cursor VALUES(?, 0)', [scope.space]);
      _db.execute(
        'UPDATE sync_journal SET dirty = 1 WHERE $_scope',
        scope._arguments,
      );
    });
    return 0;
  }

  bool hasChanges(SyncScope scope) => _db
      .select(
        'SELECT 1 FROM sync_journal WHERE dirty = 1 AND $_scope LIMIT 1',
        scope._arguments,
      )
      .isNotEmpty;

  List<SyncChange> changes(SyncScope scope, {int limit = 300}) => [
    for (final r in _db.select(
      'SELECT key, updated FROM sync_journal WHERE dirty = 1 AND $_scope LIMIT ?',
      [...scope._arguments, limit],
    ))
      SyncChange(
        r['key'] as String,
        _read(r['key'] as String),
        r['updated'] as int,
      ),
  ];

  List<Object?>? _read(String key) {
    final parts = jsonDecode(key) as List;
    final t = _byName[parts.first]!;
    return _db
        .select(
          'SELECT ${t.values.join(', ')} FROM ${t.name} WHERE ${_match(t)}',
          parts.sublist(1),
        )
        .firstOrNull
        ?.values;
  }

  static String _match(SyncTable t) =>
      t.keys.map((k) => '$k = ?').join(' AND ');

  void sent(
    Iterable<SyncChange> changes, {
    required Set<String> lost,
  }) => _write(() {
    for (final c in changes) {
      _db.execute(
        'UPDATE sync_journal SET dirty = 0, updated = ? WHERE key = ? AND updated = ?',
        [lost.contains(c.key) ? 0 : c.updated, c.key, c.updated],
      );
    }
  });

  Set<String> apply(SyncScope scope, List<SyncChange> incoming, int cursor) =>
      _write(() {
        final touched = <String>{};
        for (final c in incoming) {
          final parts = jsonDecode(c.key) as List;
          final t = _byName[parts.first];
          if (t == null || parts.length != t.keys.length + 1) continue;
          if (c.value != null && c.value!.length != t.values.length) continue;
          final profile = t.name == 'profiles';
          if (!t.personal && !profile && !scope.shared) continue;
          final local = _db.select(
            'SELECT updated, dirty FROM sync_journal WHERE key = ?',
            [c.key],
          ).firstOrNull;
          if (local != null) {
            final at = local['updated'] as int;
            if (at > c.updated || (at == c.updated && local['dirty'] == 0)) {
              continue;
            }
          }
          if (c.value case final value?) {
            if (profile) own(parts[1] as String, scope.source);
            final columns = [...t.keys, ...t.values];
            _db.execute(
              'INSERT OR REPLACE INTO ${t.name}(${columns.join(', ')}) '
              'VALUES(${List.filled(columns.length, '?').join(', ')})',
              [...parts.sublist(1), ...value],
            );
          } else {
            _db.execute(
              'DELETE FROM ${t.name} WHERE ${_match(t)}',
              parts.sublist(1),
            );
          }
          _db.execute('INSERT OR REPLACE INTO sync_journal VALUES(?, ?, 0)', [
            c.key,
            c.updated,
          ]);
          touched.add(t.name);
        }
        _db.execute('UPDATE sync_cursor SET seq = ? WHERE space = ?', [
          cursor,
          scope.space,
        ]);
        return touched;
      });

  void own(String profile, String source) => _db.execute(
    'INSERT OR REPLACE INTO profile_source VALUES(?, ?)',
    [profile, source],
  );

  void ownAll(String source) => _db.execute(
    'INSERT OR IGNORE INTO profile_source SELECT id, ?1 FROM profiles '
    "UNION SELECT json_extract(key, '\$[1]'), ?1 FROM sync_journal "
    "WHERE json_extract(key, '\$[0]') NOT IN ($_shared)",
    [source],
  );

  void renameSource(String from, String to) => _db.execute(
    'UPDATE profile_source SET source = ? WHERE source = ?',
    [to, from],
  );

  void replaceProfile(String from, String to) {
    _db.execute(
      'UPDATE profiles SET ord = (SELECT ord FROM profiles WHERE id = ?) WHERE id = ?',
      [from, to],
    );
    moveProfile(from, to);
  }

  Map<String, String> mergeSameNames(String source) {
    final kept = <String, String>{};
    final moved = <String, String>{};
    for (final r in _db.select(
      'SELECT id, name FROM profiles JOIN profile_source ON profile_id = id '
      'WHERE source = ? ORDER BY id',
      [source],
    )) {
      final id = r['id'] as String;
      final name = (r['name'] as String).trim().toLowerCase();
      final first = kept.putIfAbsent(name, () => id);
      if (first != id) moved[id] = first;
    }
    moved.forEach(moveProfile);
    return moved;
  }

  void moveProfile(String from, String to) => _write(() {
    for (final t in syncTables.where((t) => t.personal)) {
      final rest = [...t.keys.skip(1), ...t.values];
      if (t.time != '1') {
        final same = t.keys.skip(1).map((k) => 'n.$k = o.$k').join(' AND ');
        _db.execute(
          'DELETE FROM ${t.name} AS o WHERE profile_id = ? AND EXISTS('
          'SELECT 1 FROM ${t.name} n WHERE n.profile_id = ? AND $same '
          'AND n.${t.time} > o.${t.time})',
          [to, from],
        );
      }
      _db.execute(
        'INSERT OR IGNORE INTO ${t.name}(profile_id, ${rest.join(', ')}) '
        'SELECT ?, ${rest.join(', ')} FROM ${t.name} WHERE profile_id = ?',
        [to, from],
      );
      _db.execute('DELETE FROM ${t.name} WHERE profile_id = ?', [from]);
    }
    _db.execute(
      'UPDATE OR REPLACE recent_searches SET profile_id = ? WHERE profile_id = ?',
      [to, from],
    );
    _db.execute('DELETE FROM profiles WHERE id = ?', [from]);
  });

  Map<String, String> settings() => {
    for (final r in _db.select('SELECT * FROM shared_settings'))
      r['name'] as String: r['value'] as String,
  };

  void saveSetting(String name, String value) => _db.execute(
    'INSERT OR REPLACE INTO shared_settings VALUES(?, ?)',
    [name, value],
  );
}
