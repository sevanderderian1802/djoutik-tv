import 'dart:convert';

import '../domain/models.dart';
import '../domain/titles.dart';
import 'json_read.dart';
import 'library.dart';
import 'net/http_gateway.dart';
import 'wikidata.dart';

String stillKey(int season, int number) => '$season:$number';

class EpisodeStills {
  const EpisodeStills(this.http, this.library);

  final HttpGateway http;
  final Library library;

  Future<Map<String, String>> find(CatalogItem series) async {
    final cacheKey = 'stills:${series.tmdbId ?? series.groupId}';
    final saved = library.cached(cacheKey, const Duration(days: 3));
    if (saved != null) return _decode(saved);
    try {
      final show = await _byId(series) ?? await _byName(series);
      final found = show == null
          ? const <String, String>{}
          : parseStills(
              await _get(Uri.https('api.tvmaze.com', '/shows/$show/episodes')),
            );
      library.cache(cacheKey, jsonEncode(found));
      return found;
    } on SourceException {
      return _decode(library.cached(cacheKey, const Duration(days: 3650)));
    } on FormatException {
      return _decode(library.cached(cacheKey, const Duration(days: 3650)));
    }
  }

  static Map<String, String> _decode(String? json) => json == null
      ? const {}
      : (jsonDecode(json) as Map<String, dynamic>).cast<String, String>();

  Future<Object?> _get(Uri uri) async =>
      jsonDecode(utf8.decode(await http.bytes(uri)));

  Future<Object?> _lookup(String site, String id) async {
    try {
      return await _get(
        Uri.https('api.tvmaze.com', '/lookup/shows', {site: id}),
      );
    } on SourceException catch (e) {
      if (e.detail == 'HTTP 404') return null;
      rethrow;
    }
  }

  Future<int?> _byId(CatalogItem series) async {
    try {
      final known = await Wikidata(http, library).find(series);
      if (known.tvmaze != null) return known.tvmaze;
      for (final (site, id) in [
        ('imdb', known.imdb),
        ('thetvdb', known.tvdb),
      ]) {
        if (id == null) continue;
        final show = readInt(readMap(await _lookup(site, id))['id']);
        if (show != null) return show;
      }
      return null;
    } on SourceException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<int?> _byName(CatalogItem series) async {
    final name = series.cleanTitle
        .replaceFirst(RegExp(r'\s*\([^)]*\)\s*$'), '')
        .trim();
    if (name.isEmpty) return null;
    return matchShow(
      name,
      series.year,
      await _get(Uri.https('api.tvmaze.com', '/search/shows', {'q': name})),
    );
  }
}

int? matchShow(String name, int? year, Object? results) {
  final wanted = normalizeText(name);
  if (wanted.isEmpty) return null;
  for (final r in readMaps(results)) {
    final show = readMap(r['show']);
    if (normalizeText(readString(show['name']) ?? '') != wanted) continue;
    final premiered = int.tryParse(
      (readString(show['premiered']) ?? '').split('-').first,
    );
    if (year != null && (premiered == null || (premiered - year).abs() > 1)) {
      continue;
    }
    return readInt(show['id']);
  }
  return null;
}

Map<String, String> parseStills(Object? json) {
  final out = <String, String>{};
  for (final e in readMaps(json)) {
    final season = readInt(e['season']);
    final number = readInt(e['number']);
    final image = readMap(e['image']);
    final url = readImage(image['original']) ?? readImage(image['medium']);
    if (season != null && number != null && url != null) {
      out[stillKey(season, number)] = url;
    }
  }
  return out;
}
