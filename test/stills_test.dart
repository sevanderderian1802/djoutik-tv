import 'dart:convert';
import 'dart:io';

import 'package:djoutik_tv/data/episode_stills.dart';
import 'package:djoutik_tv/data/library.dart';
import 'package:djoutik_tv/data/net/http_gateway.dart';
import 'package:djoutik_tv/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _show = CatalogItem(
  sourceId: 's',
  kind: MediaKind.series,
  id: '1',
  title: 'La Ferme (FR)',
  cleanTitle: 'La Ferme (FR)',
  groupId: 'g',
  year: 2021,
  tmdbId: 7,
);

final _episodes = jsonEncode([
  {
    'season': 1,
    'number': 1,
    'image': {'medium': 'https://x.test/m.jpg', 'original': 'https://x.test/o'},
  },
  {'season': 1, 'number': 2, 'image': null},
]);

void main() {
  late Directory dir;
  late Library library;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('stills');
    library = Library('${dir.path}/l.db');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  EpisodeStills stills(http.Response Function(Uri) answer, List<Uri> asked) =>
      EpisodeStills(
        HttpGateway(
          client: MockClient((r) async {
            asked.add(r.url);
            return answer(r.url);
          }),
        ),
        library,
      );

  test('a translated title is found by its id, then remembered', () async {
    final asked = <Uri>[];
    final api = stills((u) {
      if (u.queryParameters['list'] == 'search') {
        return http.Response('{"query":{"search":[{"title":"Q5"}]}}', 200);
      }
      if (u.host == 'www.wikidata.org') {
        return http.Response(
          '{"entities":{"Q5":{"claims":{"P8600":[{"mainsnak":'
          '{"datavalue":{"value":"42"}}}]}}}}',
          200,
        );
      }
      return u.path == '/shows/42/episodes'
          ? http.Response(_episodes, 200)
          : http.Response('', 404);
    }, asked);
    expect(await api.find(_show), {'1:1': 'https://x.test/o'});
    final count = asked.length;
    expect(await api.find(_show), {'1:1': 'https://x.test/o'});
    expect(asked, hasLength(count));
  });

  test('the name is used when the id service refuses', () async {
    final asked = <Uri>[];
    final api = stills(
      (u) => switch (u.path) {
        '/search/shows' => http.Response(
          '[{"show":{"id":9,"name":"La Ferme","premiered":"2021-05-01"}}]',
          200,
        ),
        '/shows/9/episodes' => http.Response(_episodes, 200),
        _ => http.Response('', 500),
      },
      asked,
    );
    expect(await api.find(_show), hasLength(1));
    expect(
      asked.firstWhere((u) => u.path == '/search/shows').queryParameters['q'],
      'La Ferme',
    );
  });

  test('a failure is not remembered as "no pictures"', () async {
    var down = true;
    final api = stills(
      (u) => down
          ? http.Response('', 503)
          : u.path == '/search/shows'
          ? http.Response(
              '[{"show":{"id":9,"name":"La Ferme","premiered":"2021"}}]',
              200,
            )
          : http.Response(_episodes, u.path == '/shows/9/episodes' ? 200 : 404),
      [],
    );
    expect(await api.find(_show), isEmpty);
    down = false;
    expect(await api.find(_show), hasLength(1));
  });

  test('another show with a similar name or year is refused', () {
    final results = [
      {
        'show': {'id': 1, 'name': 'Synchro Game', 'premiered': '2026-01-01'},
      },
      {
        'show': {'id': 2, 'name': 'Synchro', 'premiered': '1999-01-01'},
      },
    ];
    expect(matchShow('Synchro', 2026, results), isNull);
    expect(matchShow('Synchro', 1999, results), 2);
  });
}
