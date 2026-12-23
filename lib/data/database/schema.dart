import 'package:sqlite3/sqlite3.dart';

import '../sync/sync_tables.dart';

const _version = 4;

Database openDatabase(String path) {
  final db = sqlite3.open(path);
  db.execute('PRAGMA journal_mode = WAL');
  db.execute('PRAGMA synchronous = NORMAL');
  db.execute('PRAGMA busy_timeout = 15000');
  db.execute('PRAGMA cache_size = -16000');
  if (db.userVersion < _version) {
    db.execute('BEGIN IMMEDIATE');
    try {
      if (db.userVersion < 1) db.execute(_v1);
      if (db.userVersion < 2) db.execute(_v2);
      if (db.userVersion < 3) db.execute(syncSchema());
      if (db.userVersion < 4) db.execute(_v4);
      db.userVersion = _version;
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
  return db;
}

const _v4 = '''
CREATE TABLE profile_source(
  profile_id TEXT PRIMARY KEY, source TEXT NOT NULL) WITHOUT ROWID;
''';

const _v1 = '''
CREATE TABLE items(
  source_id TEXT NOT NULL, kind INTEGER NOT NULL, id TEXT NOT NULL,
  title TEXT NOT NULL, clean_title TEXT NOT NULL, group_id TEXT NOT NULL,
  category_id TEXT NOT NULL, image TEXT, year INTEGER, tags TEXT NOT NULL,
  language TEXT, tmdb_id INTEGER, added INTEGER, rating REAL, ext TEXT,
  link TEXT, epg_id TEXT, archive INTEGER NOT NULL DEFAULT 0,
  ord INTEGER NOT NULL,
  PRIMARY KEY(source_id, kind, id)) WITHOUT ROWID;
CREATE INDEX items_group ON items(source_id, kind, group_id);
CREATE INDEX items_category ON items(source_id, kind, category_id, group_id);

CREATE TABLE titles(
  rowid INTEGER PRIMARY KEY, source_id TEXT NOT NULL, kind INTEGER NOT NULL,
  group_id TEXT NOT NULL, item_id TEXT NOT NULL, norm TEXT NOT NULL,
  year INTEGER, tmdb_id INTEGER, added INTEGER, rating REAL,
  versions INTEGER NOT NULL, ord INTEGER NOT NULL);
CREATE UNIQUE INDEX titles_group ON titles(source_id, kind, group_id);
CREATE INDEX titles_added ON titles(source_id, kind, added DESC);
CREATE INDEX titles_tmdb ON titles(source_id, kind, tmdb_id);
CREATE INDEX titles_norm ON titles(source_id, kind, norm);
CREATE VIRTUAL TABLE titles_fts USING fts5(
  norm, content='titles', content_rowid='rowid', prefix='1 2 3');
CREATE VIRTUAL TABLE titles_tri USING fts5(
  norm, content='titles', content_rowid='rowid', tokenize='trigram',
  detail='none');

CREATE TABLE categories(
  source_id TEXT NOT NULL, kind INTEGER NOT NULL, id TEXT NOT NULL,
  name TEXT NOT NULL, ord INTEGER NOT NULL,
  PRIMARY KEY(source_id, kind, id)) WITHOUT ROWID;
CREATE TABLE hidden_categories(
  source_id TEXT NOT NULL, kind INTEGER NOT NULL, id TEXT NOT NULL,
  PRIMARY KEY(source_id, kind, id)) WITHOUT ROWID;

CREATE TABLE episodes(
  source_id TEXT NOT NULL, series_id TEXT NOT NULL, group_id TEXT NOT NULL,
  id TEXT NOT NULL, season INTEGER NOT NULL, number INTEGER NOT NULL,
  title TEXT NOT NULL, norm TEXT NOT NULL, json TEXT NOT NULL,
  PRIMARY KEY(source_id, series_id, id)) WITHOUT ROWID;

CREATE TABLE programmes(
  source_id TEXT NOT NULL, epg_id TEXT NOT NULL, start INTEGER NOT NULL,
  stop INTEGER NOT NULL, title TEXT NOT NULL, norm TEXT NOT NULL,
  description TEXT,
  PRIMARY KEY(source_id, epg_id, start)) WITHOUT ROWID;
CREATE INDEX programmes_stop ON programmes(source_id, stop);

CREATE TABLE sync_state(
  source_id TEXT PRIMARY KEY, refreshed INTEGER, epg_refreshed INTEGER,
  epg_url TEXT) WITHOUT ROWID;
CREATE TABLE cache(
  key TEXT PRIMARY KEY, json TEXT NOT NULL, stored INTEGER NOT NULL)
  WITHOUT ROWID;

CREATE TABLE profiles(
  id TEXT PRIMARY KEY, name TEXT NOT NULL, color INTEGER NOT NULL,
  ord INTEGER NOT NULL) WITHOUT ROWID;
CREATE TABLE my_list(
  profile_id TEXT NOT NULL, kind INTEGER NOT NULL, group_id TEXT NOT NULL,
  added INTEGER NOT NULL,
  PRIMARY KEY(profile_id, kind, group_id)) WITHOUT ROWID;
CREATE TABLE favorites(
  profile_id TEXT NOT NULL, group_id TEXT NOT NULL, ord INTEGER NOT NULL,
  PRIMARY KEY(profile_id, group_id)) WITHOUT ROWID;
CREATE TABLE progress(
  profile_id TEXT NOT NULL, kind INTEGER NOT NULL, group_id TEXT NOT NULL,
  season INTEGER NOT NULL DEFAULT -1, episode INTEGER NOT NULL DEFAULT -1,
  item_id TEXT NOT NULL, position INTEGER NOT NULL, duration INTEGER NOT NULL,
  finished INTEGER NOT NULL, updated INTEGER NOT NULL,
  hidden INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY(profile_id, kind, group_id, season, episode)) WITHOUT ROWID;
CREATE INDEX progress_recent ON progress(profile_id, updated DESC);
CREATE TABLE version_choice(
  profile_id TEXT NOT NULL, kind INTEGER NOT NULL, group_id TEXT NOT NULL,
  item_id TEXT NOT NULL,
  PRIMARY KEY(profile_id, kind, group_id)) WITHOUT ROWID;
CREATE TABLE corrections(
  kind INTEGER NOT NULL, group_id TEXT NOT NULL, tmdb_id INTEGER NOT NULL,
  PRIMARY KEY(kind, group_id)) WITHOUT ROWID;
CREATE TABLE recent_searches(
  profile_id TEXT NOT NULL, query TEXT NOT NULL, at INTEGER NOT NULL,
  PRIMARY KEY(profile_id, query)) WITHOUT ROWID;
CREATE TABLE downloads(
  id TEXT PRIMARY KEY, kind INTEGER NOT NULL, group_id TEXT NOT NULL,
  title TEXT NOT NULL, subtitle TEXT, season INTEGER, episode INTEGER,
  image TEXT, path TEXT NOT NULL, status TEXT NOT NULL, progress REAL NOT NULL,
  size INTEGER, created INTEGER NOT NULL) WITHOUT ROWID;
''';

const _v2 = '''
CREATE TABLE metadata(
  source_id TEXT NOT NULL, kind INTEGER NOT NULL, group_id TEXT NOT NULL,
  genres TEXT, people TEXT, directors TEXT, plot TEXT, trailer TEXT,
  backdrop TEXT, minutes INTEGER, complete INTEGER NOT NULL DEFAULT 0,
  stored INTEGER NOT NULL,
  PRIMARY KEY(source_id, kind, group_id)) WITHOUT ROWID;
CREATE INDEX metadata_stored ON metadata(source_id, stored);
CREATE TABLE feedback(
  profile_id TEXT NOT NULL, kind INTEGER NOT NULL, group_id TEXT NOT NULL,
  value INTEGER NOT NULL, updated INTEGER NOT NULL,
  PRIMARY KEY(profile_id, kind, group_id)) WITHOUT ROWID;
UPDATE sync_state SET refreshed = NULL;
''';
