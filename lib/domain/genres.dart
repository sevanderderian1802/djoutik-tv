import 'titles.dart';

enum Genre {
  action('Action', 'Action', ['action', 'arts martiaux', 'martial']),
  adventure('Adventure', 'Aventure', ['aventure', 'adventure']),
  animation('Animation', 'Animation', ['animation', 'anime']),
  comedy('Comedy', 'Comédie', ['comedie', 'comedy', 'humour']),
  crime('Crime', 'Policier', ['crime', 'policier']),
  documentary('Documentary', 'Documentaire', ['documenta']),
  drama('Drama', 'Drame', ['drame', 'drama']),
  family('Family', 'Famille', ['famil', 'kids', 'enfant', 'jeunesse']),
  fantasy('Fantasy', 'Fantastique', ['fantas']),
  history('History', 'Histoire', ['histoire', 'histori', 'biograph']),
  horror('Horror', 'Horreur', ['horreur', 'horror', 'epouvante']),
  music('Music', 'Musique', ['musi']),
  mystery('Mystery', 'Mystère', ['myster']),
  reality('Reality TV', 'Téléréalité', ['reality', 'realite']),
  romance('Romance', 'Romance', ['romance', 'romanti']),
  scifi('Science fiction', 'Science-fiction', ['science', 'sci fi']),
  soap('Soap', 'Feuilleton', ['soap', 'feuilleton']),
  sport('Sport', 'Sport', ['sport']),
  talk('Talk show', 'Talk-show', ['talk']),
  thriller('Thriller', 'Thriller', ['thriller', 'suspense']),
  war('War & politics', 'Guerre et politique', ['guerre', 'war', 'politi']),
  western('Western', 'Western', ['western']);

  const Genre(this.english, this.french, this.stems);

  final String english;
  final String french;
  final List<String> stems;
}

List<Genre> parseGenres(String? raw) {
  if (raw == null) return const [];
  final found = <Genre>[];
  for (final part in raw.split(RegExp('[,/|;&]'))) {
    final text = ' ${normalizeText(part)}';
    for (final g in Genre.values) {
      if (!found.contains(g) && g.stems.any((s) => text.contains(' $s'))) {
        found.add(g);
      }
    }
  }
  return found;
}

final _topics = {
  Genre.crime: RegExp(
    r'\b(mafi|gangst|cartel|drogue|drug|trafiqu|dealer|cocain|heroin[e]?\b|'
    r'methamphet|marijuana|braqu|heist|meurtr|murder|assassin|homicid|'
    r'policier|police\b|detective|inspecteur|criminel|criminal|blanchi|'
    r'tueur|killer|prison|enquet)',
  ),
  Genre.history: RegExp(
    r'\b(reine\b|queen\b|roi\b|king\b|royaume|royal|regne|reign|monarch|'
    r'empereur|emperor|siecle|century|tudor|versailles|napoleon|aristocra)',
  ),
  Genre.war: RegExp(
    r'\b(guerre mondiale|world war|soldat|soldier|nazi|resistance|tranchee|'
    r'debarquement|regiment|bataillon)',
  ),
  Genre.scifi: RegExp(
    r'\b(extraterrestre|alien|vaisseau|spaceship|futur\b|androide|robot|'
    r'voyage dans le temps|time travel|dystopi)',
  ),
  Genre.fantasy: RegExp(
    r'\b(magie|magic|sorcier|witch|vampire|loup garou|werewol|dragon|'
    r'surnaturel|supernatural)',
  ),
  Genre.romance: RegExp(r'\b(amoureu|romance|histoire d amour|falls in love)'),
};

List<Genre> enrichGenres(List<Genre> genres, String? plot) {
  if (plot == null || genres.any((g) => g != Genre.drama)) return genres;
  final text = normalizeText(plot);
  return [
    ...genres,
    for (final MapEntry(:key, :value) in _topics.entries)
      if (value.hasMatch(text)) key,
  ];
}
