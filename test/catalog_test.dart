import 'dart:io';

import 'package:djoutik_tv/data/catalog_importer.dart';
import 'package:djoutik_tv/data/epg/xmltv.dart';
import 'package:djoutik_tv/data/library.dart';
import 'package:djoutik_tv/data/net/http_gateway.dart';
import 'package:djoutik_tv/data/xtream/xtream_api.dart';
import 'package:djoutik_tv/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/mock_server/server.dart';

void main() {
  late Directory dir;
  late MockServer server;
  late String path;
  late PlaylistSource source;
  late Library library;
  late CatalogImporter importer;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('djoutik_test');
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
    importer = CatalogImporter(databasePath: path, userAgent: 'test');
  });

  tearDown(() async {
    library.close();
    await server.close();
    dir.deleteSync(recursive: true);
  });

  List<String> found(String q) =>
      library.search('s1', q).map((h) => h.item.cleanTitle).toList();

  test('imports a messy Xtream playlist and groups versions', () async {
    final counts = await importer.refresh(source);
    expect((counts.movies, counts.series, counts.channels), (9, 2, 2));
    final bunny = library.search('s1', 'big buck').first.item;
    expect(bunny.versionCount, 2);
    expect(
      library.versions('s1', MediaKind.movie, bunny.groupId),
      hasLength(2),
    );
    expect(library.categories('s1', MediaKind.channel), hasLength(2));

    await importer.refresh(source);
    expect(library.count('s1', MediaKind.movie), 9);
    expect(found('sintel'), ['Sintel']);
  });

  test('search handles accents, prefixes, typos and word order', () async {
    await importer.refresh(source);
    expect(found('amelie').first, contains('Amélie'));
    expect(found('AMÉL').first, contains('Amélie'));
    expect(found('intersteller').first, 'Interstellar');
    expect(found('intouchable').first, 'Intouchables');
    expect(found('intuochables').first, 'Intouchables');
    expect(found('bunny big').first, 'Big Buck Bunny');
    expect(found('big buk buny').first, 'Big Buck Bunny');
    expect(found('1917').first, '1917');
    expect(found('1918'), isEmpty);
    expect(found('tf1').first, 'TF1');
    expect(found('canal+').first, startsWith('Canal'));
    expect(found('zzzzqqq'), isEmpty);
    expect(found('"* OR ('), isEmpty);
  });

  test('hidden categories disappear from lists and search', () async {
    await importer.refresh(source);
    final sport = library
        .categories('s1', MediaKind.channel)
        .firstWhere((c) => c.name.contains('SPORT'));
    library.setCategoryHidden('s1', sport, true);
    expect(found('canal'), isEmpty);
    expect(library.titles('s1', MediaKind.channel), hasLength(1));
    await importer.refresh(source);
    expect(found('canal'), isEmpty);
  });

  test('series details accept maps and nested lists', () async {
    final api = XtreamApi(source, HttpGateway());
    final a = await api.series('300');
    expect(a.episodes.map((e) => (e.season, e.number)), [
      (1, 1),
      (1, 2),
      (1, 3),
      (2, 1),
    ]);
    expect(a.episodes.first.title, 'Part 1');
    expect((await api.series('301')).episodes.single.title, 'Llama');
    expect(await api.serverOffset(), const Duration(hours: 1));
  });

  test('imports the guide and finds programmes', () async {
    await importer.refresh(source);
    expect(await importer.refreshGuide(source), 48);
    final tf1 = library.search('s1', 'tf1').first.item;
    expect(library.nowPlaying('s1', tf1)!.title, 'Programme 0');
    expect(
      library.searchProgrammes('s1', 'meteo').single.programme.title,
      'Météo & Ciné',
    );
  });

  test('imports M3U, keeping quoted commas and 24/7 channels', () async {
    final m3uSource = PlaylistSource(
      id: 'm1',
      name: 'List',
      type: SourceType.m3u,
      m3uUrl: 'http://127.0.0.1:${server.port}/list.m3u',
    );
    final counts = await importer.refresh(m3uSource);
    expect((counts.movies, counts.series, counts.channels), (1, 1, 2));
    final series = library.titles('m1', MediaKind.series).single;
    expect(library.episodes('m1', series.id), hasLength(2));
    final names = library
        .categories('m1', MediaKind.channel)
        .map((c) => c.name);
    expect(names, contains('France, TNT'));
    expect(library.syncState('m1').epgUrl, endsWith('/xmltv.php'));
  });

  test('wrong login fails and keeps the existing catalog', () async {
    await importer.refresh(source);
    final bad = PlaylistSource.fromJson({...source.toJson(), 'password': 'x'});
    await expectLater(
      importer.refresh(bad),
      throwsA(
        isA<SourceException>().having(
          (e) => e.failure,
          'failure',
          SourceFailure.credentials,
        ),
      ),
    );
    expect(library.count('s1', MediaKind.movie), 9);
  });

  test('progress, continue watching, my list and favorites', () async {
    await importer.refresh(source);
    library.saveProfile(const Profile(id: 'p', name: 'A', color: 1));
    final movie = library.search('s1', 'sintel').first.item;
    void at(int seconds) => library.saveProgress(
      'p',
      movie,
      position: Duration(seconds: seconds),
      duration: const Duration(seconds: 6000),
    );
    at(1200);
    expect(library.continueWatching('s1', 'p').single.progress.fraction, 0.2);
    expect(library.continueWatching('s1', 'other'), isEmpty);
    at(5900);
    expect(library.continueWatching('s1', 'p'), isEmpty);
    expect(library.watchAgain('s1', 'p'), hasLength(1));

    final series = library.search('s1', 'pioneer').first.item;
    library.saveEpisodes(
      series,
      (await XtreamApi(source, HttpGateway()).series('300')).episodes,
    );
    void episode(int s, int e) => library.saveProgress(
      'p',
      series,
      season: s,
      episode: e,
      position: const Duration(seconds: 179),
      duration: const Duration(seconds: 180),
    );
    episode(1, 1);
    expect(library.continueWatching('s1', 'p').single.item.key, series.key);
    episode(2, 1);
    expect(library.continueWatching('s1', 'p'), isEmpty);
    expect(library.searchEpisodes('s1', 'return').single.episode.season, 2);

    library.setMyList('p', movie, true);
    await importer.refresh(source);
    expect(library.myList('s1', 'p').single.cleanTitle, 'Sintel');
  });

  test('errors and logs never contain credentials', () {
    const url =
        'http://h.tv/movie/john/pa55/1.mkv http://h.tv/player_api.php?username=john&password=pa55';
    final text = SourceException(SourceFailure.server, url).toString();
    expect(text, isNot(contains('john')));
    expect(text, isNot(contains('pa55')));
  });

  test('XMLTV offsets', () {
    expect(
      parseXmltvTime('20260101120000 +0200'),
      DateTime.utc(2026, 1, 1, 10),
    );
    expect(parseXmltvTime('bad'), isNull);
  });
}
