import 'dart:convert';

import '../domain/models.dart';
import 'json_read.dart';
import 'library.dart';
import 'net/http_gateway.dart';

class KnownTitle {
  const KnownTitle({this.names = const [], this.tvmaze, this.imdb, this.tvdb});

  final List<String> names;
  final int? tvmaze;
  final String? imdb;
  final String? tvdb;

  Map<String, Object?> toJson() => {
    'names': names,
    'tvmaze': tvmaze,
    'imdb': imdb,
    'tvdb': tvdb,
  };

  factory KnownTitle.fromJson(Map<String, dynamic> j) => KnownTitle(
    names: (j['names'] as List).cast<String>(),
    tvmaze: j['tvmaze'] as int?,
    imdb: j['imdb'] as String?,
    tvdb: j['tvdb'] as String?,
  );
}

class Wikidata {
  const Wikidata(
    this.http,
    this.library, {
    this.pause = const Duration(seconds: 6),
  });

  final HttpGateway http;
  final Library library;
  final Duration pause;

  Future<List<int>> _bytes(Uri uri) async {
    try {
      return await http.bytes(uri);
    } on SourceException catch (e) {
      if (e.detail != 'HTTP 429') rethrow;
      await Future<void>.delayed(pause);
      return http.bytes(uri);
    }
  }

  Future<Map<String, dynamic>> _get(Map<String, String> query) async => readMap(
    jsonDecode(
      utf8.decode(
        await _bytes(
          Uri.https('www.wikidata.org', '/w/api.php', {
            'format': 'json',
            ...query,
          }),
        ),
      ),
    ),
  );

  Future<KnownTitle> find(CatalogItem item) async {
    final tmdb = item.tmdbId;
    if (tmdb == null || item.kind == MediaKind.channel) {
      return const KnownTitle();
    }
    final cacheKey = 'wikidata:${item.kind.name}:$tmdb';
    final saved = library.cached(cacheKey, const Duration(days: 30));
    if (saved != null) return KnownTitle.fromJson(readMap(jsonDecode(saved)));
    final property = item.kind == MediaKind.movie ? 'P4947' : 'P4983';
    final hits = await _get({
      'action': 'query',
      'list': 'search',
      'srlimit': '1',
      'srsearch': 'haswbstatement:$property=$tmdb',
    });
    if (hits['query'] == null) throw const FormatException('No answer');
    final entity = readString(
      readMaps(readMap(hits['query'])['search']).firstOrNull?['title'],
    );
    var known = const KnownTitle();
    if (entity != null) {
      final json = await _get({
        'action': 'wbgetentities',
        'props': 'claims|labels|aliases',
        'languages': 'en|fr|mul',
        'ids': entity,
      });
      if (json['entities'] == null) throw const FormatException('No answer');
      known = parseEntity(readMap(readMap(json['entities'])[entity]));
    }
    library.cache(cacheKey, jsonEncode(known.toJson()));
    return known;
  }
}

KnownTitle parseEntity(Map<String, dynamic> entity) {
  final claims = readMap(entity['claims']);
  Iterable<Object?> values(String property) => readMaps(
    claims[property],
  ).map((c) => readMap(readMap(c['mainsnak'])['datavalue'])['value']);
  String? id(String property) =>
      values(property).map(readString).nonNulls.firstOrNull;
  return KnownTitle(
    names: {
      for (final l in readMap(entity['labels']).values)
        ?readString(readMap(l)['value']),
      for (final v in values('P1476')) ?readString(readMap(v)['text']),
      for (final list in readMap(entity['aliases']).values)
        for (final a in readMaps(list)) ?readString(a['value']),
    }.toList(),
    tvmaze: int.tryParse(id('P8600') ?? ''),
    imdb: id('P345'),
    tvdb: id('P4835'),
  );
}
