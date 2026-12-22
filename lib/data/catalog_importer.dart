import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../domain/models.dart';
import '../domain/titles.dart';
import 'database/schema.dart';
import 'epg/xmltv.dart';
import 'm3u/m3u_parser.dart';
import 'net/http_gateway.dart';
import 'xtream/xtream_api.dart';

enum ImportStage { connecting, channels, movies, series, saving, done }

class ImportCounts {
  const ImportCounts(this.movies, this.series, this.channels);

  final int movies;
  final int series;
  final int channels;
}

class CatalogImporter {
  CatalogImporter({required this.databasePath, required this.userAgent});

  final String databasePath;
  final String userAgent;

  Future<ImportCounts> refresh(
    PlaylistSource source, {
    void Function(ImportStage stage)? onStage,
  }) async {
    final gateway = HttpGateway(userAgent: userAgent);
    try {
      onStage?.call(ImportStage.connecting);
      if (source.type == SourceType.m3u) {
        final uri = Uri.parse(source.m3uUrl);
        final bytes = uri.scheme == 'file'
            ? await File.fromUri(uri).readAsBytes()
            : await gateway.bytes(uri);
        onStage?.call(ImportStage.saving);
        final result = await _inIsolate(_M3uJob(databasePath, source, bytes));
        onStage?.call(ImportStage.done);
        return result;
      }
      final api = XtreamApi(source, gateway);
      final account = await api.account();
      if (!account.active) {
        throw SourceException(SourceFailure.credentials, account.status ?? '');
      }
      final raw = <MediaKind, (Uint8List, Uint8List)>{};
      for (final (kind, stage) in [
        (MediaKind.channel, ImportStage.channels),
        (MediaKind.movie, ImportStage.movies),
        (MediaKind.series, ImportStage.series),
      ]) {
        onStage?.call(stage);
        final categories = await api.rawCategories(kind);
        raw[kind] = (categories, await api.rawItems(kind));
      }
      onStage?.call(ImportStage.saving);
      final result = await _inIsolate(_XtreamJob(databasePath, source, raw));
      onStage?.call(ImportStage.done);
      return result;
    } finally {
      gateway.close();
    }
  }

  Future<int> refreshGuide(PlaylistSource source, {String? epgUrl}) async {
    final gateway = HttpGateway(userAgent: userAgent);
    final file = File(
      '${Directory.systemTemp.path}/djoutik_epg_${source.id}.tmp',
    );
    try {
      final Uri uri;
      if (source.type == SourceType.xtream) {
        uri = XtreamApi(source, gateway).epgUri;
      } else {
        final url = source.epgUrl.isNotEmpty ? source.epgUrl : epgUrl;
        if (url == null || url.isEmpty) return 0;
        uri = Uri.parse(url);
      }
      final response = await gateway.open(uri);
      final sink = file.openWrite();
      try {
        await sink.addStream(
          response.stream.timeout(const Duration(seconds: 60)),
        );
      } finally {
        await sink.close();
      }
      final path = file.path;
      final database = databasePath;
      final sourceId = source.id;
      return await Isolate.run(() => importXmltv(database, sourceId, path));
    } on TimeoutException {
      throw const SourceException(SourceFailure.timeout);
    } finally {
      gateway.close();
      if (file.existsSync()) file.deleteSync();
    }
  }
}

sealed class _Job {
  const _Job(this.path, this.source);

  final String path;
  final PlaylistSource source;
}

class _M3uJob extends _Job {
  const _M3uJob(super.path, super.source, this.bytes);

  final Uint8List bytes;
}

class _XtreamJob extends _Job {
  const _XtreamJob(super.path, super.source, this.raw);

  final Map<MediaKind, (Uint8List, Uint8List)> raw;
}

Future<ImportCounts> _inIsolate(_Job job) => Isolate.run(() {
  final db = openDatabase(job.path);
  try {
    switch (job) {
      case _M3uJob():
        final text = utf8.decode(job.bytes, allowMalformed: true);
        if (!text.contains('#EXTINF')) {
          throw const SourceException(SourceFailure.format);
        }
        final m3u = parseM3u(job.source.id, text);
        return storeCatalog(
          db,
          job.source.id,
          m3u.items,
          m3u.categories,
          episodes: m3u.episodes,
          epgUrl: m3u.epgUrl,
        );
      case _XtreamJob():
        final items = <CatalogItem>[];
        final categories = <Category>[];
        final metadata = <String, TitleMetadata>{};
        job.raw.forEach((kind, value) {
          categories.addAll(parseCategories(kind, decodeJson(value.$1)));
          final json = decodeJson(value.$2);
          items.addAll(parseItems(job.source.id, kind, json));
          metadata.addAll(parseListMetadata(kind, json));
        });
        return storeCatalog(
          db,
          job.source.id,
          items,
          categories,
          metadata: metadata,
        );
    }
  } finally {
    db.close();
  }
});

ImportCounts storeCatalog(
  Database db,
  String sourceId,
  List<CatalogItem> items,
  List<Category> categories, {
  Map<String, List<Episode>> episodes = const {},
  Map<String, TitleMetadata> metadata = const {},
  String? epgUrl,
}) {
  if (items.isEmpty) throw const SourceException(SourceFailure.empty);
  _linkUnidentifiedVersions(items);
  db.execute('BEGIN IMMEDIATE');
  try {
    db.execute(
      "INSERT INTO titles_fts(titles_fts, rowid, norm) SELECT 'delete', rowid, norm FROM titles WHERE source_id = ?",
      [sourceId],
    );
    db.execute(
      "INSERT INTO titles_tri(titles_tri, rowid, norm) SELECT 'delete', rowid, norm FROM titles WHERE source_id = ?",
      [sourceId],
    );
    for (final table in ['titles', 'items', 'categories']) {
      db.execute('DELETE FROM $table WHERE source_id = ?', [sourceId]);
    }
    final category = db.prepare(
      'INSERT OR REPLACE INTO categories VALUES(?,?,?,?,?)',
    );
    for (final c in categories) {
      category.execute([sourceId, c.kind.index, c.id, c.name, c.sortOrder]);
    }
    category.close();

    final item = db.prepare(
      'INSERT OR REPLACE INTO items VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
    );
    final groups = <String, List<int>>{};
    for (var i = 0; i < items.length; i++) {
      final e = items[i];
      item.execute([
        sourceId,
        e.kind.index,
        e.id,
        e.title,
        e.cleanTitle,
        e.groupId,
        e.categoryId,
        e.image,
        e.year,
        e.tags.join('|'),
        e.language,
        e.tmdbId,
        e.added,
        e.rating,
        e.extension,
        e.link,
        e.epgChannelId,
        e.hasArchive ? 1 : 0,
        i,
      ]);
      (groups['${e.kind.index}:${e.groupId}'] ??= []).add(i);
    }
    item.close();

    final title = db.prepare(
      'INSERT INTO titles(source_id,kind,group_id,item_id,norm,year,tmdb_id,added,rating,versions,ord) VALUES(?,?,?,?,?,?,?,?,?,?,?)',
    );
    for (final indices in groups.values) {
      var best = items[indices.first];
      int? added;
      final names = <String>{};
      for (final i in indices) {
        final e = items[i];
        if (best.image == null && e.image != null) best = e;
        if (e.added != null && (added == null || e.added! > added)) {
          added = e.added;
        }
        if (names.length < 4) names.add(normalizeText(e.cleanTitle));
      }
      title.execute([
        sourceId,
        best.kind.index,
        best.groupId,
        best.id,
        names.join(' / '),
        best.year,
        best.tmdbId,
        added,
        best.rating,
        indices.length,
        indices.first,
      ]);
    }
    title.close();
    for (final table in ['titles_fts', 'titles_tri']) {
      db.execute(
        'INSERT INTO $table(rowid, norm) SELECT rowid, norm FROM titles WHERE source_id = ?',
        [sourceId],
      );
    }

    storeMetadata(db, [
      for (final e in items)
        if (metadata['${e.kind.index}:${e.id}'] case final data?)
          (sourceId, e.kind.index, e.groupId, data),
    ]);

    if (episodes.isNotEmpty) {
      db.execute('DELETE FROM episodes WHERE source_id = ?', [sourceId]);
      final byId = {
        for (final e in items)
          if (e.kind == MediaKind.series) e.id: e.groupId,
      };
      episodes.forEach(
        (id, list) => storeEpisodes(db, sourceId, id, byId[id]!, list),
      );
    }
    db.execute(
      'INSERT INTO sync_state(source_id, refreshed, epg_url) VALUES(?,?,?) '
      'ON CONFLICT(source_id) DO UPDATE SET refreshed = excluded.refreshed, epg_url = excluded.epg_url',
      [sourceId, DateTime.now().millisecondsSinceEpoch, epgUrl],
    );
    db.execute('COMMIT');
    int count(MediaKind k) =>
        groups.keys.where((g) => g.startsWith('${k.index}:')).length;
    return ImportCounts(
      count(MediaKind.movie),
      count(MediaKind.series),
      count(MediaKind.channel),
    );
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}

void _linkUnidentifiedVersions(List<CatalogItem> items) {
  final known = <String, String?>{};
  String key(CatalogItem e) =>
      '${e.kind.index}:${normalizeText(e.cleanTitle)}|${e.year ?? ''}';
  for (final e in items) {
    if (e.tmdbId == null) continue;
    final k = key(e);
    known[k] = known.containsKey(k) && known[k] != e.groupId ? null : e.groupId;
  }
  for (var i = 0; i < items.length; i++) {
    final e = items[i];
    if (e.kind == MediaKind.channel || e.tmdbId != null || e.year == null) {
      continue;
    }
    final group = known[key(e)];
    if (group == null) continue;
    items[i] = CatalogItem(
      sourceId: e.sourceId,
      kind: e.kind,
      id: e.id,
      title: e.title,
      cleanTitle: e.cleanTitle,
      groupId: group,
      categoryId: e.categoryId,
      image: e.image,
      year: e.year,
      tags: e.tags,
      language: e.language,
      tmdbId: int.parse(group.substring(5)),
      added: e.added,
      rating: e.rating,
      extension: e.extension,
      link: e.link,
    );
  }
}

void storeEpisodes(
  Database db,
  String sourceId,
  String seriesId,
  String groupId,
  List<Episode> episodes,
) {
  db.execute('DELETE FROM episodes WHERE source_id = ? AND series_id = ?', [
    sourceId,
    seriesId,
  ]);
  final statement = db.prepare(
    'INSERT OR REPLACE INTO episodes VALUES(?,?,?,?,?,?,?,?,?)',
  );
  for (final e in episodes) {
    statement.execute([
      sourceId,
      seriesId,
      groupId,
      e.id,
      e.season,
      e.number,
      e.title,
      normalizeText(e.title),
      jsonEncode(e.toJson()),
    ]);
  }
  statement.close();
}

void storeMetadata(
  Database db,
  List<(String source, int kind, String group, TitleMetadata data)> rows,
) {
  if (rows.isEmpty) return;
  final stored = DateTime.now().millisecondsSinceEpoch;
  final statement = db.prepare(
    'INSERT INTO metadata VALUES(?,?,?,?,?,?,?,?,?,?,?,?) '
    'ON CONFLICT(source_id, kind, group_id) DO UPDATE SET '
    'genres = coalesce(excluded.genres, genres), '
    'people = coalesce(excluded.people, people), '
    'directors = coalesce(excluded.directors, directors), '
    'plot = coalesce(excluded.plot, plot), '
    'trailer = coalesce(excluded.trailer, trailer), '
    'backdrop = coalesce(excluded.backdrop, backdrop), '
    'minutes = coalesce(excluded.minutes, minutes), '
    'complete = max(excluded.complete, complete), stored = excluded.stored',
  );
  String? list(List<String> values) =>
      values.isEmpty ? null : '|${values.join('|')}|';
  for (final (source, kind, group, m) in rows) {
    statement.execute([
      source,
      kind,
      group,
      m.genres,
      list(m.cast),
      list(m.directors),
      m.plot,
      m.trailer,
      m.backdrop,
      m.minutes,
      m.complete ? 1 : 0,
      stored,
    ]);
  }
  statement.close();
}
