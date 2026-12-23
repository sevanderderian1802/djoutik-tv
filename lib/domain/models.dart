enum MediaKind { movie, series, channel }

enum SourceType { xtream, m3u }

class PlaylistSource {
  const PlaylistSource({
    required this.id,
    required this.name,
    required this.type,
    this.host = '',
    this.username = '',
    this.password = '',
    this.m3uUrl = '',
    this.epgUrl = '',
  });

  final String id;
  final String name;
  final SourceType type;
  final String host;
  final String username;
  final String password;
  final String m3uUrl;
  final String epgUrl;

  PlaylistSource withId(String id) =>
      PlaylistSource.fromJson({...toJson(), 'id': id});

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'host': host,
    'username': username,
    'password': password,
    'm3uUrl': m3uUrl,
    'epgUrl': epgUrl,
  };

  factory PlaylistSource.fromJson(Map<String, dynamic> j) => PlaylistSource(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    type: SourceType.values.byName(j['type'] as String),
    host: j['host'] as String? ?? '',
    username: j['username'] as String? ?? '',
    password: j['password'] as String? ?? '',
    m3uUrl: j['m3uUrl'] as String? ?? '',
    epgUrl: j['epgUrl'] as String? ?? '',
  );

  static final _hostName = RegExp(r'^[a-zA-Z0-9._-]+$|^[0-9a-fA-F:]+$');
  static final _invisible = RegExp(r'[\s\u200b-\u200f\u2060\ufeff\u00a0]+');
  static final _scheme = RegExp(
    r'^(?:(https?)(?::/*|/+))+',
    caseSensitive: false,
  );

  static String cleanAddress(String input) {
    final value = input.replaceAll(_invisible, '');
    if (value.isEmpty) return '';
    final scheme = _scheme.firstMatch(value);
    if (scheme == null) return 'http://$value';
    return '${scheme[1]!.toLowerCase()}://${value.substring(scheme.end)}';
  }

  static String normalizeHost(String input) {
    final value = cleanAddress(input);
    final uri = Uri.tryParse(value);
    if (uri == null || !_hostName.hasMatch(uri.host)) return '';
    var path = uri.path.replaceFirst(
      RegExp(r'/(player_api|get|xmltv)\.php$'),
      '',
    );
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}$path';
  }

  static ({String host, String username, String password})? xtreamFromM3u(
    String url,
  ) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.path.endsWith('/get.php')) return null;
    final user = uri.queryParameters['username'];
    final pass = uri.queryParameters['password'];
    if (user == null || pass == null || user.isEmpty || pass.isEmpty) {
      return null;
    }
    return (host: normalizeHost(url), username: user, password: pass);
  }
}

class Category {
  const Category({
    required this.id,
    required this.kind,
    required this.name,
    this.hidden = false,
    this.sortOrder = 0,
  });

  final String id;
  final MediaKind kind;
  final String name;
  final bool hidden;
  final int sortOrder;
}

class CatalogItem {
  const CatalogItem({
    required this.sourceId,
    required this.kind,
    required this.id,
    required this.title,
    required this.cleanTitle,
    required this.groupId,
    this.categoryId = '',
    this.image,
    this.year,
    this.tags = const [],
    this.language,
    this.tmdbId,
    this.added,
    this.rating,
    this.extension,
    this.link,
    this.epgChannelId,
    this.hasArchive = false,
    this.versionCount = 1,
  });

  final String sourceId;
  final MediaKind kind;
  final String id;
  final String title;
  final String cleanTitle;
  final String groupId;
  final String categoryId;
  final String? image;
  final int? year;
  final List<String> tags;
  final String? language;
  final int? tmdbId;
  final int? added;
  final double? rating;
  final String? extension;
  final String? link;
  final String? epgChannelId;
  final bool hasArchive;
  final int versionCount;

  String get key => '${kind.name}:$groupId';

  bool get isNew =>
      kind != MediaKind.channel &&
      added != null &&
      DateTime.now().millisecondsSinceEpoch ~/ 1000 - added! < 14 * 86400;

  String get versionLabel {
    final parts = [?language, ...tags];
    return parts.isEmpty ? title : parts.join(' · ');
  }
}

class Episode {
  const Episode({
    required this.id,
    required this.season,
    required this.number,
    required this.title,
    this.extension,
    this.link,
    this.image,
    this.plot,
    this.durationSecs,
  });

  final String id;
  final int season;
  final int number;
  final String title;
  final String? extension;
  final String? link;
  final String? image;
  final String? plot;
  final int? durationSecs;

  Map<String, dynamic> toJson() => {
    'id': id,
    'season': season,
    'number': number,
    'title': title,
    'extension': extension,
    'link': link,
    'image': image,
    'plot': plot,
    'durationSecs': durationSecs,
  };

  factory Episode.fromJson(Map<String, dynamic> j) => Episode(
    id: j['id'] as String,
    season: j['season'] as int,
    number: j['number'] as int,
    title: j['title'] as String,
    extension: j['extension'] as String?,
    link: j['link'] as String?,
    image: j['image'] as String?,
    plot: j['plot'] as String?,
    durationSecs: j['durationSecs'] as int?,
  );
}

class Programme {
  const Programme({
    required this.channelId,
    required this.title,
    required this.start,
    required this.stop,
    this.description,
    this.hasArchive = false,
  });

  final String channelId;
  final String title;
  final DateTime start;
  final DateTime stop;
  final String? description;
  final bool hasArchive;

  bool isLiveAt(DateTime t) => !t.isBefore(start) && t.isBefore(stop);

  double progressAt(DateTime t) {
    final total = stop.difference(start).inSeconds;
    if (total <= 0) return 0;
    return (t.difference(start).inSeconds / total).clamp(0.0, 1.0);
  }
}

class WatchProgress {
  const WatchProgress({
    required this.key,
    required this.kind,
    required this.itemId,
    required this.positionMs,
    required this.durationMs,
    required this.updatedAt,
    this.season,
    this.episode,
    this.finished = false,
  });

  final String key;
  final MediaKind kind;
  final String itemId;
  final int positionMs;
  final int durationMs;
  final int updatedAt;
  final int? season;
  final int? episode;
  final bool finished;

  double get fraction =>
      durationMs <= 0 ? 0 : (positionMs / durationMs).clamp(0.0, 1.0);
}

String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.color,
    this.source,
  });

  final String id;
  final String name;
  final int color;
  final String? source;
}

class TitleMetadata {
  const TitleMetadata({
    this.genres,
    this.cast = const [],
    this.directors = const [],
    this.plot,
    this.trailer,
    this.backdrop,
    this.minutes,
    this.complete = false,
  });

  final String? genres;
  final List<String> cast;
  final List<String> directors;
  final String? plot;
  final String? trailer;
  final String? backdrop;
  final int? minutes;
  final bool complete;

  bool get isEmpty =>
      genres == null &&
      cast.isEmpty &&
      directors.isEmpty &&
      plot == null &&
      trailer == null &&
      backdrop == null &&
      minutes == null;
}
