import 'dart:convert';
import 'dart:math';

import 'package:sqlite3/sqlite3.dart';

import '../domain/models.dart';
import '../domain/search_ranking.dart';
import '../domain/titles.dart';
import 'catalog_importer.dart' show storeEpisodes, storeMetadata;
import 'database/schema.dart';
import 'sync/sync_store.dart';

enum TitleSort { playlist, recent, title, year, rating }

class TitleFilter {
  const TitleFilter({
    this.categoryId,
    this.year,
    this.tag,
    this.language,
    this.sort = TitleSort.playlist,
  });

  final String? categoryId;
  final int? year;
  final String? tag;
  final String? language;
  final TitleSort sort;
}

class SearchHit {
  const SearchHit(this.item, this.score);

  final CatalogItem item;
  final double score;
}

class EpisodeHit {
  const EpisodeHit(this.series, this.episode);

  final CatalogItem series;
  final Episode episode;
}

class ProgrammeHit {
  const ProgrammeHit(this.channel, this.programme);

  final CatalogItem channel;
  final Programme programme;
}

class ContinueEntry {
  const ContinueEntry(this.item, this.progress);

  final CatalogItem item;
  final WatchProgress progress;
}

class DownloadEntry {
  const DownloadEntry({
    required this.id,
    required this.kind,
    required this.groupId,
    required this.title,
    required this.path,
    required this.status,
    required this.progress,
    this.subtitle,
    this.season,
    this.episode,
    this.image,
    this.size,
    required this.created,
  });

  final String id;
  final MediaKind kind;
  final String groupId;
  final String title;
  final String? subtitle;
  final int? season;
  final int? episode;
  final String? image;
  final String path;
  final String status;
  final double progress;
  final int? size;
  final int created;

  bool get complete => status == 'complete';
}

class Library {
  Library(String path) : _db = openDatabase(path);

  final Database _db;
  late final sync = SyncStore(_db);

  static const _select =
      'SELECT i.*, t.versions FROM titles t JOIN items i '
      'ON i.source_id = t.source_id AND i.kind = t.kind AND i.id = t.item_id ';

  void close() => _db.close();

  int get _now => DateTime.now().millisecondsSinceEpoch;

  int _lastSave = 0;

  int _nextSave() => _lastSave = max(_now, _lastSave + 1);

  CatalogItem _item(Row r) {
    final tags = r['tags'] as String;
    return CatalogItem(
      sourceId: r['source_id'] as String,
      kind: MediaKind.values[r['kind'] as int],
      id: r['id'] as String,
      title: r['title'] as String,
      cleanTitle: r['clean_title'] as String,
      groupId: r['group_id'] as String,
      categoryId: r['category_id'] as String,
      image: r['image'] as String?,
      year: r['year'] as int?,
      tags: tags.isEmpty ? const [] : tags.split('|'),
      language: r['language'] as String?,
      tmdbId: r['tmdb_id'] as int?,
      added: r['added'] as int?,
      rating: (r['rating'] as num?)?.toDouble(),
      extension: r['ext'] as String?,
      link: r['link'] as String?,
      epgChannelId: r['epg_id'] as String?,
      hasArchive: r['archive'] == 1,
      versionCount: r.containsKey('versions') ? r['versions'] as int : 1,
    );
  }

  String _visible(String source) {
    final any = _db.select(
      'SELECT 1 FROM hidden_categories WHERE source_id = ? LIMIT 1',
      [source],
    );
    if (any.isEmpty) return '';
    return ' AND EXISTS(SELECT 1 FROM items v WHERE v.source_id = t.source_id '
        'AND v.kind = t.kind AND v.group_id = t.group_id AND NOT EXISTS('
        'SELECT 1 FROM hidden_categories h WHERE h.source_id = v.source_id '
        'AND h.kind = v.kind AND h.id = v.category_id)) ';
  }

  List<CatalogItem> titles(
    String source,
    MediaKind kind, {
    TitleFilter filter = const TitleFilter(),
    int limit = 60,
    int offset = 0,
  }) {
    final where = StringBuffer('WHERE t.source_id = ? AND t.kind = ?');
    final args = <Object?>[source, kind.index];
    final version = <String>[];
    final versionArgs = <Object?>[];
    if (filter.categoryId != null) {
      version.add('v.category_id = ?');
      versionArgs.add(filter.categoryId);
    }
    if (filter.tag != null) {
      version.add("instr('|' || v.tags || '|', ?) > 0");
      versionArgs.add('|${filter.tag}|');
    }
    if (filter.language != null) {
      version.add("(v.language = ? OR instr('|' || v.tags || '|', ?) > 0)");
      versionArgs
        ..add(filter.language)
        ..add('|${filter.language}|');
    }
    if (filter.year != null) {
      where.write(' AND t.year = ?');
      args.add(filter.year);
    }
    if (version.isNotEmpty) {
      where.write(
        ' AND EXISTS(SELECT 1 FROM items v WHERE v.source_id = t.source_id '
        'AND v.kind = t.kind AND v.group_id = t.group_id AND ${version.join(' AND ')})',
      );
      args.addAll(versionArgs);
    }
    where.write(_visible(source));
    final order = switch (filter.sort) {
      TitleSort.playlist => 't.ord',
      TitleSort.recent => 't.added DESC, t.ord',
      TitleSort.title => 't.norm',
      TitleSort.year => 't.year DESC, t.added DESC',
      TitleSort.rating => 't.rating DESC, t.added DESC',
    };
    return _db
        .select('$_select $where ORDER BY $order LIMIT ? OFFSET ?', [
          ...args,
          limit,
          offset,
        ])
        .map(_item)
        .toList();
  }

  int count(String source, MediaKind kind) =>
      _db.select(
            'SELECT count(*) AS c FROM titles WHERE source_id = ? AND kind = ?',
            [source, kind.index],
          ).first['c']
          as int;

  CatalogItem? title(String source, MediaKind kind, String groupId) => _db
      .select(
        '$_select WHERE t.source_id = ? AND t.kind = ? AND t.group_id = ?',
        [source, kind.index, groupId],
      )
      .map(_item)
      .firstOrNull;

  List<CatalogItem> versions(
    String source,
    MediaKind kind,
    String groupId,
  ) => _db
      .select(
        'SELECT * FROM items WHERE source_id = ? AND kind = ? AND group_id = ? ORDER BY ord',
        [source, kind.index, groupId],
      )
      .map(_item)
      .toList();

  CatalogItem? matchTmdb(
    String source,
    MediaKind kind,
    int tmdbId, {
    List<String> titles = const [],
    int? year,
  }) {
    final corrected = _db.select(
      'SELECT group_id FROM corrections WHERE kind = ? AND tmdb_id = ?',
      [kind.index, tmdbId],
    );
    for (final r in corrected) {
      final hit = title(source, kind, r['group_id'] as String);
      if (hit != null) return hit;
    }
    final byId = _db.select(
      '$_select WHERE t.source_id = ? AND t.kind = ? AND t.tmdb_id = ? LIMIT 1',
      [source, kind.index, tmdbId],
    );
    if (byId.isNotEmpty) return _item(byId.first);
    for (final name in titles) {
      final norm = normalizeText(name);
      if (norm.isEmpty) continue;
      final rows = _db.select(
        '$_select WHERE t.source_id = ? AND t.kind = ? AND t.norm = ? AND t.tmdb_id IS NULL',
        [source, kind.index, norm],
      );
      CatalogItem? undated;
      for (final r in rows) {
        final item = _item(r);
        if (item.year == null) {
          undated ??= item;
        } else if (year != null && (item.year! - year).abs() <= 1) {
          return item;
        }
      }
      if (undated != null) return undated;
    }
    return null;
  }

  List<SearchHit> search(
    String source,
    String query, {
    MediaKind? kind,
    int limit = 40,
  }) {
    final norm = normalizeText(query);
    if (norm.isEmpty) return const [];
    final words = norm.split(' ');
    final hits = <String, SearchHit>{};
    final visible = _visible(source);
    final kindSql = kind == null ? '' : ' AND t.kind = ${kind.index}';

    void collect(String table, String match, int candidates) {
      final rows = _db.select(
        'SELECT i.*, t.versions, t.norm AS tnorm FROM '
        '(SELECT rowid, rank FROM $table WHERE $table MATCH ? ORDER BY rank LIMIT $candidates) f '
        'CROSS JOIN titles t ON t.rowid = f.rowid CROSS JOIN items i ON i.source_id = t.source_id '
        'AND i.kind = t.kind AND i.id = t.item_id WHERE t.source_id = ?$kindSql$visible',
        [match, source],
      );
      for (final r in rows) {
        final item = _item(r);
        if (hits.containsKey(item.key)) continue;
        var score = scoreMatch(norm, r['tnorm'] as String);
        if (score < 40) continue;
        if (item.image != null) score += 1;
        if (item.rating != null) score += (item.rating! / 10).clamp(0, 1);
        hits[item.key] = SearchHit(item, score);
      }
    }

    collect('titles_fts', words.map((w) => '"$w"*').join(' '), 400);
    if (hits.length < 12 && norm.length >= 4) {
      final padded = norm;
      final grams = <String>{
        for (var i = 0; i + 3 <= padded.length; i++) padded.substring(i, i + 3),
      };
      collect('titles_tri', grams.map((g) => '"$g"').join(' OR '), 600);
    }
    final sorted = hits.values.toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        return byScore != 0
            ? byScore
            : (b.item.year ?? 0).compareTo(a.item.year ?? 0);
      });
    return sorted.take(limit).toList();
  }

  List<EpisodeHit> searchEpisodes(String source, String query) {
    final norm = normalizeText(query);
    if (norm.length < 3) return const [];
    final out = <EpisodeHit>[];
    for (final r in _db.select(
      "SELECT group_id, json FROM episodes WHERE source_id = ? AND norm <> '' "
      'AND instr(norm, ?) > 0 LIMIT 20',
      [source, norm],
    )) {
      final series = title(source, MediaKind.series, r['group_id'] as String);
      if (series == null) continue;
      out.add(
        EpisodeHit(series, Episode.fromJson(jsonDecode(r['json'] as String))),
      );
    }
    return out;
  }

  List<ProgrammeHit> searchProgrammes(String source, String query) {
    final norm = normalizeText(query);
    if (norm.length < 3) return const [];
    final now = _now;
    final rows = _db.select(
      'SELECT * FROM programmes WHERE source_id = ? AND stop > ? AND start < ? '
      'AND instr(norm, ?) > 0 ORDER BY start LIMIT 40',
      [source, now, now + const Duration(days: 3).inMilliseconds, norm],
    );
    final out = <ProgrammeHit>[];
    for (final r in rows) {
      final channel = _db.select(
        '$_select WHERE t.source_id = ? AND t.kind = ? AND lower(i.epg_id) = ? LIMIT 1',
        [source, MediaKind.channel.index, r['epg_id']],
      );
      if (channel.isEmpty) continue;
      out.add(ProgrammeHit(_item(channel.first), _programme(r)));
      if (out.length == 20) break;
    }
    return out;
  }

  List<Category> categories(
    String source,
    MediaKind kind, {
    bool includeHidden = false,
  }) => _db
      .select(
        'SELECT c.*, h.id IS NOT NULL AS hidden FROM categories c LEFT JOIN hidden_categories h '
        'ON h.source_id = c.source_id AND h.kind = c.kind AND h.id = c.id '
        'WHERE c.source_id = ? AND c.kind = ? ORDER BY c.ord',
        [source, kind.index],
      )
      .where((r) => includeHidden || r['hidden'] == 0)
      .map(
        (r) => Category(
          id: r['id'] as String,
          kind: kind,
          name: r['name'] as String,
          hidden: r['hidden'] == 1,
          sortOrder: r['ord'] as int,
        ),
      )
      .toList();

  void setCategoryHidden(String source, Category c, bool hidden) => _db.execute(
    hidden
        ? 'INSERT OR IGNORE INTO hidden_categories VALUES(?,?,?)'
        : 'DELETE FROM hidden_categories WHERE source_id = ? AND kind = ? AND id = ?',
    [source, c.kind.index, c.id],
  );

  List<Episode> episodes(String source, String seriesId) =>
      _db
          .select(
            'SELECT json FROM episodes WHERE source_id = ? AND series_id = ?',
            [source, seriesId],
          )
          .map((r) => Episode.fromJson(jsonDecode(r['json'] as String)))
          .toList()
        ..sort(
          (a, b) => a.season != b.season
              ? a.season.compareTo(b.season)
              : a.number.compareTo(b.number),
        );

  void saveEpisodes(CatalogItem series, List<Episode> episodes) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      storeEpisodes(_db, series.sourceId, series.id, series.groupId, episodes);
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  Programme _programme(Row r) => Programme(
    channelId: r['epg_id'] as String,
    title: r['title'] as String,
    description: r['description'] as String?,
    start: DateTime.fromMillisecondsSinceEpoch(r['start'] as int),
    stop: DateTime.fromMillisecondsSinceEpoch(r['stop'] as int),
  );

  List<Programme> programmes(
    String source,
    String epgId,
    DateTime from,
    DateTime to,
  ) => _db
      .select(
        'SELECT * FROM programmes WHERE source_id = ? AND epg_id = ? AND stop > ? AND start < ? ORDER BY start',
        [
          source,
          epgId.toLowerCase(),
          from.millisecondsSinceEpoch,
          to.millisecondsSinceEpoch,
        ],
      )
      .map(_programme)
      .toList();

  Programme? nowPlaying(String source, CatalogItem channel) {
    final id = channel.epgChannelId;
    if (id == null) return null;
    final now = DateTime.now();
    return programmes(
      source,
      id,
      now,
      now.add(const Duration(milliseconds: 1)),
    ).firstOrNull;
  }

  ({DateTime? refreshed, DateTime? guide, String? epgUrl}) syncState(
    String source,
  ) {
    final r = _db.select('SELECT * FROM sync_state WHERE source_id = ?', [
      source,
    ]).firstOrNull;
    DateTime? at(Object? v) =>
        v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
    return (
      refreshed: at(r?['refreshed']),
      guide: at(r?['epg_refreshed']),
      epgUrl: r?['epg_url'] as String?,
    );
  }

  void removeSource(String source) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      for (final table in ['titles_fts', 'titles_tri']) {
        _db.execute(
          "INSERT INTO $table($table, rowid, norm) SELECT 'delete', rowid, norm FROM titles WHERE source_id = ?",
          [source],
        );
      }
      for (final table in [
        'titles',
        'items',
        'categories',
        'hidden_categories',
        'episodes',
        'programmes',
        'sync_state',
        'metadata',
      ]) {
        _db.execute('DELETE FROM $table WHERE source_id = ?', [source]);
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  String? cached(String key, Duration maxAge) =>
      _db.select('SELECT json FROM cache WHERE key = ? AND stored > ?', [
            key,
            _now - maxAge.inMilliseconds,
          ]).firstOrNull?['json']
          as String?;

  void cache(String key, String json) => _db.execute(
    'INSERT OR REPLACE INTO cache VALUES(?,?,?)',
    [key, json, _now],
  );

  void clearCache() => _db.execute('DELETE FROM cache');

  List<Profile> profiles() => _db
      .select(
        'SELECT p.*, s.source FROM profiles p '
        'LEFT JOIN profile_source s ON s.profile_id = p.id ORDER BY p.ord',
      )
      .map(
        (r) => Profile(
          id: r['id'] as String,
          name: r['name'] as String,
          color: r['color'] as int,
          source: r['source'] as String?,
        ),
      )
      .toList();

  void saveProfile(Profile p) {
    if (p.source case final source?) sync.own(p.id, source);
    _db.execute(
      'INSERT INTO profiles VALUES(?,?,?,(SELECT coalesce(max(ord),0)+1 FROM profiles)) '
      'ON CONFLICT(id) DO UPDATE SET name = excluded.name, color = excluded.color',
      [p.id, p.name, p.color],
    );
  }

  Profile giveSource(Profile p, String source) {
    final next = Profile(
      id: p.source == null || p.source == source ? p.id : newId(),
      name: p.name,
      color: p.color,
      source: source,
    );
    saveProfile(next);
    if (next.id != p.id) sync.replaceProfile(p.id, next.id);
    return next;
  }

  void deleteProfile(String id) {
    for (final table in [
      'my_list',
      'favorites',
      'progress',
      'version_choice',
      'recent_searches',
      'feedback',
    ]) {
      _db.execute('DELETE FROM $table WHERE profile_id = ?', [id]);
    }
    _db.execute('DELETE FROM profiles WHERE id = ?', [id]);
  }

  bool inMyList(String profile, CatalogItem item) => _db.select(
    'SELECT 1 FROM my_list WHERE profile_id = ? AND kind = ? AND group_id = ?',
    [profile, item.kind.index, item.groupId],
  ).isNotEmpty;

  void setMyList(String profile, CatalogItem item, bool value) => value
      ? _db.execute('INSERT OR REPLACE INTO my_list VALUES(?,?,?,?)', [
          profile,
          item.kind.index,
          item.groupId,
          _now,
        ])
      : _db.execute(
          'DELETE FROM my_list WHERE profile_id = ? AND kind = ? AND group_id = ?',
          [profile, item.kind.index, item.groupId],
        );

  List<CatalogItem> myList(String source, String profile) => _db
      .select(
        '$_select JOIN my_list m ON m.kind = t.kind AND m.group_id = t.group_id '
        'WHERE t.source_id = ? AND m.profile_id = ? ORDER BY m.added DESC',
        [source, profile],
      )
      .map(_item)
      .toList();

  bool isFavorite(String profile, String groupId) => _db.select(
    'SELECT 1 FROM favorites WHERE profile_id = ? AND group_id = ?',
    [profile, groupId],
  ).isNotEmpty;

  void setFavorite(String profile, String groupId, bool value) => value
      ? _db.execute(
          'INSERT OR IGNORE INTO favorites VALUES(?,?,(SELECT coalesce(max(ord),0)+1 FROM favorites))',
          [profile, groupId],
        )
      : _db.execute(
          'DELETE FROM favorites WHERE profile_id = ? AND group_id = ?',
          [profile, groupId],
        );

  void orderFavorites(String profile, List<String> groupIds) {
    for (var i = 0; i < groupIds.length; i++) {
      _db.execute(
        'UPDATE favorites SET ord = ? WHERE profile_id = ? AND group_id = ?',
        [i, profile, groupIds[i]],
      );
    }
  }

  List<CatalogItem> favorites(String source, String profile) => _db
      .select(
        '$_select JOIN favorites m ON m.group_id = t.group_id '
        'WHERE t.source_id = ? AND t.kind = ? AND m.profile_id = ? ORDER BY m.ord',
        [source, MediaKind.channel.index, profile],
      )
      .map(_item)
      .toList();

  void saveProgress(
    String profile,
    CatalogItem item, {
    int? season,
    int? episode,
    required Duration position,
    required Duration duration,
    bool? finished,
  }) {
    final done =
        finished ??
        (duration.inSeconds > 0 &&
            (duration - position).inSeconds <
                (duration.inSeconds * 0.07).clamp(20, 480));
    _db.execute(
      'INSERT OR REPLACE INTO progress VALUES(?,?,?,?,?,?,?,?,?,?,0)',
      [
        profile,
        item.kind.index,
        item.groupId,
        season ?? -1,
        episode ?? -1,
        item.id,
        position.inMilliseconds,
        duration.inMilliseconds,
        done ? 1 : 0,
        _nextSave(),
      ],
    );
  }

  WatchProgress _progress(Row r) => WatchProgress(
    key: '${MediaKind.values[r['kind'] as int].name}:${r['group_id']}',
    kind: MediaKind.values[r['kind'] as int],
    itemId: r['item_id'] as String,
    positionMs: r['position'] as int,
    durationMs: r['duration'] as int,
    updatedAt: r['updated'] as int,
    season: r['season'] == -1 ? null : r['season'] as int,
    episode: r['episode'] == -1 ? null : r['episode'] as int,
    finished: r['finished'] == 1,
  );

  List<WatchProgress> progressFor(String profile, CatalogItem item) => _db
      .select(
        'SELECT * FROM progress WHERE profile_id = ? AND kind = ? AND group_id = ? ORDER BY updated DESC',
        [profile, item.kind.index, item.groupId],
      )
      .map(_progress)
      .toList();

  void clearProgress(
    String profile,
    CatalogItem item, {
    int? season,
    int? episode,
  }) => _db.execute(
    'DELETE FROM progress WHERE profile_id = ? AND kind = ? AND group_id = ? AND season = ? AND episode = ?',
    [profile, item.kind.index, item.groupId, season ?? -1, episode ?? -1],
  );

  void hideFromHistory(String profile, CatalogItem item) => _db.execute(
    'UPDATE progress SET hidden = 1 WHERE profile_id = ? AND kind = ? AND group_id = ?',
    [profile, item.kind.index, item.groupId],
  );

  List<ContinueEntry> _history(
    String source,
    String profile,
    bool Function(WatchProgress) keep,
  ) {
    final out = <ContinueEntry>[];
    final seen = <String>{};
    for (final r in _db.select(
      'SELECT * FROM progress WHERE profile_id = ? AND hidden = 0 AND kind <> ? ORDER BY updated DESC LIMIT 400',
      [profile, MediaKind.channel.index],
    )) {
      final p = _progress(r);
      if (!seen.add(p.key) || !keep(p)) continue;
      final item = title(source, p.kind, r['group_id'] as String);
      if (item != null) out.add(ContinueEntry(item, p));
      if (out.length == 30) break;
    }
    return out;
  }

  List<ContinueEntry> continueWatching(String source, String profile) =>
      _history(
        source,
        profile,
        (p) => p.kind == MediaKind.series
            ? !p.finished || _hasNextEpisode(source, p)
            : !p.finished && p.positionMs > 30000,
      );

  bool _hasNextEpisode(String source, WatchProgress p) => _db.select(
    'SELECT 1 FROM episodes WHERE source_id = ? AND group_id = ? '
    'AND (season > ? OR (season = ? AND number > ?)) LIMIT 1',
    [
      source,
      p.key.substring('series:'.length),
      p.season ?? 0,
      p.season ?? 0,
      p.episode ?? 0,
    ],
  ).isNotEmpty;

  List<ContinueEntry> watchAgain(String source, String profile) =>
      _history(source, profile, (p) => p.finished);

  TitleMetadata? metadata(CatalogItem item) {
    final r = _db.select(
      'SELECT * FROM metadata WHERE source_id = ? AND kind = ? AND group_id = ?',
      [item.sourceId, item.kind.index, item.groupId],
    ).firstOrNull;
    return r == null
        ? null
        : TitleMetadata(
            genres: r['genres'] as String?,
            cast: splitNames(r['people']),
            directors: splitNames(r['directors']),
            plot: r['plot'] as String?,
            trailer: r['trailer'] as String?,
            backdrop: r['backdrop'] as String?,
            minutes: r['minutes'] as int?,
            complete: r['complete'] == 1,
          );
  }

  void saveMetadata(List<(CatalogItem, TitleMetadata)> rows) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      storeMetadata(_db, [
        for (final (i, m) in rows) (i.sourceId, i.kind.index, i.groupId, m),
      ]);
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  static const _engaged =
      '(EXISTS(SELECT 1 FROM progress p WHERE p.kind = t.kind AND p.group_id = t.group_id) '
      'OR EXISTS(SELECT 1 FROM my_list l WHERE l.kind = t.kind AND l.group_id = t.group_id) '
      'OR EXISTS(SELECT 1 FROM feedback f WHERE f.kind = t.kind AND f.group_id = t.group_id))';
  static const _incomplete =
      'NOT EXISTS(SELECT 1 FROM metadata m WHERE m.source_id = t.source_id '
      'AND m.kind = t.kind AND m.group_id = t.group_id AND m.complete = 1)';

  List<CatalogItem> missingMetadata(
    String source, {
    bool engagedOnly = false,
    CatalogItem? near,
    int limit = 200,
  }) => _db
      .select(
        '$_select WHERE t.source_id = ? AND t.kind = ? AND $_incomplete '
        '${engagedOnly ? 'AND $_engaged ' : ''}'
        '${near == null ? '' : 'AND i.category_id = ? '}'
        'ORDER BY ${near == null ? '' : 'abs(coalesce(t.year, 1900) - ?), '}'
        '$_engaged DESC, min(t.versions, 4) DESC, '
        'coalesce(t.rating, 0) BETWEEN 6 AND 9 DESC, t.added DESC LIMIT ?',
        [
          source,
          MediaKind.movie.index,
          if (near != null) ...[near.categoryId, near.year ?? 2015],
          limit,
        ],
      )
      .map(_item)
      .toList();

  ({int done, int total}) metadataProgress(String source) {
    final r = _db.select(
      'SELECT count(*) AS total, coalesce(sum(NOT ($_incomplete)), 0) AS done '
      'FROM titles t WHERE t.source_id = ? AND t.kind IN (0, 1)',
      [source],
    ).first;
    return (done: r['done'] as int, total: r['total'] as int);
  }

  List<CatalogItem> withPerson(String source, String name) => _db
      .select(
        '$_select JOIN metadata m ON m.source_id = t.source_id '
        'AND m.kind = t.kind AND m.group_id = t.group_id '
        'WHERE t.source_id = ? AND (instr(lower(m.people), ?) > 0 '
        'OR instr(lower(m.directors), ?) > 0) ${_visible(source)}'
        'ORDER BY t.year DESC LIMIT 200',
        [source, _personKey(name), _personKey(name)],
      )
      .map(_item)
      .toList();

  static String _personKey(String name) =>
      '|${name.replaceAllMapped(RegExp('[A-Z]'), (m) => m[0]!.toLowerCase())}|';

  int? feedback(String profile, CatalogItem item) =>
      _db.select(
            'SELECT value FROM feedback WHERE profile_id = ? AND kind = ? AND group_id = ?',
            [profile, item.kind.index, item.groupId],
          ).firstOrNull?['value']
          as int?;

  void setFeedback(String profile, CatalogItem item, int? value) =>
      value == null
      ? _db.execute(
          'DELETE FROM feedback WHERE profile_id = ? AND kind = ? AND group_id = ?',
          [profile, item.kind.index, item.groupId],
        )
      : _db.execute('INSERT OR REPLACE INTO feedback VALUES(?,?,?,?,?)', [
          profile,
          item.kind.index,
          item.groupId,
          value,
          _now,
        ]);

  String? versionChoice(String profile, CatalogItem item) =>
      _db.select(
            'SELECT item_id FROM version_choice WHERE profile_id = ? AND kind = ? AND group_id = ?',
            [profile, item.kind.index, item.groupId],
          ).firstOrNull?['item_id']
          as String?;

  void chooseVersion(String profile, CatalogItem item) => _db.execute(
    'INSERT OR REPLACE INTO version_choice VALUES(?,?,?,?)',
    [profile, item.kind.index, item.groupId, item.id],
  );

  int? correction(CatalogItem item) =>
      _db.select(
            'SELECT tmdb_id FROM corrections WHERE kind = ? AND group_id = ?',
            [item.kind.index, item.groupId],
          ).firstOrNull?['tmdb_id']
          as int?;

  void setCorrection(CatalogItem item, int? tmdbId) => tmdbId == null
      ? _db.execute('DELETE FROM corrections WHERE kind = ? AND group_id = ?', [
          item.kind.index,
          item.groupId,
        ])
      : _db.execute('INSERT OR REPLACE INTO corrections VALUES(?,?,?)', [
          item.kind.index,
          item.groupId,
          tmdbId,
        ]);

  List<String> recentSearches(String profile) => _db
      .select(
        'SELECT query FROM recent_searches WHERE profile_id = ? ORDER BY at DESC LIMIT 10',
        [profile],
      )
      .map((r) => r['query'] as String)
      .toList();

  void addRecentSearch(String profile, String query) => _db.execute(
    'INSERT OR REPLACE INTO recent_searches VALUES(?,?,?)',
    [profile, query.trim(), _now],
  );

  void clearRecentSearches(String profile) => _db.execute(
    'DELETE FROM recent_searches WHERE profile_id = ?',
    [profile],
  );

  List<DownloadEntry> downloads() => _db
      .select('SELECT * FROM downloads ORDER BY created DESC')
      .map(
        (r) => DownloadEntry(
          id: r['id'] as String,
          kind: MediaKind.values[r['kind'] as int],
          groupId: r['group_id'] as String,
          title: r['title'] as String,
          subtitle: r['subtitle'] as String?,
          season: r['season'] as int?,
          episode: r['episode'] as int?,
          image: r['image'] as String?,
          path: r['path'] as String,
          status: r['status'] as String,
          progress: (r['progress'] as num).toDouble(),
          size: r['size'] as int?,
          created: r['created'] as int,
        ),
      )
      .toList();

  void saveDownload(DownloadEntry d) => _db.execute(
    'INSERT OR REPLACE INTO downloads VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)',
    [
      d.id,
      d.kind.index,
      d.groupId,
      d.title,
      d.subtitle,
      d.season,
      d.episode,
      d.image,
      d.path,
      d.status,
      d.progress,
      d.size,
      d.created,
    ],
  );

  void updateDownload(
    String id, {
    String? status,
    double? progress,
    int? size,
  }) => _db.execute(
    'UPDATE downloads SET status = coalesce(?, status), progress = coalesce(?, progress), size = coalesce(?, size) WHERE id = ?',
    [status, progress, size, id],
  );

  void deleteDownload(String id) =>
      _db.execute('DELETE FROM downloads WHERE id = ?', [id]);
}

List<String> splitNames(Object? value) => value is String
    ? [
        for (final n in value.split('|'))
          if (n.isNotEmpty) n,
      ]
    : const [];
