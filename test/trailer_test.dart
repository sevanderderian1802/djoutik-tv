import 'package:djoutik_tv/data/wikidata.dart';
import 'package:djoutik_tv/domain/trailer_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('trailers of another title are refused', () {
    for (final (video, name) in [
      ('Mr. Wonderful - Trailer', 'Fullmetal Alchemist : Brotherhood'),
      ("THE DEVIL'S HOUR - Bande-annonce VF", 'The Cleansing Hour'),
      ("Lou Reed's Berlin - Caroline says II", 'ظل الرئيس (EG)'),
      ('Open - Official Trailer', 'The Official'),
    ]) {
      expect(trailerMatches(video, [name]), isFalse, reason: name);
    }
  });

  test('the right trailer is kept whatever the wording', () {
    for (final (video, name) in [
      ('Battle Drone Trailer (2018) Action Movie', 'Battle Drone (True FR)'),
      ('The Gold | Trailer - BBC', 'The Gold : Le casse du siècle'),
      ('Bande annonce Le medaillon', 'Le Médaillon'),
      ('IT - Official Trailer', 'It'),
      ('Fullmetal Alchemist Brotherhood Trailer', 'Fullmetal Alchemist'),
    ]) {
      expect(trailerMatches(video, [name]), isTrue, reason: name);
    }
    expect(
      trailerMatches('Freaks - Bande annonce 2016 HD', [
        'Freaks, la monstrueuse parade',
        'Freaks',
      ]),
      isTrue,
    );
    expect(
      trailerMatches('Back To The Future (1985) Theatrical Trailer', [
        'Retour vers le futur',
        'Back to the Future',
      ]),
      isTrue,
    );
  });

  test('official names are read from every place they are kept', () {
    final known = parseEntity({
      'labels': {
        'fr': {'value': 'Larguées'},
      },
      'aliases': {
        'en': [
          {'value': 'Snatched'},
        ],
      },
      'claims': {
        'P1476': [
          {
            'mainsnak': {
              'datavalue': {
                'value': {'text': 'Original', 'language': 'en'},
              },
            },
          },
        ],
        'P345': [
          {
            'mainsnak': {
              'datavalue': {'value': 'tt1'},
            },
          },
        ],
      },
    });
    expect(known.names, ['Larguées', 'Original', 'Snatched']);
    expect(known.imdb, 'tt1');
  });
}
