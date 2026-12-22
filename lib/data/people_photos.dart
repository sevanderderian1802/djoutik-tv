import 'dart:convert';

import '../domain/titles.dart';
import 'json_read.dart';
import 'library.dart';
import 'net/http_gateway.dart';

final _screenJob = RegExp(
  r'\b(actor|actress|film|television|tv|comedian|humou?rist|performer|singer|'
  r'director|presenter|host|entertainer|model|musician|rapper|dancer|'
  r'screenwriter|filmmaker|producer|wrestler|personality|youtuber)\b',
  caseSensitive: false,
);

class PeoplePhotos {
  const PeoplePhotos(this.http, this.library);

  final HttpGateway http;
  final Library library;

  static String _key(String name) => 'photo:${normalizeText(name)}';

  Future<Map<String, String>> find(List<String> names) async {
    final out = <String, String>{};
    final unknown = <String>[];
    for (final n in names) {
      final hit = library.cached(_key(n), const Duration(days: 60));
      if (hit == null) {
        unknown.add(n);
      } else if (hit.isNotEmpty) {
        out[n] = hit;
      }
    }
    if (unknown.isEmpty) return out;
    try {
      final json = readMap(
        jsonDecode(
          utf8.decode(
            await http.bytes(
              Uri.https('en.wikipedia.org', '/w/api.php', {
                'action': 'query',
                'format': 'json',
                'formatversion': '2',
                'redirects': '1',
                'prop': 'pageimages|description',
                'piprop': 'thumbnail',
                'pithumbsize': '330',
                'pilimit': '50',
                'titles': unknown.take(50).join('|'),
              }),
            ),
          ),
        ),
      );
      final found = parsePhotos(unknown, json);
      for (final n in unknown) {
        library.cache(_key(n), found[n] ?? '');
      }
      return out..addAll(found);
    } on SourceException {
      return out;
    } on FormatException {
      return out;
    }
  }
}

Map<String, String> parsePhotos(List<String> names, Map<String, dynamic> json) {
  final query = readMap(json['query']);
  final moved = <String, String>{};
  for (final step in ['normalized', 'redirects']) {
    for (final m in readMaps(query[step])) {
      final from = readString(m['from']);
      final to = readString(m['to']);
      if (from != null && to != null) moved[from] = to;
    }
  }
  final photos = <String, String>{};
  for (final p in readMaps(query['pages'])) {
    final title = readString(p['title']);
    final image = readImage(readMap(p['thumbnail'])['source']);
    final description = readString(p['description']) ?? '';
    if (title != null && image != null && _screenJob.hasMatch(description)) {
      photos[title] = image;
    }
  }
  final out = <String, String>{};
  for (final n in names) {
    var title = n;
    for (var i = 0; i < 3 && moved.containsKey(title); i++) {
      title = moved[title]!;
    }
    if (photos[title] != null) out[n] = photos[title]!;
  }
  return out;
}

String trailerTitle(List<int> body) =>
    readString(readMap(jsonDecode(utf8.decode(body)))['title']) ??
    (throw const FormatException('No title'));
