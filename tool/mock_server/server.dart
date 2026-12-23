import 'dart:async';
import 'dart:convert';
import 'dart:io';

const username = 'demo';
const password = 's3cret';
const secondUsername = 'demo2';

class MockServer {
  MockServer._(this._server, this.mediaDirectory);

  final HttpServer _server;
  final String? mediaDirectory;
  final List<String> requests = [];

  int get port => _server.port;

  static Future<MockServer> start({
    int port = 0,
    String? mediaDirectory,
    InternetAddress? address,
  }) async {
    final server = await HttpServer.bind(
      address ?? InternetAddress.loopbackIPv4,
      port,
    );
    final mock = MockServer._(server, mediaDirectory);
    server.listen((request) => unawaited(mock._handle(request)));
    return mock;
  }

  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final uri = request.uri;
    requests.add(uri.path);
    final response = request.response;
    try {
      final segments = uri.pathSegments;
      if (uri.path == '/player_api.php') {
        response.headers.contentType = ContentType.json;
        final ok =
            {
              username,
              secondUsername,
            }.contains(uri.queryParameters['username']) &&
            uri.queryParameters['password'] == password;
        response.write(
          ok
              ? _api(
                  uri.queryParameters,
                  'http://${request.headers.host}:$port',
                )
              : jsonEncode({
                  'user_info': {'auth': 0},
                }),
        );
      } else if (uri.path == '/xmltv.php') {
        response.add(gzip.encode(utf8.encode(xmltv(DateTime.now()))));
      } else if (segments.first == 'art' &&
          File('$mediaDirectory/${segments.last}').existsSync()) {
        response.headers.contentType = ContentType('image', 'jpeg');
        await response.addStream(
          File('$mediaDirectory/${segments.last}').openRead(),
        );
      } else if (uri.path == '/list.m3u') {
        response.write(m3u('http://${request.headers.host}:$port'));
      } else if (segments.length >= 4 &&
          {username, secondUsername}.contains(segments[1]) &&
          segments[2] == password) {
        await _media(
          request,
          segments.first == 'live' || segments.first == 'timeshift'
              ? 'live.ts'
              : 'movie.mkv',
        );
      } else {
        response.statusCode = 404;
      }
    } on Object {
      try {
        response.statusCode = 500;
      } on StateError {
        return;
      }
    } finally {
      unawaited(response.close().catchError((_) {}));
    }
  }

  Future<void> _media(HttpRequest request, String name) async {
    final file = File('$mediaDirectory/$name');
    final response = request.response;
    if (mediaDirectory == null || !file.existsSync()) {
      response.statusCode = 404;
      return;
    }
    final length = file.lengthSync();
    var start = 0;
    var end = length - 1;
    final range = RegExp(
      r'bytes=(\d+)-(\d*)',
    ).firstMatch(request.headers.value('range') ?? '');
    if (range != null) {
      start = int.parse(range[1]!);
      if (range[2]!.isNotEmpty) end = int.parse(range[2]!);
      response.statusCode = 206;
      response.headers.set('content-range', 'bytes $start-$end/$length');
    }
    response.headers
      ..set('accept-ranges', 'bytes')
      ..contentLength = end - start + 1;
    if (request.method != 'HEAD') {
      await response.addStream(file.openRead(start, end + 1));
    }
  }

  String _api(Map<String, String> q, String base) => switch (q['action']) {
    null => jsonEncode({
      'user_info': {
        'auth': 1,
        'status': 'Active',
        'exp_date': '4102444800',
        'max_connections': '1',
        'active_cons': 0,
      },
      'server_info': {
        'timestamp_now': 1767225600,
        'time_now': '2026-01-01 01:00:00',
      },
    }),
    'get_live_categories' => jsonEncode([
      {'category_id': '1', 'category_name': 'FR | GENERALISTES'},
      {'category_id': 2, 'category_name': 'FR | SPORT'},
    ]),
    'get_vod_categories' => jsonEncode([
      {'category_id': '10', 'category_name': 'FR | FILMS 4K'},
      {'category_id': '11', 'category_name': 'EN | MOVIES'},
    ]),
    'get_series_categories' => jsonEncode([
      {'category_id': '20', 'category_name': 'FR | SERIES'},
    ]),
    'get_live_streams' => jsonEncode([
      {
        'stream_id': 100,
        'name': '|FR| TF1 FHD',
        'category_id': '1',
        'epg_channel_id': 'TF1.fr',
        'tv_archive': 1,
        'stream_icon': '',
      },
      {
        'stream_id': '101',
        'name': '|FR| TF1 HEVC',
        'category_id': '1',
        'epg_channel_id': 'TF1.fr',
        'tv_archive': '0',
      },
      {
        'stream_id': 102,
        'name': '|FR| Canal+ Sport',
        'category_id': 2,
        'epg_channel_id': null,
        'tv_archive': null,
      },
    ]),
    'get_vod_streams' => jsonEncode([
      for (final (i, name)
          in q['username'] == secondUsername
              ? const <String>[].indexed
              : const [
                  '|FR| Big Buck Bunny (2008) 4K',
                  'Big Buck Bunny 2008 VOSTFR',
                  '1917 (2019)',
                  "Le Fabuleux Destin d'Amélie Poulain (2001)",
                  'Sintel (2010) FHD',
                  'Tears of Steel (2012)',
                  'Interstellar (2014) MULTI',
                  'Intouchables (2011)',
                  "Elephant's Dream (2006)",
                  'Cosmos Laundromat (2015)',
                ].indexed)
        {
          'stream_id': i.isEven ? 200 + i : '${200 + i}',
          'name': name,
          'category_id': i < 5 ? '10' : '11',
          'added': '${1700000000 + i * 1000}',
          'rating': i.isEven ? 7.5 : '6,8',
          'container_extension': 'mkv',
          'stream_icon': i == 3
              ? 'not a url'
              : i.isEven
              ? '$base/art/poster${i ~/ 2 % 3}.jpg'
              : null,
        },
      if (q['username'] == secondUsername)
        {
          'stream_id': 250,
          'name': 'Second Source Film (2020)',
          'category_id': '10',
          'container_extension': 'mkv',
        },
      {'name': 'No identifier'},
      'garbage',
    ]),
    'get_series' => jsonEncode({
      '0': {
        'series_id': 300,
        'name': '|FR| Pioneer One (2010)',
        'category_id': '20',
        'last_modified': '1700000000',
        'cover': '',
        'genre': 'Drame / Science-Fiction & Fantastique',
        'cast': 'James Rich, Alexandra Blatt',
        'director': 'Bracey Smith',
        'plot': 'A strange radio signal from space leads agents to a crash.',
        'youtube_trailer': 'https://www.youtube.com/watch?v=aqz-KE-bpKQ',
      },
      '1': {'series_id': '301', 'name': 'Caminandes', 'category_id': '20'},
    }),
    'get_series_info' => jsonEncode({
      'info': {
        'plot': 'A signal from space.',
        'backdrop_path': <String>[],
        'genre': 'Drama',
      },
      'episodes': q['series_id'] == '300'
          ? {
              '1': [
                for (var e = 1; e <= 3; e++)
                  {
                    'id': '${3000 + e}',
                    'episode_num': e.isEven ? e : '$e',
                    'season': 1,
                    'title': 'Pioneer One - S01E0$e - Part $e',
                    'container_extension': 'mkv',
                    'info': e == 2 ? <Object>[] : {'duration_secs': 180},
                  },
              ],
              '2': [
                {
                  'id': '3010',
                  'episode_num': 1,
                  'title': 'Return',
                  'container_extension': 'mkv',
                },
              ],
            }
          : [
              [
                {'id': 3100, 'episode_num': 1, 'season': '1', 'title': 'Llama'},
              ],
            ],
    }),
    'get_vod_info' => jsonEncode({
      'info': movieInfo(int.tryParse(q['vod_id'] ?? '') ?? 0),
    }),
    'get_simple_data_table' => jsonEncode({
      'epg_listings': [
        {
          'title': base64.encode(utf8.encode('Journal télévisé')),
          'description': base64.encode(utf8.encode('Les titres')),
          'start_timestamp':
              '${DateTime.now().millisecondsSinceEpoch ~/ 1000 - 7200}',
          'stop_timestamp':
              '${DateTime.now().millisecondsSinceEpoch ~/ 1000 - 3600}',
          'has_archive': 1,
        },
      ],
    }),
    _ => '[]',
  };
}

String _stamp(DateTime t) {
  final u = t.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${u.year}${two(u.month)}${two(u.day)}${two(u.hour)}${two(u.minute)}00 +0000';
}

String xmltv(DateTime now) {
  final start = DateTime(now.year, now.month, now.day, now.hour);
  final out = StringBuffer('<?xml version="1.0" encoding="UTF-8"?>\n<tv>');
  out.write('<channel id="TF1.fr"><display-name>TF1</display-name></channel>');
  for (var i = -24; i < 24; i++) {
    final from = start.add(Duration(hours: i));
    out.write(
      '<programme start="${_stamp(from)}" stop="${_stamp(from.add(const Duration(hours: 1)))}" channel="TF1.fr">'
      '<title lang="fr">${i == 1 ? 'Météo &amp; Ciné' : 'Programme $i'}</title>'
      '<desc><![CDATA[Description $i]]></desc><icon src="x"/></programme>',
    );
  }
  out.write(
    '<programme start="${_stamp(start)}" stop="${_stamp(start.add(const Duration(hours: 1)))}" channel="unknown"><title>Ignored</title></programme></tv>',
  );
  return out.toString();
}

String m3u(String base) =>
    '''
#EXTM3U x-tvg-url="$base/xmltv.php"
#EXTINF:-1 tvg-id="TF1.fr" tvg-logo="http://x.test/a,b.png" group-title="France, TNT",TF1 HD
$base/live/$username/$password/100.ts
#EXTINF:-1 group-title="Films",Sintel (2010), Director's Cut
$base/movie/$username/$password/200.mkv
#EXTINF:-1 group-title="Series",Pioneer One S01 E01
$base/series/$username/$password/1.mkv
#EXTINF:-1 group-title="Series",Pioneer One S01 E02
$base/series/$username/$password/2.mkv
#EXTINF:-1,24/7 Show S01E01
$base/live/$username/$password/900.ts
''';

Future<void> main(List<String> args) async {
  final server = await MockServer.start(
    port: 8899,
    mediaDirectory: args.firstOrNull,
    address: InternetAddress.loopbackIPv4,
  );
  stdout.writeln('Mock server on ${server.port}');
}

Map<String, Object?> movieInfo(int id) {
  final (genre, cast, director, plot) = switch (id) {
    200 || 201 => (
      'Animation, Comédie, Familial',
      'Sacha Goedegebure',
      'Sacha Goedegebure',
      'A giant rabbit takes revenge on three bullying rodents in the forest.',
    ),
    204 => (
      'Animation, Fantastique',
      'Halina Reijn, Thom Hoffman',
      'Colin Levy',
      'A lonely young woman searches the mountains for her lost dragon.',
    ),
    205 => (
      'Science-Fiction, Action',
      'Derek de Lint, Rogier Schippers',
      'Ian Hubert',
      'Warriors and scientists in Amsterdam fight an army of robots.',
    ),
    206 => (
      'Science-Fiction, Drame',
      'Matthew McConaughey, Anne Hathaway',
      'Christopher Nolan',
      'Explorers and scientists travel through space to save humanity.',
    ),
    207 => (
      'Comédie, Drame',
      'François Cluzet, Omar Sy',
      'Olivier Nakache, Éric Toledano',
      'An aristocrat hires a young man from the suburbs as his carer.',
    ),
    208 || 209 => (
      'Animation, Science-Fiction',
      'Tygo Gernandt',
      'Bassam Kurdali',
      'Two men explore an infinite machine and its strange worlds.',
    ),
    _ => ('Drame', 'Mathieu Kassovitz', 'Sam Mendes', 'A test movie.'),
  };
  return {
    'plot': plot,
    'genre': genre,
    'cast': cast,
    'director': director,
    'youtube_trailer': id < 202 ? 'aqz-KE-bpKQ' : '',
    'duration_secs': 180,
  };
}
