import 'package:djoutik_tv/domain/categories.dart';
import 'package:djoutik_tv/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

String label(String name, {MediaKind kind = MediaKind.movie, bool fr = true}) =>
    categoryLabel(
      Category(id: '1', kind: kind, name: name),
      french: fr,
    );

const provider = {
  MediaKind.movie: [
    ('FILMS RÉCEMMENT AJOUTÉS', 'Recently added', 'Ajouts récents'),
    ('FILMS EN 4K (HDR) !', '4K HDR', '4K HDR'),
    (
      '100% DOLBY VISION HDR10',
      'Dolby Vision & HDR10',
      'Dolby Vision et HDR10',
    ),
    ('UHD IMAX', 'IMAX in 4K', 'IMAX en 4K'),
    ('OSCAR 2026 (NOUVELLE MISE À JOUR)', 'Oscars 2026', 'Oscars 2026'),
    ('3D (MULTI)', '3D (multilingual)', '3D (multilingue)'),
    (
      'BOX OFFICE (POPULAIRE EN CE MOMENT)',
      'Box office hits right now',
      'Box-office du moment',
    ),
    (
      'NOTRE SELECTION DU MOIS ( OCTOBRE )',
      'Picks of the month (October)',
      'Sélection du mois (octobre)',
    ),
    ('FILMS DE FIN D’ANNÉE', 'Holiday season', 'Fêtes de fin d’année'),
    (
      'ANIMATION | FAMILIALE | ENFANTS',
      'Animation, family & kids',
      'Animation, famille et enfants',
    ),
    ('ARNAQUE', 'Cons & scams', 'Arnaques'),
    ('ARTS MARTIAUX', 'Martial arts', 'Arts martiaux'),
    ('BIOPIC', 'Biopics', 'Biopics'),
    ('BRAQUAGE', 'Heists', 'Braquages'),
    ('COMEDIE MUSICAL', 'Musicals', 'Comédies musicales'),
    ('COMEDIE', 'Comedy', 'Comédie'),
    ('COUP DE COEUR', 'Hand-picked gems', 'Coups de cœur'),
    ('CATASTROPHE', 'Disaster', 'Catastrophe'),
    ('CLASSIC', 'Classics', 'Classiques'),
    ('DANCE', 'Dance', 'Danse'),
    (
      'DOCUMENTAIRES | EMISSION TV',
      'Documentaries & TV programs',
      'Documentaires et émissions TV',
    ),
    ('DRAME | HISTOIRE', 'Drama & history', 'Drame et histoire'),
    ('ESPIONNAGE | POLITIQUE', 'Spies & politics', 'Espionnage et politique'),
    (
      'FANTASTIQUE | AVENTURE',
      'Fantasy & adventure',
      'Fantastique et aventure',
    ),
    ('FRANÇAIS', 'French movies', 'Films français'),
    ('JURIDIQUE', 'Legal', 'Juridique'),
    ('MARITIME', 'At sea', 'En mer'),
    ('MÉDIÉVALE (MOYEN AGE)', 'Medieval', 'Moyen Âge'),
    ('MAFIA | GANG', 'Mafia & gangs', 'Mafia et gangs'),
    ('MANGAS', 'Manga & anime', 'Mangas et animés'),
    ('MUSICAL', 'Music', 'Musique'),
    (
      'LEGENDAIRES | ANCIENS FILMS',
      'Legendary old movies',
      'Anciens films légendaires',
    ),
    ('SC FICTION | HORREUR', 'Sci-fi & horror', 'Science-fiction et horreur'),
    ('SURVIVALS | FILMS DE SURVIE', 'Survival', 'Survie'),
    ('TÉLÉFILMS', 'TV movies', 'Téléfilms'),
    (
      'THRILLER | DRAME | GUERRE',
      'Thriller, drama & war',
      'Thriller, drame et guerre',
    ),
    ('TUEUR EN SERIE', 'Serial killers', 'Tueurs en série'),
    (
      'POLICIER | ACTION | CRIME',
      'Police, action & crime',
      'Policier, action et crime',
    ),
    ('ROMANCE', 'Romance', 'Romance'),
    (
      'SPECTACLES | CONCERTS',
      'Live shows & concerts',
      'Spectacles et concerts',
    ),
    ('VENGEANCE', 'Revenge', 'Vengeance'),
    ('VOITURES | CARS', 'Cars', 'Voitures'),
    ('WESTERN | HISTORIQUE', 'Western & historical', 'Western et historique'),
    ('WORKOUT | SPORTS', 'Fitness & sports', 'Fitness et sport'),
    ('FILMS MAGHRÈBINS (DZ/MA/TN)', 'North African movies', 'Films maghrébins'),
    ('VOST ARABIC | أفلام مترجمة', 'Arabic subtitles', 'Sous-titrés en arabe'),
    ('افلام عربية | FILMS ARABES', 'Arabic movies', 'Films arabes'),
    (
      'أفلام عربية قديمة | ANCIENS FILMS ARABES',
      'Classic Arabic movies',
      'Anciens films arabes',
    ),
  ],
  MediaKind.series: [
    ('RECEMMENT AJOUTÉES', 'Recently added', 'Ajouts récents'),
    ('4K HDR - MUTLI', '4K HDR (multilingual)', '4K HDR (multilingue)'),
    (
      'ANIMATION - ENFANT ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Animation & kids',
      'Animation et enfants',
    ),
    ('PARAMOUNT+', 'Paramount+', 'Paramount+'),
    ('DISNEY +', 'Disney+', 'Disney+'),
    (
      'TOP SELCTION ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Top picks',
      'Meilleure sélection',
    ),
    (
      'ACTION ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Action',
      'Action',
    ),
    (
      'AVENTURE | FANTASTIQUE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Adventure & fantasy',
      'Aventure et fantastique',
    ),
    (
      'BRAQUAGE & ARNAQUE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Heists & scams',
      'Braquages et arnaques',
    ),
    (
      'COMEDIE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Comedy',
      'Comédie',
    ),
    (
      'COMEDIE ANIMATION ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Animated comedy',
      'Comédie d’animation',
    ),
    (
      'CORÉENNE | KOREA SERIES ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Korean shows',
      'Séries coréennes',
    ),
    (
      'CRIME ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Crime',
      'Crime',
    ),
    (
      'DRAME ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Drama',
      'Drame',
    ),
    (
      'DOCUMENTAIRE - BIOPIC ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Documentaries & biopics',
      'Documentaires et biopics',
    ),
    ('BrutX ORIGINAL', 'BrutX originals', 'Créations BrutX'),
    (
      'ESPIONNAGE & POLITIQUE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Spies & politics',
      'Espionnage et politique',
    ),
    (
      'JURIDIQUE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Legal',
      'Juridique',
    ),
    (
      'JEUNESSE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Youth',
      'Jeunesse',
    ),
    (
      'HORREUR | MYSTERE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Horror & mystery',
      'Horreur et mystère',
    ),
    (
      'MAFIA & GANG ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Mafia & gangs',
      'Mafia et gangs',
    ),
    ('MANGAS', 'Manga & anime', 'Mangas et animés'),
    (
      'MEDIEVAL |MOYEN AGE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Medieval',
      'Moyen Âge',
    ),
    (
      'MEDECINE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Medical',
      'Médecine',
    ),
    (
      'MUSICAL ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Music',
      'Musique',
    ),
    (
      'POLICIER ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Police',
      'Policier',
    ),
    (
      'PRISON ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Prison',
      'Prison',
    ),
    (
      'SCIENCE FICTION ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Sci-fi',
      'Science-fiction',
    ),
    (
      'SUPER-HEROS ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Superheroes',
      'Super-héros',
    ),
    (
      'SPORT ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Sports',
      'Sport',
    ),
    (
      'ROMANCE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Romance',
      'Romance',
    ),
    (
      'RÉALITÉ ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Reality TV',
      'Téléréalité',
    ),
    (
      'TUEUR EN SERIE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Serial killers',
      'Tueurs en série',
    ),
    (
      'THRILLER ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Thriller',
      'Thriller',
    ),
    (
      'WESTERN - HISTORIQUE ( NETFLIX| PRIME | HBO | APPLE TV+ | STARZ | PARAMOUNT+ )',
      'Western & historical',
      'Western et historique',
    ),
    (
      "70'S | 80'S |OLD| CULTES",
      'Cult classics of the 70s & 80s',
      'Séries cultes des années 70 et 80',
    ),
    ('مسلسلات عربية | SERIES ARABES', 'Arabic shows', 'Séries arabes'),
    ('مسلسلات تركية | SERIES TURQUES', 'Turkish shows', 'Séries turques'),
    ('رمضان 2026 | RAMADAN 2026', 'Ramadan 2026', 'Ramadan 2026'),
    (
      'MAGHREBINE | RAMADAN',
      'North African shows & Ramadan',
      'Séries maghrébines et ramadan',
    ),
    (
      'PL Thriller-Action-Western-War-Horror',
      'Thriller, action, western, war & horror (PL)',
      'Thriller, action, western, guerre et horreur (PL)',
    ),
  ],
};

void main() {
  for (final MapEntry(key: kind, value: rows) in provider.entries) {
    test('every ${kind.name} category gets a clear and distinct name', () {
      for (final (name, en, fr) in rows) {
        expect(label(name, kind: kind, fr: false), en);
        expect(label(name, kind: kind), fr);
      }
      expect({for (final r in rows) r.$2}, hasLength(rows.length));
      expect({for (final r in rows) r.$3}, hasLength(rows.length));
    });
  }

  test('changing years and months are kept', () {
    expect(label('OSCAR 2027 (NOUVELLE MISE À JOUR)'), 'Oscars 2027');
    expect(
      label('NOTRE SELECTION DU MOIS ( DÉCEMBRE )'),
      'Sélection du mois (décembre)',
    );
    expect(
      label('NOTRE SELECTION DU MOIS ( AOUT )', fr: false),
      'Picks of the month (August)',
    );
  });

  test('unknown categories are tidied without losing words', () {
    expect(label('NOUVEAU GENRE ( NETFLIX| PRIME | HBO )'), 'Nouveau genre');
    expect(label('ESPACE | ROBOTS | 4K'), 'Espace, robots et 4K');
    expect(label('Films du Québec'), 'Films du Québec');
    expect(label('أفلام'), 'أفلام');
    expect(label('| |'), '| |');
  });

  test('channel categories keep their provider name', () {
    expect(
      label('FR SPORTS (France)', kind: MediaKind.channel),
      'FR SPORTS (France)',
    );
  });
}
