import 'package:djoutik_tv/domain/models.dart';
import 'package:djoutik_tv/domain/titles.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseTitle', () {
    final cases = <String, (String, int?, String?, List<String>)>{
      '1917': ('1917', null, null, []),
      '1917 (2019)': ('1917', 2019, null, []),
      '2012': ('2012', null, null, []),
      '|FR| Le Dîner de Cons (1998) 4K': (
        'Le Dîner de Cons',
        1998,
        'FR',
        ['4K'],
      ),
      'FR - Intouchables 2011 FHD': ('Intouchables', 2011, 'FR', ['Full HD']),
      'IT': ('IT', null, null, []),
      'It (2017) [MULTI]': ('It', 2017, null, ['MULTI']),
      'Up': ('Up', null, null, []),
      'X-Men': ('X-Men', null, null, []),
      'Blade Runner 2049 (2017)': ('Blade Runner 2049', 2017, null, []),
      'Dune - Part Two - 2024 HDR10+ VOSTFR': (
        'Dune - Part Two',
        2024,
        null,
        ['HDR10+', 'VOSTFR'],
      ),
      '4K': ('4K', null, null, []),
      '(500) Days of Summer': ('(500) Days of Summer', null, null, []),
    };
    cases.forEach((raw, expected) {
      test(raw, () {
        final t = parseTitle(raw);
        expect(t.clean, expected.$1);
        expect(t.year, expected.$2);
        expect(t.language, expected.$3);
        expect(t.tags, expected.$4);
      });
    });

    test('never returns an empty title', () {
      for (final raw in ['HD', '|FR|', '[4K]', '(2020)', '---', '★']) {
        expect(parseTitle(raw).clean, isNotEmpty, reason: raw);
      }
    });

    test('channels', () {
      final t = parseTitle('|FR| TF1 FHD ᴿᴬᵂ', channel: true);
      expect(t.clean, 'TF1');
      expect(t.language, 'FR');
      expect(t.tags, contains('Full HD'));
    });
  });

  test('versions share a group, remakes do not', () {
    String g(String s) => groupIdFor(parseTitle(s));
    expect(g('|FR| Amélie (2001) 4K'), g('Amelie 2001 VOSTFR'));
    expect(g('Dune (1984)'), isNot(g('Dune (2021)')));
  });

  test('parseEpisode', () {
    final a = parseEpisode('|FR| Lupin S01 E02')!;
    expect((a.season, a.episode), (1, 2));
    expect(parseTitle(a.seriesTitle).clean, 'Lupin');
    expect(parseEpisode('Dark.S03EP08')!.episode, 8);
    expect(parseEpisode('Friends 2x11')!.season, 2);
    expect(parseEpisode('Apollo 13'), isNull);
  });

  test('normalizeText folds accents and punctuation', () {
    expect(normalizeText("L'Été Où Cœur"), 'l ete ou coeur');
    expect(normalizeText("Ocean's Eleven"), 'oceans eleven');
    expect(normalizeText("d’Amélie"), 'd amelie');
    expect(normalizeText('Spider-Man: No Way Home'), 'spider man no way home');
  });

  test('source address parsing', () {
    expect(
      PlaylistSource.normalizeHost('demo.tv:8080/player_api.php'),
      'http://demo.tv:8080',
    );
    final x = PlaylistSource.xtreamFromM3u(
      'http://demo.tv:80/get.php?username=a&password=b&type=m3u_plus',
    )!;
    expect((x.username, x.password), ('a', 'b'));
    expect(PlaylistSource.xtreamFromM3u('http://demo.tv/list.m3u'), isNull);
  });

  test('mistyped server addresses are repaired', () {
    for (final v in [
      'http://tv.example.org',
      'tv.example.org',
      'Http://tv.example.org ',
      'http://tv.example. org',
      'http:// tv.example.org',
      'http//tv.example.org',
      'http:/tv.example.org',
      'http:tv.example.org',
      'http://http://tv.example.org',
      'http://tv.example.org\u200b',
      'http://tv.example.org/get.php?username=a&password=b',
    ]) {
      expect(PlaylistSource.normalizeHost(v), 'http://tv.example.org');
    }
    expect(
      PlaylistSource.normalizeHost('https://tv.example.org:8443/'),
      'https://tv.example.org:8443',
    );
    expect(
      PlaylistSource.normalizeHost('httptv.org:8080'),
      'http://httptv.org:8080',
    );
    expect(
      PlaylistSource.normalizeHost('not/an address?'),
      'http://not/anaddress',
    );
    expect(PlaylistSource.normalizeHost('é è'), isEmpty);
  });
}
