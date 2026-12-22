import 'dart:convert';
import 'dart:typed_data';

import '../../domain/models.dart';
import '../../domain/titles.dart';
import '../json_read.dart';
import '../net/http_gateway.dart';

class AccountInfo {
  const AccountInfo({
    required this.active,
    this.status,
    this.expires,
    this.maxConnections,
    this.activeConnections,
  });

  final bool active;
  final String? status;
  final DateTime? expires;
  final int? maxConnections;
  final int? activeConnections;
}

class SeriesDetails {
  const SeriesDetails({required this.episodes, required this.metadata});

  final List<Episode> episodes;
  final TitleMetadata metadata;
}

Object? decodeJson(Uint8List bytes) {
  try {
    return jsonDecode(utf8.decode(bytes, allowMalformed: true).trim());
  } on FormatException {
    throw const SourceException(SourceFailure.format);
  }
}

class XtreamApi {
  XtreamApi(this.source, this.http);

  final PlaylistSource source;
  final HttpGateway http;

  Uri _api([String? action, Map<String, String> extra = const {}]) =>
      Uri.parse('${source.host}/player_api.php').replace(
        queryParameters: {
          'username': source.username,
          'password': source.password,
          'action': ?action,
          ...extra,
        },
      );

  Uri get epgUri => source.epgUrl.isNotEmpty
      ? Uri.parse(source.epgUrl)
      : Uri.parse('${source.host}/xmltv.php').replace(
          queryParameters: {
            'username': source.username,
            'password': source.password,
          },
        );

  Future<AccountInfo> account() async {
    final json = decodeJson(await http.bytes(_api()));
    final user = readMap(readMap(json)['user_info']);
    if (user.isEmpty || readInt(user['auth']) == 0) {
      throw const SourceException(SourceFailure.credentials);
    }
    final exp = readInt(user['exp_date']);
    final status = readString(user['status']);
    return AccountInfo(
      active: status == null || status.toLowerCase() == 'active',
      status: status,
      expires: exp == null || exp <= 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(exp * 1000),
      maxConnections: readInt(user['max_connections']),
      activeConnections: readInt(user['active_cons']),
    );
  }

  Future<Uint8List> rawCategories(MediaKind kind) => http.bytes(
    _api(switch (kind) {
      MediaKind.movie => 'get_vod_categories',
      MediaKind.series => 'get_series_categories',
      MediaKind.channel => 'get_live_categories',
    }),
  );

  Future<Uint8List> rawItems(MediaKind kind) => http.bytes(
    _api(switch (kind) {
      MediaKind.movie => 'get_vod_streams',
      MediaKind.series => 'get_series',
      MediaKind.channel => 'get_live_streams',
    }),
  );

  Future<SeriesDetails> series(String id) async => parseSeriesDetails(
    decodeJson(await http.bytes(_api('get_series_info', {'series_id': id}))),
  );

  Future<TitleMetadata> movie(String id) async => parseMovieMetadata(
    decodeJson(await http.bytes(_api('get_vod_info', {'vod_id': id}))),
  );

  Future<List<Programme>> channelGuide(String streamId) async =>
      parseGuideTable(
        streamId,
        decodeJson(
          await http.bytes(
            _api('get_simple_data_table', {'stream_id': streamId}),
          ),
        ),
      );

  String _path(String type, String id, String ext) =>
      '${source.host}/$type/${Uri.encodeComponent(source.username)}/'
      '${Uri.encodeComponent(source.password)}/$id.$ext';

  String movieUrl(CatalogItem item) =>
      item.link ?? _path('movie', item.id, item.extension ?? 'mp4');

  String episodeUrl(Episode e) =>
      e.link ?? _path('series', e.id, e.extension ?? 'mp4');

  String liveUrl(CatalogItem item) => item.link ?? _path('live', item.id, 'ts');

  String replayUrl(CatalogItem channel, Programme p, {Duration? serverOffset}) {
    final start = p.start.toUtc().add(serverOffset ?? Duration.zero);
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${start.year}-${two(start.month)}-${two(start.day)}'
        ':${two(start.hour)}-${two(start.minute)}';
    final minutes = (p.stop.difference(p.start).inSeconds / 60).ceil();
    return '${source.host}/timeshift/${Uri.encodeComponent(source.username)}/'
        '${Uri.encodeComponent(source.password)}/$minutes/$stamp/${channel.id}.ts';
  }

  Future<Duration> serverOffset() async {
    final info = readMap(
      readMap(decodeJson(await http.bytes(_api())))['server_info'],
    );
    final now = readInt(info['timestamp_now']);
    final local = readString(info['time_now']);
    if (now == null || local == null) return Duration.zero;
    final wall = DateTime.tryParse('${local.replaceFirst(' ', 'T')}Z');
    if (wall == null) return Duration.zero;
    final diff = wall.millisecondsSinceEpoch ~/ 1000 - now;
    return Duration(minutes: (diff / 900).round() * 15);
  }
}

List<Category> parseCategories(MediaKind kind, Object? json) {
  final out = <Category>[];
  for (final m in readMaps(json)) {
    final id = readString(m['category_id']);
    if (id == null) continue;
    out.add(
      Category(
        id: id,
        kind: kind,
        name: readString(m['category_name']) ?? id,
        sortOrder: out.length,
      ),
    );
  }
  return out;
}

List<CatalogItem> parseItems(String sourceId, MediaKind kind, Object? json) {
  final out = <CatalogItem>[];
  for (final m in readMaps(json)) {
    final id = readString(
      kind == MediaKind.series ? m['series_id'] : m['stream_id'],
    );
    if (id == null) continue;
    final name = readString(m['name']) ?? readString(m['title']) ?? id;
    final isChannel = kind == MediaKind.channel;
    final parsed = parseTitle(name, channel: isChannel);
    final tmdb = isChannel ? null : readInt(m['tmdb_id']) ?? readInt(m['tmdb']);
    final year =
        parsed.year ??
        readInt(m['year']) ??
        _yearOf(readString(m['releaseDate']) ?? readString(m['release_date']));
    final title = ParsedTitle(
      clean: parsed.clean,
      normalized: parsed.normalized,
      year: year != null && year > 1880 && year < 2100 ? year : null,
      tags: parsed.tags,
      language: parsed.language,
    );
    out.add(
      CatalogItem(
        sourceId: sourceId,
        kind: kind,
        id: id,
        title: name,
        cleanTitle: title.clean,
        groupId: groupIdFor(title, tmdbId: tmdb, channel: isChannel),
        categoryId:
            readString(m['category_id']) ??
            readString(
              (m['category_ids'] as Object?) is List
                  ? (m['category_ids'] as List).firstOrNull
                  : null,
            ) ??
            '',
        image: readImage(m['stream_icon']) ?? readImage(m['cover']),
        year: title.year,
        tags: title.tags,
        language: title.language,
        tmdbId: tmdb != null && tmdb > 0 ? tmdb : null,
        added: readInt(m['added']) ?? readInt(m['last_modified']),
        rating: readDouble(m['rating']),
        extension: readString(m['container_extension']),
        link: readImage(m['direct_source']),
        epgChannelId: readString(m['epg_channel_id']),
        hasArchive: readInt(m['tv_archive']) == 1,
      ),
    );
  }
  return out;
}

int? _yearOf(String? date) =>
    date == null || date.length < 4 ? null : int.tryParse(date.substring(0, 4));

SeriesDetails parseSeriesDetails(Object? json) {
  final root = readMap(json);
  final info = readMap(root['info']);
  final episodes = <Episode>[];
  final raw = root['episodes'];

  void addAll(Object? list, int? seasonHint) {
    for (final m in readMaps(list)) {
      final id = readString(m['id']);
      if (id == null) continue;
      final extra = readMap(m['info']);
      final number = readInt(m['episode_num']) ?? episodes.length + 1;
      final title = readString(m['title']) ?? '';
      final marker = parseEpisode('x $title');
      final after = title.replaceFirst(
        RegExp(r'^.*S\d{1,2}\s?E\d{1,4}\s*[-:.]?\s*', caseSensitive: false),
        '',
      );
      episodes.add(
        Episode(
          id: id,
          season: readInt(m['season']) ?? seasonHint ?? marker?.season ?? 1,
          number: number,
          title: after.trim(),
          extension: readString(m['container_extension']),
          link: readImage(m['direct_source']),
          image: readImage(extra['movie_image']),
          plot: readString(extra['plot']) ?? readString(extra['overview']),
          durationSecs: readInt(extra['duration_secs']),
        ),
      );
    }
  }

  if (raw is Map) {
    raw.forEach((k, v) => addAll(v, int.tryParse(k.toString())));
  } else if (raw is List) {
    for (final entry in raw) {
      if (entry is List) {
        addAll(entry, null);
      } else {
        addAll([entry], null);
      }
    }
  }
  episodes.sort(
    (a, b) => a.season != b.season
        ? a.season.compareTo(b.season)
        : a.number.compareTo(b.number),
  );
  return SeriesDetails(episodes: episodes, metadata: parseMetadata(info));
}

TitleMetadata parseMovieMetadata(Object? json) =>
    parseMetadata(readMap(readMap(json)['info']));

Map<String, TitleMetadata> parseListMetadata(MediaKind kind, Object? json) {
  if (kind == MediaKind.channel) return const {};
  final series = kind == MediaKind.series;
  final out = <String, TitleMetadata>{};
  for (final m in readMaps(json)) {
    final id = readString(series ? m['series_id'] : m['stream_id']);
    if (id == null) continue;
    final data = parseMetadata(m, complete: series);
    if (!data.isEmpty) out['${kind.index}:$id'] = data;
  }
  return out;
}

TitleMetadata parseMetadata(Map<String, dynamic> m, {bool complete = true}) {
  final seconds = readInt(m['duration_secs']);
  return TitleMetadata(
    genres: readString(m['genre']),
    cast: _names(readString(m['cast']) ?? readString(m['actors']), 12),
    directors: _names(readString(m['director']), 3),
    plot: readString(m['plot']) ?? readString(m['description']),
    trailer:
        youtubeKey(readString(m['youtube_trailer'])) ??
        youtubeKey(readString(m['trailer'])),
    backdrop: readImage(m['backdrop_path']),
    minutes: seconds == null || seconds < 60 ? null : seconds ~/ 60,
    complete: complete,
  );
}

List<String> _names(String? raw, int limit) => raw == null
    ? const []
    : {
        for (final part in raw.split(RegExp('[,;|/]')))
          if (RegExp(r'\p{L}{2}', unicode: true).hasMatch(part) &&
              part.trim().length <= 60)
            part.trim(),
      }.take(limit).toList();

String? youtubeKey(String? raw) => raw == null
    ? null
    : RegExp(
        r'(?:^|v=|youtu\.be/|embed/|shorts/)([\w-]{11})(?:$|[?&#/])',
      ).firstMatch(raw)?[1];

String _decodeBase64(Object? v) {
  final s = readString(v);
  if (s == null) return '';
  try {
    return utf8.decode(base64.decode(base64.normalize(s))).trim();
  } on FormatException {
    return s;
  }
}

List<Programme> parseGuideTable(String channelId, Object? json) {
  final out = <Programme>[];
  for (final m in readMaps(readMap(json)['epg_listings'])) {
    final start = readInt(m['start_timestamp']);
    final stop = readInt(m['stop_timestamp']);
    if (start == null || stop == null || stop <= start) continue;
    final title = _decodeBase64(m['title']);
    if (title.isEmpty) continue;
    out.add(
      Programme(
        channelId: channelId,
        title: title,
        description: _decodeBase64(m['description']),
        start: DateTime.fromMillisecondsSinceEpoch(start * 1000),
        stop: DateTime.fromMillisecondsSinceEpoch(stop * 1000),
        hasArchive: readInt(m['has_archive']) == 1,
      ),
    );
  }
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}
