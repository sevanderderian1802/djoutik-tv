import 'dart:convert';

import '../../domain/models.dart';
import '../../domain/titles.dart';
import '../json_read.dart';
import '../library.dart';
import '../net/http_gateway.dart';

String? tmdbImage(String? path, String size) =>
    path == null ? null : 'https://image.tmdb.org/t/p/$size$path';

class TmdbTitle {
  const TmdbTitle({
    required this.id,
    required this.kind,
    required this.title,
    required this.originalTitle,
    this.year,
    this.poster,
    this.backdrop,
    this.overview,
    this.popularity = 0,
  });

  final int id;
  final MediaKind kind;
  final String title;
  final String originalTitle;
  final int? year;
  final String? poster;
  final String? backdrop;
  final String? overview;
  final double popularity;

  static TmdbTitle? parse(Map<String, dynamic> m, MediaKind? fallback) {
    final id = readInt(m['id']);
    final kind = switch (m['media_type']) {
      'movie' => MediaKind.movie,
      'tv' => MediaKind.series,
      null => fallback,
      _ => null,
    };
    if (id == null || kind == null) return null;
    final title = readString(m['title']) ?? readString(m['name']);
    if (title == null) return null;
    final date =
        readString(m['release_date']) ?? readString(m['first_air_date']);
    return TmdbTitle(
      id: id,
      kind: kind,
      title: title,
      originalTitle:
          readString(m['original_title']) ??
          readString(m['original_name']) ??
          title,
      year: date == null || date.length < 4
          ? null
          : int.tryParse(date.substring(0, 4)),
      poster: readString(m['poster_path']),
      backdrop: readString(m['backdrop_path']),
      overview: readString(m['overview']),
      popularity: readDouble(m['popularity']) ?? 0,
    );
  }
}

class TmdbPerson {
  const TmdbPerson(this.id, this.name, this.role, this.photo);

  final int id;
  final String name;
  final String? role;
  final String? photo;
}

class TmdbDetails {
  const TmdbDetails({
    required this.title,
    required this.genres,
    required this.cast,
    required this.similar,
    this.runtime,
    this.rating,
    this.tagline,
    this.trailers = const [],
    this.logo,
    this.director,
  });

  final TmdbTitle title;
  final List<String> genres;
  final List<TmdbPerson> cast;
  final List<TmdbTitle> similar;
  final int? runtime;
  final double? rating;
  final String? tagline;
  final List<({String key, String title})> trailers;
  final String? logo;
  final String? director;
}

class TmdbEpisode {
  const TmdbEpisode(this.number, this.name, this.overview, this.still);

  final int number;
  final String? name;
  final String? overview;
  final String? still;
}

class TmdbSearchResult {
  const TmdbSearchResult(this.titles, this.people);

  final List<TmdbTitle> titles;
  final List<TmdbPerson> people;
}

class TmdbApi {
  TmdbApi({
    required this.key,
    required this.language,
    required this.http,
    required this.library,
  });

  final String key;
  final String language;
  final HttpGateway http;
  final Library library;

  bool get enabled => key.isNotEmpty;

  Future<Map<String, dynamic>> _get(
    String path, {
    Map<String, String> query = const {},
    Duration maxAge = const Duration(days: 7),
  }) async {
    final cacheKey = 'tmdb:$language:$path:${jsonEncode(query)}';
    final hit = library.cached(cacheKey, maxAge);
    if (hit != null) return readMap(jsonDecode(hit));
    final bearer = key.length > 40;
    final uri = Uri.https('api.themoviedb.org', '/3$path', {
      'language': language,
      if (!bearer) 'api_key': key,
      ...query,
    });
    try {
      final body = utf8.decode(
        await http.bytes(
          uri,
          headers: bearer ? {'Authorization': 'Bearer $key'} : const {},
        ),
      );
      final json = readMap(jsonDecode(body));
      library.cache(cacheKey, body);
      return json;
    } on SourceException {
      final stale = library.cached(cacheKey, const Duration(days: 3650));
      if (stale != null) return readMap(jsonDecode(stale));
      rethrow;
    }
  }

  Future<bool> validate() async {
    try {
      final json = await _get('/configuration', maxAge: Duration.zero);
      return json.containsKey('images');
    } on SourceException {
      return false;
    }
  }

  List<TmdbTitle> _titles(Object? list, [MediaKind? kind]) => [
    for (final m in readMaps(list)) ?TmdbTitle.parse(m, kind),
  ];

  static String _type(MediaKind kind) =>
      kind == MediaKind.movie ? 'movie' : 'tv';

  Future<List<TmdbTitle>> trending(MediaKind kind, {int pages = 3}) =>
      _pages('/trending/${_type(kind)}/week', kind, pages, const {});

  Future<List<TmdbTitle>> discover(MediaKind kind, int genre) =>
      _pages('/discover/${_type(kind)}', kind, 5, {
        'with_genres': '$genre',
        'sort_by': 'popularity.desc',
        'vote_count.gte': '200',
      });

  Future<List<TmdbTitle>> _pages(
    String path,
    MediaKind kind,
    int pages,
    Map<String, String> query,
  ) async {
    final results = await Future.wait([
      for (var page = 1; page <= pages; page++)
        _get(
          path,
          query: {...query, 'page': '$page'},
          maxAge: const Duration(days: 1),
        ),
    ]);
    return [for (final r in results) ..._titles(r['results'], kind)];
  }

  Future<TmdbSearchResult> search(String query) async {
    final json = await _get(
      '/search/multi',
      query: {'query': query, 'include_adult': 'false'},
      maxAge: const Duration(days: 2),
    );
    final titles = <TmdbTitle>[];
    final people = <TmdbPerson>[];
    for (final m in readMaps(json['results'])) {
      if (m['media_type'] == 'person') {
        final id = readInt(m['id']);
        final name = readString(m['name']);
        if (id != null && name != null) {
          people.add(TmdbPerson(id, name, null, readString(m['profile_path'])));
        }
      } else {
        final t = TmdbTitle.parse(m, null);
        if (t != null) titles.add(t);
      }
    }
    return TmdbSearchResult(titles, people);
  }

  Future<List<TmdbTitle>> searchKind(
    MediaKind kind,
    String query, {
    int? year,
  }) async {
    final json = await _get(
      '/search/${_type(kind)}',
      query: {
        'query': query,
        if (year != null)
          (kind == MediaKind.movie ? 'year' : 'first_air_date_year'): '$year',
      },
    );
    return _titles(json['results'], kind);
  }

  Future<List<TmdbTitle>> personCredits(int id) async {
    final json = await _get('/person/$id/combined_credits');
    final seen = <int>{};
    return _titles(json['cast']).where((t) => seen.add(t.id)).toList()
      ..sort((a, b) => b.popularity.compareTo(a.popularity));
  }

  Future<int?> identify(CatalogItem item) async {
    final corrected = library.correction(item);
    if (corrected != null) return corrected;
    if (item.tmdbId != null) return item.tmdbId;
    final key = 'match:${item.key}';
    final saved = library.cached(key, const Duration(days: 30));
    if (saved != null) return int.tryParse(saved);
    var results = await searchKind(item.kind, item.cleanTitle, year: item.year);
    if (results.isEmpty && item.year != null) {
      results = await searchKind(item.kind, item.cleanTitle);
    }
    final wanted = normalizeText(item.cleanTitle);
    TmdbTitle? best;
    for (final r in results.take(10)) {
      final exact =
          normalizeText(r.title) == wanted ||
          normalizeText(r.originalTitle) == wanted;
      final yearOk =
          item.year == null ||
          r.year == null ||
          (item.year! - r.year!).abs() <= 1;
      if (exact && yearOk) {
        best = r;
        break;
      }
    }
    if (best == null && item.year != null && results.isNotEmpty) {
      final first = results.first;
      if (first.year != null && (first.year! - item.year!).abs() <= 1) {
        best = first;
      }
    }
    library.cache(key, '${best?.id ?? ''}');
    return best?.id;
  }

  Future<TmdbDetails?> details(MediaKind kind, int id) async {
    final short = language.split('-').first;
    final json = await _get(
      '/${_type(kind)}/$id',
      query: {
        'append_to_response': 'credits,videos,recommendations,images',
        'include_image_language': '$short,en,null',
        'include_video_language': '$short,en',
      },
    );
    final title = TmdbTitle.parse(json, kind);
    if (title == null) return null;
    final credits = readMap(json['credits']);
    final videos = readMaps(readMap(json['videos'])['results'])
        .where((v) => v['site'] == 'YouTube' && readString(v['key']) != null)
        .toList();
    videos.sort(
      (a, b) => (b['type'] == 'Trailer' ? 1 : 0).compareTo(
        a['type'] == 'Trailer' ? 1 : 0,
      ),
    );
    final logos = readMaps(readMap(json['images'])['logos'])
        .where((l) => !(readString(l['file_path']) ?? '.svg').endsWith('.svg'))
        .toList();
    final runtimes = json['episode_run_time'];
    return TmdbDetails(
      title: title,
      genres: [
        for (final g in readMaps(json['genres'])) ?readString(g['name']),
      ],
      cast: [
        for (final c in readMaps(credits['cast']).take(20))
          if (readInt(c['id']) != null && readString(c['name']) != null)
            TmdbPerson(
              readInt(c['id'])!,
              readString(c['name'])!,
              readString(c['character']),
              readString(c['profile_path']),
            ),
      ],
      director: readMaps(credits['crew'])
          .where((c) => c['job'] == 'Director')
          .map((c) => readString(c['name']))
          .firstOrNull,
      similar: _titles(readMap(json['recommendations'])['results'], kind),
      runtime:
          readInt(json['runtime']) ??
          (runtimes is List ? readInt(runtimes.firstOrNull) : null),
      rating: readDouble(json['vote_average']),
      tagline: readString(json['tagline']),
      trailers: [
        for (final v in videos.take(4))
          (key: v['key'] as String, title: readString(v['name']) ?? ''),
      ],
      logo:
          readString(
            logos
                .where((l) => l['iso_639_1'] == short)
                .firstOrNull?['file_path'],
          ) ??
          readString(logos.firstOrNull?['file_path']),
    );
  }

  Future<List<TmdbEpisode>> season(int seriesId, int season) async {
    final json = await _get('/tv/$seriesId/season/$season');
    return [
      for (final e in readMaps(json['episodes']))
        if (readInt(e['episode_number']) != null)
          TmdbEpisode(
            readInt(e['episode_number'])!,
            readString(e['name']),
            readString(e['overview']),
            readString(e['still_path']),
          ),
    ];
  }

  List<CatalogItem> inPlaylist(String source, Iterable<TmdbTitle> titles) {
    final seen = <String>{};
    final out = <CatalogItem>[];
    for (final t in titles) {
      final hit = library.matchTmdb(
        source,
        t.kind,
        t.id,
        titles: [t.title, if (t.originalTitle != t.title) t.originalTitle],
        year: t.year,
      );
      if (hit != null && seen.add(hit.key)) {
        out.add(hit);
        if (hit.tmdbId == null) library.cache('match:${hit.key}', '${t.id}');
        if (hit.image == null && t.poster != null) {
          library.cache('poster:${hit.key}', t.poster!);
        }
      }
    }
    return out;
  }
}

const movieGenres = {
  28: ('Action', 'Action'),
  35: ('Comedies', 'Comédies'),
  53: ('Thrillers', 'Thrillers'),
  878: ('Science fiction', 'Science-fiction'),
  10751: ('Family', 'Famille'),
  18: ('Dramas', 'Drames'),
  80: ('Crime', 'Policier'),
  27: ('Horror', 'Horreur'),
  16: ('Animation', 'Animation'),
  10749: ('Romance', 'Romance'),
  99: ('Documentaries', 'Documentaires'),
};

const seriesGenres = {
  10759: ('Action & adventure', 'Action et aventure'),
  35: ('Comedies', 'Comédies'),
  80: ('Crime', 'Policier'),
  18: ('Dramas', 'Drames'),
  10765: ('Sci-fi & fantasy', 'Science-fiction et fantastique'),
  9648: ('Mystery', 'Mystère'),
  16: ('Animation', 'Animation'),
  10751: ('Family', 'Famille'),
  99: ('Documentaries', 'Documentaires'),
};
