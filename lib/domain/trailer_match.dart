import 'titles.dart';

const _filler = {
  ...{'the', 'a', 'an', 'of', 'and', 'in', 'on', 'to', 'is', 'at', 'for'},
  ...{'le', 'la', 'les', 'l', 'un', 'une', 'des', 'du', 'de', 'd', 'et', 'en'},
  ...{'s', 'el', 'los', 'trailer', 'teaser', 'official', 'officiel', 'bande'},
  ...{'officielle', 'annonce', 'vf', 'vo', 'vost', 'vostfr', 'hd', 'season'},
  ...{'saison', 'movie', 'film', 'series', 'serie'},
};

final _notes = RegExp(r'\([^)]*\)|\[[^\]]*\]');
final _subtitle = RegExp(r'\s*(?::|\s[–—|-]\s)\s*');

Set<String> _words(String text) {
  final all = normalizeText(
    text,
  ).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toSet();
  final strong = all.difference(_filler);
  return strong.isEmpty ? all : strong;
}

bool trailerMatches(String video, Iterable<String> names) {
  final heard = normalizeText(video).split(RegExp(r'\s+')).toSet();
  for (final raw in names) {
    final name = raw.replaceAll(_notes, ' ').trim();
    final full = _words(name);
    if (full.isEmpty) continue;
    final shared = full.intersection(heard).length;
    if (shared / full.length > 0.6) return true;
    final main = _words(name.split(_subtitle).first);
    if (main.isNotEmpty && heard.containsAll(main)) return true;
  }
  return false;
}
