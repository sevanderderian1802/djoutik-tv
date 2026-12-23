import 'dart:io';

import 'package:djoutik_tv/data/catalog_importer.dart';
import 'package:djoutik_tv/data/database/schema.dart';
import 'package:djoutik_tv/data/library.dart';
import 'package:djoutik_tv/data/metadata_collector.dart';
import 'package:djoutik_tv/data/net/http_gateway.dart';
import 'package:djoutik_tv/data/people_photos.dart';
import 'package:djoutik_tv/data/recommender.dart';
import 'package:djoutik_tv/data/xtream/xtream_api.dart';
import 'package:djoutik_tv/domain/genres.dart';
import 'package:djoutik_tv/domain/models.dart';
import 'package:djoutik_tv/domain/taste.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'support/downgrade.dart';

import '../tool/mock_server/server.dart';

TitleRef at(int i) => (kind: 0, group: '$i');

TasteIndex sample() {
  final index = TasteIndex();
  for (var i = 0; i < 120; i++) {
    final (genre, topic) = switch (i % 4) {
      0 => (Genre.horror, 'haunted house demon possession'),
      1 => (Genre.comedy, 'wedding misunderstanding holiday neighbours'),
      2 => (Genre.scifi, 'spaceship planet colony robots'),
      _ => (Genre.crime, 'detective murder police cartel'),
    };
    index.put(
      TitleFacts(
        kind: 0,
        group: '$i',
        title: 'Title $i',
        genres: [genre, if (i % 3 == 0) Genre.drama],
        cast: ['Actor ${i % 17}', 'Extra $i'],
        directors: ['Director ${i % 23}'],
        plot: '$topic number$i',
        category: 'c',
        year: 1990 + i % 30,
        rating: 5 + i % 4,
      ),
    );
  }
  return index;
}

void main() {
  test('likes lead to more of the same, never what was already seen', () {
    final taste = sample().taste([
      TasteSignal(at(2), 1.4, SignalSource.rated),
      TasteSignal(at(6), 1, SignalSource.watched),
    ]);
    final picks = taste.picks(limit: 12);
    expect(picks.map((m) => m.ref), isNot(contains(at(2))));
    expect(picks.map((m) => m.ref), isNot(contains(at(6))));
    final science = picks.where((m) => int.parse(m.ref.group) % 4 == 2);
    expect(science.length, greaterThanOrEqualTo(9));
    expect(picks.first.percent, greaterThan(80));
    expect(picks.map((m) => m.ref).toSet().length, picks.length);
  });

  test('a dislike pushes its kind down', () {
    final index = sample();
    double horror(Taste t) =>
        t.percent(at(40))!.toDouble() - t.percent(at(41))!;
    final neutral = index.taste([TasteSignal(at(2), 1, SignalSource.watched)]);
    final averse = index.taste([
      TasteSignal(at(2), 1, SignalSource.watched),
      TasteSignal(at(0), -1.6, SignalSource.rated),
    ]);
    expect(horror(averse), lessThan(horror(neutral)));
  });

  test('similar titles share the subject and say why', () {
    final taste = sample().taste(const []);
    expect(taste.ready, isFalse);
    expect(taste.picks(), isEmpty);
    final similar = taste.similar(at(3), limit: 8);
    expect(similar.map((m) => m.ref), isNot(contains(at(3))));
    expect(similar.every((m) => int.parse(m.ref.group) % 4 == 3), isTrue);
    expect(similar.every((m) => m.percent == null), isTrue);
    final shared = taste
        .similar(at(3), limit: 100)
        .firstWhere((m) => m.ref == at(3 + 17 * 4));
    expect(shared.reason, (kind: ReasonKind.person, text: 'Actor 3'));
  });

  test('starters are varied and empty or bare catalogs do not fail', () {
    final starters = sample().taste(const []).starters(limit: 20);
    expect(starters.length, greaterThanOrEqualTo(16));
    final empty = TasteIndex().taste([
      TasteSignal(at(1), 1, SignalSource.watched),
    ]);
    expect(empty.picks(), isEmpty);
    expect(empty.similar(at(1)), isEmpty);
    final bare = TasteIndex()
      ..put(const TitleFacts(kind: 0, group: '1', title: 'A'))
      ..put(const TitleFacts(kind: 0, group: '2', title: 'B'));
    final taste = bare.taste([TasteSignal(at(1), 1, SignalSource.watched)]);
    expect(taste.picks().single.ref, at(2));
    expect(taste.similar(at(1)).single.ref, at(2));
  });

  test('watching counts by how much was seen and how long ago', () {
    double movie(double fraction, int days, {int finished = 0}) => watchWeight(
      series: false,
      finished: finished,
      fraction: fraction,
      position: Duration(minutes: (fraction * 100).round()),
      age: Duration(days: days),
    );
    expect(movie(1, 1, finished: 1), greaterThan(movie(0.7, 1)));
    expect(movie(1, 1, finished: 1), greaterThan(movie(1, 400, finished: 1)));
    expect(movie(0.1, 30), isNegative);
    expect(movie(0.1, 0), isNonNegative);
  });

  test('reads genres, trailers and names from messy provider text', () {
    expect(parseGenres('Drame / Mystère / Science-Fiction & Fantastique'), [
      Genre.drama,
      Genre.mystery,
      Genre.scifi,
      Genre.fantasy,
    ]);
    expect(parseGenres('Action & Adventure'), [Genre.action, Genre.adventure]);
    expect(parseGenres(null), isEmpty);
    expect(youtubeKey('cXWcaO338-g'), 'cXWcaO338-g');
    expect(youtubeKey('https://youtu.be/cXWcaO338-g?t=3'), 'cXWcaO338-g');
    expect(
      youtubeKey('https://www.youtube.com/watch?v=cXWcaO338-g&x=1'),
      'cXWcaO338-g',
    );
    expect(youtubeKey('n/a'), isNull);
    final m = parseMetadata({
      'cast': 'Omar Sy, , Omar Sy,François Cluzet',
      'plot': '',
      'backdrop_path': <String>[],
    });
    expect(m.cast, ['Omar Sy', 'François Cluzet']);
    expect(m.plot, isNull);
  });

  test('a vague type is completed from the description', () {
    expect(
      enrichGenres([Genre.drama], 'Un professeur vend de la méthamphétamine.'),
      [Genre.drama, Genre.crime],
    );
    expect(enrichGenres([Genre.drama], 'Le règne de la reine Élisabeth II'), [
      Genre.drama,
      Genre.history,
    ]);
    expect(enrichGenres([Genre.comedy], 'La mafia et la reine'), [
      Genre.comedy,
    ]);
    expect(enrichGenres([], null), isEmpty);
  });

  test('photos only come from people who work on screen', () {
    final found = parsePhotos(
      ['omar sy', 'John Smith', 'Nobody'],
      {
        'query': {
          'normalized': [
            {'from': 'omar sy', 'to': 'Omar Sy'},
          ],
          'pages': [
            {
              'title': 'Omar Sy',
              'thumbnail': {'source': 'https://a.b/o.jpg'},
              'description': 'French actor',
            },
            {
              'title': 'John Smith',
              'thumbnail': {'source': 'https://a.b/j.jpg'},
              'description': 'English explorer',
            },
            {'title': 'Nobody', 'missing': true},
          ],
        },
      },
    );
    expect(found, {'omar sy': 'https://a.b/o.jpg'});
  });

  group('with a provider', () {
    late Directory dir;
    late String path;
    late MockServer server;
    late PlaylistSource source;
    late Library library;
    late XtreamApi api;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('djoutik_taste');
      path = '${dir.path}/library.db';
      server = await MockServer.start();
      source = PlaylistSource(
        id: 's1',
        name: 'Demo',
        type: SourceType.xtream,
        host: 'http://127.0.0.1:${server.port}',
        username: username,
        password: password,
      );
      library = Library(path);
      await CatalogImporter(databasePath: path, userAgent: 't').refresh(source);
      api = XtreamApi(source, HttpGateway());
    });
    tearDown(() async {
      library.close();
      await server.close();
      dir.deleteSync(recursive: true);
    });

    MetadataCollector collector({bool wifi = true, bool broken = false}) =>
        MetadataCollector(
          source: 's1',
          library: library,
          fetch: (i) => broken
              ? throw const SourceException(SourceFailure.server)
              : api.movie(i.id),
          mayRun: () => true,
          unmetered: () async => wifi,
          onProgress: () {},
          pause: Duration.zero,
          idle: const Duration(milliseconds: 5),
        );
    CatalogItem movie(String name) => library.search('s1', name).first.item;

    test('collects, learns, and survives a catalog refresh', () async {
      final series = library.titles('s1', MediaKind.series).first;
      expect(library.metadata(series)!.cast.first, 'James Rich');
      expect(library.metadata(series)!.trailer, 'aqz-KE-bpKQ');
      final before = library.metadataProgress('s1');
      expect(before.done, lessThan(before.total));
      await collector().run();
      expect(library.missingMetadata('s1'), isEmpty);
      expect(
        library.withPerson('s1', 'Omar Sy').single.cleanTitle,
        'Intouchables',
      );

      final worker = Recommender(path);
      addTearDown(worker.close);
      expect((await worker.home('s1', 'p')).picks, isEmpty);
      library.setFeedback('p', movie('Interstellar'), 2);
      final home = await worker.home('s1', 'p');
      final first = home.picks[null]!.map((m) => m.ref.group).toList();
      expect(first, isNot(contains(movie('Interstellar').groupId)));
      expect(
        first.indexOf(movie('Tears of Steel').groupId),
        lessThan(first.indexOf(movie('Big Buck Bunny').groupId)),
      );
      await CatalogImporter(databasePath: path, userAgent: 't').refresh(source);
      expect(library.missingMetadata('s1'), isEmpty);
      final open = movie('Sintel');
      final title = await worker.title('s1', 'p', (
        kind: 0,
        group: open.groupId,
      ));
      expect(title.similar, isNotEmpty);
      expect(
        title.similar.map((m) => m.ref.group),
        isNot(contains(open.groupId)),
      );

      final category = library
          .categories('s1', MediaKind.movie)
          .firstWhere((c) => c.id == '11');
      final robots = movie('Tears of Steel').groupId;
      library.setCategoryHidden('s1', category, true);
      final filtered = await worker.home('s1', 'p');
      expect(
        filtered.picks[null]!.map((m) => m.ref.group),
        isNot(contains(robots)),
      );
    });

    test('on mobile data only titles you used are looked up', () async {
      library.setMyList('p', movie('Sintel'), true);
      final job = collector(wifi: false);
      final done = job.run();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      job.stop();
      await done;
      expect(library.metadata(movie('Sintel'))?.complete, isTrue);
      expect(library.metadata(movie('Interstellar'))?.complete, isNot(true));
    });
  });

  test('upgrading keeps history and asks for a fresh catalog', () {
    final dir = Directory.systemTemp.createTempSync('djoutik_upgrade');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/old.db';
    Library(path).close();
    final old = sqlite3.open(path);
    removeSyncSchema(old);
    old
      ..execute('DROP TABLE metadata')
      ..execute('DROP TABLE feedback')
      ..execute("INSERT INTO profiles VALUES('p','Me',1,1)")
      ..execute("INSERT INTO sync_state(source_id, refreshed) VALUES('s', 5)")
      ..userVersion = 1
      ..close();
    final library = Library(path);
    addTearDown(library.close);
    expect(library.profiles().single.name, 'Me');
    expect(library.syncState('s').refreshed, isNull);
    expect(openDatabase(path).userVersion, 4);
  });
}
