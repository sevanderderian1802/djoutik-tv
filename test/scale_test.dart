import 'dart:io';

import 'package:djoutik_tv/data/catalog_importer.dart';
import 'package:djoutik_tv/data/database/schema.dart';
import 'package:djoutik_tv/data/library.dart';
import 'package:djoutik_tv/data/xtream/xtream_api.dart';
import 'package:djoutik_tv/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

const _words = [
  'night',
  'river',
  'king',
  'shadow',
  'love',
  'star',
  'city',
  'last',
  'house',
  'lune',
  'maison',
  'guerre',
  'retour',
  'secret',
  'dragon',
  'ocean',
  'winter',
  'monde',
  'silence',
  'fire',
  'blood',
  'garden',
  'machine',
  'voyage',
  'enfant',
  'hunter',
  'empire',
  'lost',
  'dark',
  'golden',
  'broken',
  'hidden',
  'final',
];

void main() {
  test('100,000 items import and search quickly', () {
    final dir = Directory.systemTemp.createTempSync('djoutik_scale');
    final path = '${dir.path}/library.db';
    addTearDown(() => dir.deleteSync(recursive: true));
    final json = [
      for (var i = 0; i < 100000; i++)
        {
          'stream_id': i,
          'name':
              '|FR| ${_words[i % 33]} ${_words[(i ~/ 33) % 33]} ${_words[(i ~/ 1089) % 33]} ${i ~/ 7} (${1950 + i % 75}) 4K',
          'category_id': '${i % 200}',
          'added': i,
        },
    ];
    final clock = Stopwatch()..start();
    final items = parseItems('s', MediaKind.movie, json);
    final parsed = clock.elapsedMilliseconds;
    final db = openDatabase(path);
    storeCatalog(db, 's', items, const []);
    db.close();
    final stored = clock.elapsedMilliseconds - parsed;

    final library = Library(path);
    addTearDown(library.close);
    var slowest = 0;
    final report = StringBuffer();
    for (final q in [
      'n',
      'ni',
      'night',
      'night river',
      'nihgt rivr',
      'drgon',
    ]) {
      library.search('s', q);
      final s = Stopwatch()..start();
      final hits = library.search('s', q);
      s.stop();
      report.write('"$q" ${s.elapsedMilliseconds}ms (${hits.length})  ');
      if (s.elapsedMilliseconds > slowest) slowest = s.elapsedMilliseconds;
      expect(hits, isNotEmpty, reason: q);
    }
    // ignore: avoid_print
    print('parse ${parsed}ms, store ${stored}ms, $report');
    expect(slowest, lessThan(100));
  });
}
