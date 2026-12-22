import 'models.dart';
import 'titles.dart';

final _platforms = RegExp(
  r'\([^)]*(?:netflix|prime|hbo)[^)]*\)',
  caseSensitive: false,
);
final _latin = RegExp('[a-zA-Z]{2}');
final _arabic = RegExp(r'[\u0600-\u06ff\u0750-\u077f]+');
final _year = RegExp(r'\b20\d{2}\b');
final _separators = RegExp(r'\s*[|┃]+\s*');
final _brackets = RegExp(r'\(\s*([^)]*?)\s*\)');
final _spaces = RegExp(r'\s+');
final _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);

const _months = [
  ('January', 'janvier'),
  ('February', 'février'),
  ('March', 'mars'),
  ('April', 'avril'),
  ('May', 'mai'),
  ('June', 'juin'),
  ('July', 'juillet'),
  ('August', 'août'),
  ('September', 'septembre'),
  ('October', 'octobre'),
  ('November', 'novembre'),
  ('December', 'décembre'),
];

final _monthIndex = {
  for (final (i, m) in _months.indexed) normalizeText(m.$2): i,
};

const _acronyms = {
  '3D',
  '4K',
  '8K',
  'AR',
  'BBC',
  'DZ',
  'FHD',
  'FR',
  'HBO',
  'HD',
  'HDR',
  'HDR10',
  'IMAX',
  'MA',
  'PL',
  'SD',
  'TN',
  'TV',
  'UFC',
  'UHD',
  'UK',
  'US',
  'USA',
  'VF',
  'VO',
  'VOST',
  'VOSTFR',
};

const _names = <String, (String en, String fr)>{
  'FILMS RÉCEMMENT AJOUTÉS': ('Recently added', 'Ajouts récents'),
  'FILMS EN 4K (HDR) !': ('4K HDR', '4K HDR'),
  '100% DOLBY VISION HDR10': ('Dolby Vision & HDR10', 'Dolby Vision et HDR10'),
  'UHD IMAX': ('IMAX in 4K', 'IMAX en 4K'),
  'OSCAR 2026 (NOUVELLE MISE À JOUR)': ('Oscars {year}', 'Oscars {year}'),
  '3D (MULTI)': ('3D (multilingual)', '3D (multilingue)'),
  'BOX OFFICE (POPULAIRE EN CE MOMENT)': (
    'Box office hits right now',
    'Box-office du moment',
  ),
  'NOTRE SELECTION DU MOIS ( OCTOBRE )': (
    'Picks of the month ({month})',
    'Sélection du mois ({month})',
  ),
  'FILMS DE FIN D’ANNÉE': ('Holiday season', 'Fêtes de fin d’année'),
  'ANIMATION | FAMILIALE | ENFANTS': (
    'Animation, family & kids',
    'Animation, famille et enfants',
  ),
  'ARNAQUE': ('Cons & scams', 'Arnaques'),
  'ARTS MARTIAUX': ('Martial arts', 'Arts martiaux'),
  'BIOPIC': ('Biopics', 'Biopics'),
  'BRAQUAGE': ('Heists', 'Braquages'),
  'COMEDIE MUSICAL': ('Musicals', 'Comédies musicales'),
  'COMEDIE': ('Comedy', 'Comédie'),
  'COUP DE COEUR': ('Hand-picked gems', 'Coups de cœur'),
  'CATASTROPHE': ('Disaster', 'Catastrophe'),
  'CLASSIC': ('Classics', 'Classiques'),
  'DANCE': ('Dance', 'Danse'),
  'DOCUMENTAIRES | EMISSION TV': (
    'Documentaries & TV programs',
    'Documentaires et émissions TV',
  ),
  'DRAME | HISTOIRE': ('Drama & history', 'Drame et histoire'),
  'ESPIONNAGE | POLITIQUE': ('Spies & politics', 'Espionnage et politique'),
  'FANTASTIQUE | AVENTURE': ('Fantasy & adventure', 'Fantastique et aventure'),
  'FRANÇAIS': ('French movies', 'Films français'),
  'JURIDIQUE': ('Legal', 'Juridique'),
  'MARITIME': ('At sea', 'En mer'),
  'MÉDIÉVALE (MOYEN AGE)': ('Medieval', 'Moyen Âge'),
  'MAFIA | GANG': ('Mafia & gangs', 'Mafia et gangs'),
  'MANGAS': ('Manga & anime', 'Mangas et animés'),
  'MUSICAL': ('Music', 'Musique'),
  'LEGENDAIRES | ANCIENS FILMS': (
    'Legendary old movies',
    'Anciens films légendaires',
  ),
  'SC FICTION | HORREUR': ('Sci-fi & horror', 'Science-fiction et horreur'),
  'SURVIVALS | FILMS DE SURVIE': ('Survival', 'Survie'),
  'TÉLÉFILMS': ('TV movies', 'Téléfilms'),
  'THRILLER | DRAME | GUERRE': (
    'Thriller, drama & war',
    'Thriller, drame et guerre',
  ),
  'TUEUR EN SERIE': ('Serial killers', 'Tueurs en série'),
  'POLICIER | ACTION | CRIME': (
    'Police, action & crime',
    'Policier, action et crime',
  ),
  'ROMANCE': ('Romance', 'Romance'),
  'SPECTACLES | CONCERTS': ('Live shows & concerts', 'Spectacles et concerts'),
  'VENGEANCE': ('Revenge', 'Vengeance'),
  'VOITURES | CARS': ('Cars', 'Voitures'),
  'WESTERN | HISTORIQUE': ('Western & historical', 'Western et historique'),
  'WORKOUT | SPORTS': ('Fitness & sports', 'Fitness et sport'),
  'FILMS MAGHRÈBINS (DZ/MA/TN)': ('North African movies', 'Films maghrébins'),
  'VOST ARABIC | أفلام مترجمة': ('Arabic subtitles', 'Sous-titrés en arabe'),
  'افلام عربية | FILMS ARABES': ('Arabic movies', 'Films arabes'),
  'أفلام عربية قديمة | ANCIENS FILMS ARABES': (
    'Classic Arabic movies',
    'Anciens films arabes',
  ),
  'RECEMMENT AJOUTÉES': ('Recently added', 'Ajouts récents'),
  '4K HDR - MUTLI': ('4K HDR (multilingual)', '4K HDR (multilingue)'),
  'ANIMATION - ENFANT': ('Animation & kids', 'Animation et enfants'),
  'PARAMOUNT+': ('Paramount+', 'Paramount+'),
  'DISNEY +': ('Disney+', 'Disney+'),
  'TOP SELCTION': ('Top picks', 'Meilleure sélection'),
  'ACTION': ('Action', 'Action'),
  'AVENTURE | FANTASTIQUE': ('Adventure & fantasy', 'Aventure et fantastique'),
  'BRAQUAGE & ARNAQUE': ('Heists & scams', 'Braquages et arnaques'),
  'COMEDIE ANIMATION': ('Animated comedy', 'Comédie d’animation'),
  'CORÉENNE | KOREA SERIES': ('Korean shows', 'Séries coréennes'),
  'CRIME': ('Crime', 'Crime'),
  'DRAME': ('Drama', 'Drame'),
  'DOCUMENTAIRE - BIOPIC': (
    'Documentaries & biopics',
    'Documentaires et biopics',
  ),
  'BrutX ORIGINAL': ('BrutX originals', 'Créations BrutX'),
  'ESPIONNAGE & POLITIQUE': ('Spies & politics', 'Espionnage et politique'),
  'JEUNESSE': ('Youth', 'Jeunesse'),
  'HORREUR | MYSTERE': ('Horror & mystery', 'Horreur et mystère'),
  'MAFIA & GANG': ('Mafia & gangs', 'Mafia et gangs'),
  'MEDIEVAL |MOYEN AGE': ('Medieval', 'Moyen Âge'),
  'MEDECINE': ('Medical', 'Médecine'),
  'POLICIER': ('Police', 'Policier'),
  'PRISON': ('Prison', 'Prison'),
  'SCIENCE FICTION': ('Sci-fi', 'Science-fiction'),
  'SUPER-HEROS': ('Superheroes', 'Super-héros'),
  'SPORT': ('Sports', 'Sport'),
  'RÉALITÉ': ('Reality TV', 'Téléréalité'),
  'THRILLER': ('Thriller', 'Thriller'),
  'WESTERN - HISTORIQUE': ('Western & historical', 'Western et historique'),
  "70'S | 80'S |OLD| CULTES": (
    'Cult classics of the 70s & 80s',
    'Séries cultes des années 70 et 80',
  ),
  'مسلسلات عربية | SERIES ARABES': ('Arabic shows', 'Séries arabes'),
  'مسلسلات تركية | SERIES TURQUES': ('Turkish shows', 'Séries turques'),
  'رمضان 2026 | RAMADAN 2026': ('Ramadan {year}', 'Ramadan {year}'),
  'MAGHREBINE | RAMADAN': (
    'North African shows & Ramadan',
    'Séries maghrébines et ramadan',
  ),
  'PL Thriller-Action-Western-War-Horror': (
    'Thriller, action, western, war & horror (PL)',
    'Thriller, action, western, guerre et horreur (PL)',
  ),
};

final _byKey = {for (final e in _names.entries) _key(e.key).$1: e.value};

String _withoutNoise(String name) {
  final value = name.replaceAll(_platforms, ' ');
  final latin = value.replaceAll(_arabic, ' ');
  return _latin.hasMatch(latin) ? latin : value;
}

(String, String?, int?) _key(String name) {
  final value = _withoutNoise(name);
  final year = _year.firstMatch(value)?[0];
  int? month;
  final words = normalizeText(value.replaceAll(_year, ' ')).split(' ').map((w) {
    final found = _monthIndex[w];
    month ??= found;
    return found == null ? w : 'month';
  });
  return ('${words.join(' ')}${year == null ? '' : ' year'}', year, month);
}

String _sentenceCase(String part) {
  if (part != part.toUpperCase()) return part;
  var first = true;
  return part.replaceAllMapped(_word, (m) {
    final word = m[0]!;
    final start = first;
    first = false;
    if (_acronyms.contains(word)) return word;
    return start
        ? word[0] + word.substring(1).toLowerCase()
        : word.toLowerCase();
  });
}

String _tidy(String name, bool french) {
  final parts = <String>[];
  for (final raw in _withoutNoise(name).split(_separators)) {
    final part = raw
        .replaceAllMapped(_brackets, (m) => m[1]!.isEmpty ? '' : '(${m[1]})')
        .replaceAll(_spaces, ' ')
        .trim();
    if (part.isEmpty) continue;
    final text = _sentenceCase(part);
    parts.add(
      parts.isEmpty || part != part.toUpperCase() || _acronyms.contains(part)
          ? text
          : text[0].toLowerCase() + text.substring(1),
    );
  }
  if (parts.isEmpty) return name.trim();
  if (parts.length == 1) return parts.first;
  final last = parts.removeLast();
  return '${parts.join(', ')} ${french ? 'et' : '&'} $last';
}

String categoryLabel(Category category, {required bool french}) {
  if (category.kind == MediaKind.channel) return category.name;
  final (key, year, month) = _key(category.name);
  final known = _byKey[key];
  if (known == null) return _tidy(category.name, french);
  final label = french ? known.$2 : known.$1;
  if (month == null) return label.replaceAll('{year}', year ?? '');
  final names = _months[month];
  return label
      .replaceAll('{year}', year ?? '')
      .replaceAll('{month}', french ? names.$2 : names.$1);
}
