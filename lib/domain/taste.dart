import 'dart:math';
import 'dart:typed_data';

import 'genres.dart';
import 'titles.dart';

typedef TitleRef = ({int kind, String group});

class TitleFacts {
  const TitleFacts({
    required this.kind,
    required this.group,
    required this.title,
    this.genres = const [],
    this.cast = const [],
    this.directors = const [],
    this.plot,
    this.category = '',
    this.year,
    this.rating,
    this.versions = 1,
    this.added = 0,
  });

  final int kind;
  final String group;
  final String title;
  final List<Genre> genres;
  final List<String> cast;
  final List<String> directors;
  final String? plot;
  final String category;
  final int? year;
  final double? rating;
  final int versions;
  final int added;

  TitleRef get ref => (kind: kind, group: group);
}

enum SignalSource { watched, listed, rated }

class TasteSignal {
  const TasteSignal(this.ref, this.weight, this.source, {this.at = 0});

  final TitleRef ref;
  final double weight;
  final SignalSource source;
  final int at;
}

enum ReasonKind { watched, liked, listed, person, director, discovery }

class TasteMatch {
  const TasteMatch(this.ref, this.score, {this.percent, this.reason});

  final TitleRef ref;
  final double score;
  final int? percent;
  final ({ReasonKind kind, String text})? reason;
}

double watchWeight({
  required bool series,
  required int finished,
  required double fraction,
  required Duration position,
  required Duration age,
}) {
  final days = age.inHours / 24;
  final fade = 0.4 + 0.6 * pow(0.5, days / 150);
  if (series) {
    if (finished > 0) return min(1.3, 0.4 + 0.18 * finished) * fade;
    return days > 7 && position < const Duration(minutes: 12) ? -0.3 : 0.15;
  }
  if (finished > 0) return fade.toDouble();
  if (fraction >= 0.6) return 0.75 * fade;
  if (days < 5) return fraction > 0.08 ? 0.3 : 0.05;
  return fraction < 0.25 ? -0.35 : 0.1;
}

const ratingWeights = {-1: -1.6, 1: 1.4, 2: 2.0};

class _Doc {
  _Doc(
    this.facts,
    this.genres,
    this.people,
    this.castCount,
    this.words,
    this.category,
  );

  final TitleFacts facts;
  final Int32List genres;
  final Int32List people;
  final int castCount;
  final Int32List words;
  final int category;

  Iterable<int> get terms => genres.followedBy(people).followedBy(words);
}

class _Query {
  _Query(int size) : weights = Float64List(size);

  final Float64List weights;
  final categories = <int, double>{};
  int? year;
  double genreTrust = 1;
}

class TasteIndex {
  final _docs = <_Doc>[];
  final _byRef = <TitleRef, int>{};
  final _vocabulary = <String, int>{};
  final _names = <int, String>{};
  final _frequency = <int>[];
  final _categories = <String, int>{};
  Float64List _idf = Float64List(0);
  bool _stale = true;

  int get length => _docs.length;
  bool contains(TitleRef ref) => _byRef.containsKey(ref);
  TitleFacts? facts(TitleRef ref) =>
      _byRef[ref] == null ? null : _docs[_byRef[ref]!].facts;

  int _term(String key) => _vocabulary.putIfAbsent(key, () {
    _frequency.add(0);
    return _frequency.length - 1;
  });

  int _person(String name) {
    final id = _term('p:${normalizeText(name)}');
    _names.putIfAbsent(id, () => name);
    return id;
  }

  void put(TitleFacts f) {
    final cast = {for (final n in f.cast.take(12)) _person(n)};
    final directors = {for (final n in f.directors.take(3)) _person(n)}
      ..removeAll(cast);
    final doc = _Doc(
      f,
      Int32List.fromList([
        for (final g in enrichGenres(f.genres, f.plot)) _term('g:${g.name}'),
      ]),
      Int32List.fromList([...cast, ...directors]),
      cast.length,
      Int32List.fromList([
        for (final w in keywords(f.plot ?? '')) _term('w:$w'),
      ]),
      _categories.putIfAbsent(
        '${f.kind}:${f.category}',
        () => _categories.length,
      ),
    );
    final old = _byRef[f.ref];
    if (old == null) {
      _byRef[f.ref] = _docs.length;
      _docs.add(doc);
    } else {
      for (final t in _docs[old].terms) {
        _frequency[t]--;
      }
      _docs[old] = doc;
    }
    for (final t in doc.terms) {
      _frequency[t]++;
    }
    _stale = true;
  }

  void _prepare() {
    if (!_stale) return;
    final n = _docs.length + 1;
    _idf = Float64List(_frequency.length);
    for (var i = 0; i < _idf.length; i++) {
      _idf[i] = log(n / (_frequency[i] + 1)) + 0.15;
    }
    _stale = false;
  }

  static double _billing(_Doc d, int i) =>
      i >= d.castCount ? 1.15 : max(0.35, 1 - i * 0.08);

  double _norm(Int32List terms, double Function(int) factor) {
    var sum = 0.0;
    for (var i = 0; i < terms.length; i++) {
      final w = _idf[terms[i]] * factor(i);
      sum += w * w;
    }
    return sqrt(sum);
  }

  static double _one(int _) => 1;

  void _accumulate(_Query q, _Doc d, double weight) {
    void block(Int32List terms, double Function(int) factor) {
      final norm = _norm(terms, factor);
      if (norm == 0) return;
      for (var i = 0; i < terms.length; i++) {
        q.weights[terms[i]] += weight * _idf[terms[i]] * factor(i) / norm;
      }
    }

    block(d.genres, _one);
    block(d.people, (i) => _billing(d, i));
    block(d.words, _one);
    q.categories.update(d.category, (v) => v + weight, ifAbsent: () => weight);
  }

  _Query _queryFor(_Doc d) {
    final q = _Query(_idf.length);
    _accumulate(q, d, 1);
    q.year = d.facts.year;
    q.genreTrust = (_norm(d.genres, _one) / 1.7).clamp(0.3, 1.0);
    return q;
  }

  double _similarity(_Query q, _Doc d) {
    double cosine(Int32List terms, double Function(int)? factor) {
      if (terms.isEmpty) return 0;
      var dot = 0.0;
      var norm = 0.0;
      for (var i = 0; i < terms.length; i++) {
        final w = _idf[terms[i]] * (factor == null ? 1 : factor(i));
        dot += w * q.weights[terms[i]];
        norm += w * w;
      }
      return dot <= 0 ? 0 : dot / sqrt(norm);
    }

    final people = cosine(d.people, (i) => _billing(d, i));
    final words = cosine(d.words, null);
    final years = q.year == null || d.facts.year == null
        ? 0.5
        : exp(-(q.year! - d.facts.year!).abs() / 14);
    var covered = 0.0;
    for (final g in d.genres) {
      covered += q.weights[g] * q.weights[g];
    }
    final vague = 1 - q.genreTrust;
    final cover = 0.45 + 0.7 * vague;
    final genre =
        (1 - cover) * cosine(d.genres, null) + cover * min(1, covered);
    return 0.34 * q.genreTrust * genre +
        (0.24 + 0.08 * vague) * min(1, people * 2.4) +
        (0.28 + 0.16 * vague) * min(1, words * 2.8) +
        0.07 * min(1, q.categories[d.category] ?? 0) +
        0.07 * years;
  }

  static double quality(TitleFacts f) {
    final r = f.rating;
    if (r == null || r <= 0 || r > 9.2) return 0.5;
    return ((r - 4.5) / 4).clamp(0.0, 1.0);
  }

  ({ReasonKind kind, String text})? _shared(_Doc a, _Doc b) {
    final other = {
      for (var i = 0; i < b.people.length; i++) b.people[i]: i >= b.castCount,
    };
    for (var i = a.castCount; i < a.people.length; i++) {
      if (other[a.people[i]] ?? false) {
        return (kind: ReasonKind.director, text: _names[a.people[i]]!);
      }
    }
    for (var i = 0; i < a.castCount; i++) {
      if (other[a.people[i]] == false) {
        return (kind: ReasonKind.person, text: _names[a.people[i]]!);
      }
    }
    return null;
  }

  Taste taste(List<TasteSignal> signals) {
    _prepare();
    return Taste._(this, signals);
  }
}

class Taste {
  Taste._(this._index, List<TasteSignal> signals)
    : _signals = {for (final s in signals) s.ref: s} {
    final known = [
      for (final s in signals)
        if (_index.contains(s.ref)) s,
    ]..sort((a, b) => b.weight.abs().compareTo(a.weight.abs()));
    final docs = _index._docs;
    final positive = known.where((s) => s.weight > 0).take(40).toList();
    final negative = known.where((s) => s.weight < 0).take(15).toList();
    positiveCount = positive.length;
    _score = Float64List(docs.length);
    _best = Int32List(docs.length)..fillRange(0, docs.length, -1);
    if (positive.isEmpty && negative.isEmpty) return;

    final second = Float64List(docs.length);
    final first = Float64List(docs.length);
    final centre = _Query(_index._idf.length);
    var total = 0.0;
    for (final s in positive) {
      final at = _index._byRef[s.ref]!;
      final q = _index._queryFor(docs[at]);
      final w = min(1, 0.62 + s.weight * 0.2);
      _index._accumulate(centre, docs[at], s.weight);
      total += s.weight;
      _familiar.add(docs[at].category);
      for (var i = 0; i < docs.length; i++) {
        final v = _index._similarity(q, docs[i]) * w;
        if (v > first[i]) {
          second[i] = first[i];
          first[i] = v;
          _best[i] = at;
        } else if (v > second[i]) {
          second[i] = v;
        }
      }
    }
    if (total > 0) {
      for (var i = 0; i < centre.weights.length; i++) {
        centre.weights[i] /= total;
      }
      centre.categories.updateAll((_, v) => v / total);
      for (var i = 0; i < docs.length; i++) {
        _score[i] =
            0.5 * first[i] +
            0.2 * second[i] +
            0.3 * min(1, _index._similarity(centre, docs[i]) * 1.6);
      }
    }
    for (final s in negative) {
      final q = _index._queryFor(docs[_index._byRef[s.ref]!]);
      for (var i = 0; i < docs.length; i++) {
        final v = _index._similarity(q, docs[i]);
        if (v > 0.35) _score[i] -= (v - 0.35) * s.weight.abs() * 0.6;
      }
    }
    var top = 0.12;
    for (var i = 0; i < docs.length; i++) {
      if (_score[i] > top && !_signals.containsKey(docs[i].facts.ref)) {
        top = _score[i];
      }
    }
    _reference = top;
  }

  final TasteIndex _index;
  final Map<TitleRef, TasteSignal> _signals;
  late final int positiveCount;
  late final Float64List _score;
  late final Int32List _best;
  double _reference = 1;
  final _familiar = <int>{};

  bool get ready => positiveCount > 0;

  int? percent(TitleRef ref) {
    final at = _index._byRef[ref];
    return at == null || !ready ? null : _percent(at);
  }

  int _percent(int i) =>
      (38 + 60 * _score[i] / _reference).round().clamp(5, 98);

  double _merit(int i) {
    final f = _index._docs[i].facts;
    return _score[i] / _reference +
        0.22 * TasteIndex.quality(f) +
        0.02 * min(4, f.versions);
  }

  ({ReasonKind kind, String text})? _because(int i) {
    if (_best[i] < 0) return null;
    final seed = _index._docs[_best[i]].facts;
    return (
      kind: switch (_signals[seed.ref]?.source) {
        SignalSource.rated => ReasonKind.liked,
        SignalSource.listed => ReasonKind.listed,
        _ => ReasonKind.watched,
      },
      text: seed.title,
    );
  }

  ({ReasonKind kind, String text})? reason(TitleRef ref) {
    final at = _index._byRef[ref];
    return at == null || !ready || _signals.containsKey(ref)
        ? null
        : _because(at);
  }

  bool _fresh(int i, Set<TitleRef> skip) {
    final ref = _index._docs[i].facts.ref;
    return !_signals.containsKey(ref) && !skip.contains(ref);
  }

  List<int> _diverse(
    List<int> pool,
    double Function(int) score,
    int limit, {
    double spread = 0.35,
    double repeat = 0,
  }) {
    final scores = {for (final i in pool) i: score(i)};
    final overlap = {for (final i in pool) i: 0.0};
    final chosen = <int>[];
    final seeds = <int, int>{};
    while (chosen.length < limit && scores.isNotEmpty) {
      var best = scores.keys.first;
      var top = double.negativeInfinity;
      scores.forEach((i, s) {
        final v = s - spread * overlap[i]! - repeat * (seeds[_best[i]] ?? 0);
        if (v > top) {
          top = v;
          best = i;
        }
      });
      chosen.add(best);
      scores.remove(best);
      seeds.update(_best[best], (n) => n + 1, ifAbsent: () => 1);
      final q = _index._queryFor(_index._docs[best]);
      for (final i in scores.keys) {
        overlap[i] = max(overlap[i]!, _index._similarity(q, _index._docs[i]));
      }
    }
    return chosen;
  }

  List<int> _top(Iterable<int> pool, double Function(int) score, int count) {
    final list = [for (final i in pool) (i, score(i))]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final e in list.take(count)) e.$1];
  }

  TasteMatch _match(int i, ({ReasonKind kind, String text})? reason) =>
      TasteMatch(
        _index._docs[i].facts.ref,
        _score[i],
        percent: ready ? _percent(i) : null,
        reason: reason,
      );

  List<TasteMatch> picks({
    int? kind,
    int limit = 30,
    Set<TitleRef> skip = const {},
    Genre? genre,
    String? person,
  }) {
    if (!ready) return const [];
    final docs = _index._docs;
    final who = person == null
        ? null
        : _index._vocabulary['p:${normalizeText(person)}'];
    final pool = _top(
      [
        for (var i = 0; i < docs.length; i++)
          if ((kind == null || docs[i].facts.kind == kind) &&
              (genre == null || docs[i].facts.genres.contains(genre)) &&
              (person == null || docs[i].people.contains(who)) &&
              _fresh(i, skip))
            i,
      ],
      _merit,
      500,
    );
    final chosen = _diverse(
      pool.take(160).toList(),
      _merit,
      limit,
      repeat: 0.03,
    );
    final out = [for (final i in chosen) _match(i, _because(i))];
    if (genre == null && person == null && pool.length > 220) {
      final wider =
          pool
              .skip(160)
              .where((i) => _familiar.contains(_index._docs[i].category))
              .toList()
            ..sort((a, b) => _curiosity(b).compareTo(_curiosity(a)));
      for (
        var slot = 6, n = 0;
        slot < out.length && n < wider.length;
        slot += 8, n++
      ) {
        out[slot] = _match(wider[n], (kind: ReasonKind.discovery, text: ''));
      }
    }
    return out;
  }

  double _curiosity(int i) {
    final f = _index._docs[i].facts;
    return TasteIndex.quality(f) + 0.05 * min(4, f.versions);
  }

  List<TasteMatch> similar(
    TitleRef ref, {
    int limit = 18,
    Set<TitleRef> skip = const {},
    List<TitleRef> suggested = const [],
  }) {
    final at = _index._byRef[ref];
    if (at == null) return const [];
    final docs = _index._docs;
    final open = docs[at];
    final q = _index._queryFor(open);
    final boost = {
      for (final (i, r) in suggested.indexed)
        r: 0.3 - 0.15 * i / suggested.length,
    };
    double score(int i) {
      final f = docs[i].facts;
      final alike = _index._similarity(q, docs[i]) + (boost[f.ref] ?? 0);
      return alike * (f.kind == ref.kind ? 1 : 0.86) +
          (ready ? 0.16 * (_score[i] / _reference).clamp(-1, 1) : 0) +
          0.1 * TasteIndex.quality(f) +
          0.012 * min(4, f.versions);
    }

    bool allowed(int i) {
      final s = _signals[docs[i].facts.ref];
      return i != at &&
          !skip.contains(docs[i].facts.ref) &&
          (s == null || s.source == SignalSource.listed);
    }

    final pool = _top(
      [
        for (var i = 0; i < docs.length; i++)
          if (allowed(i)) i,
      ],
      score,
      80,
    );
    return [
      for (final i in _diverse(pool, score, limit, spread: 0.12))
        _match(i, _index._shared(open, docs[i])),
    ];
  }

  List<Genre> favouriteGenres() {
    final weight = <Genre, double>{};
    final spread = <Genre, int>{};
    for (final s in _signals.values) {
      for (final g in _index.facts(s.ref)?.genres ?? const <Genre>[]) {
        final id = _index._vocabulary['g:${g.name}']!;
        weight[g] = (weight[g] ?? 0) + s.weight * _index._idf[id];
        if (s.weight > 0) spread[g] = (spread[g] ?? 0) + 1;
      }
    }
    return weight.keys
        .where((g) => (spread[g] ?? 0) > 1 && weight[g]! > 0)
        .toList()
      ..sort((a, b) => weight[b]!.compareTo(weight[a]!));
  }

  List<String> favouritePeople() {
    final weight = <int, double>{};
    final spread = <int, int>{};
    for (final s in _signals.values) {
      final at = _index._byRef[s.ref];
      if (at == null || s.weight <= 0) continue;
      final d = _index._docs[at];
      for (var i = 0; i < d.people.length; i++) {
        final t = d.people[i];
        weight[t] = (weight[t] ?? 0) + s.weight * TasteIndex._billing(d, i);
        spread[t] = (spread[t] ?? 0) + 1;
      }
    }
    final ids = weight.keys.where((t) => spread[t]! > 1).toList()
      ..sort((a, b) => weight[b]!.compareTo(weight[a]!));
    return [for (final t in ids) _index._names[t]!];
  }

  List<TasteMatch> starters({int limit = 60}) {
    final docs = _index._docs;
    final seen = <Genre, int>{};
    final out = <TasteMatch>[];
    double score(int i) {
      final f = docs[i].facts;
      return 0.3 * min(5, f.versions) +
          TasteIndex.quality(f) +
          0.02 * ((f.year ?? 1980) - 2000).clamp(-20, 26);
    }

    final pool = _top(
      [
        for (var i = 0; i < docs.length; i++)
          if (docs[i].genres.isNotEmpty) i,
      ],
      score,
      1500,
    );
    for (final i in pool) {
      final lead = docs[i].facts.genres.first;
      if ((seen[lead] ?? 0) >= max(4, limit ~/ 7)) continue;
      seen[lead] = (seen[lead] ?? 0) + 1;
      out.add(_match(i, null));
      if (out.length == limit) break;
    }
    return out;
  }
}

const _stop = {
  'about',
  'after',
  'again',
  'against',
  'alors',
  'ainsi',
  'also',
  'apres',
  'aussi',
  'autour',
  'autre',
  'autres',
  'avait',
  'avant',
  'avec',
  'avoir',
  'back',
  'becomes',
  'before',
  'being',
  'between',
  'both',
  'cela',
  'celle',
  'celui',
  'cette',
  'ceux',
  'chaque',
  'chez',
  'comme',
  'comment',
  'contre',
  'dans',
  'decide',
  'depuis',
  'deux',
  'devenir',
  'devient',
  'devra',
  'doit',
  'doivent',
  'dont',
  'during',
  'elle',
  'elles',
  'encore',
  'entre',
  'episode',
  'etait',
  'etre',
  'every',
  'faire',
  'fait',
  'film',
  'find',
  'finds',
  'from',
  'have',
  'having',
  'histoire',
  'into',
  'jamais',
  'jour',
  'jours',
  'jusqu',
  'leur',
  'leurs',
  'life',
  'lorsqu',
  'lorsque',
  'mais',
  'make',
  'meme',
  'mettre',
  'moins',
  'monde',
  'more',
  'must',
  'nouveau',
  'nouvelle',
  'ont',
  'only',
  'other',
  'over',
  'parce',
  'pendant',
  'peut',
  'plus',
  'pour',
  'pourtant',
  'prend',
  'puis',
  'quand',
  'quelques',
  'rien',
  'saison',
  'sans',
  'season',
  'selon',
  'sera',
  'series',
  'serie',
  'ses',
  'seul',
  'soit',
  'some',
  'sont',
  'sous',
  'story',
  'suit',
  'suite',
  'sur',
  'tandis',
  'than',
  'that',
  'their',
  'them',
  'then',
  'there',
  'they',
  'this',
  'three',
  'through',
  'tous',
  'tout',
  'toute',
  'toutes',
  'tres',
  'trois',
  'trouve',
  'une',
  'vers',
  'veut',
  'vie',
  'what',
  'when',
  'where',
  'which',
  'while',
  'will',
  'with',
  'years',
  'your',
  'young',
  'annees',
  'jeune',
  'homme',
  'femme',
  'petit',
  'petite',
  'grand',
  'grande',
  'premier',
  'premiere',
  'temps',
  'bien',
  'voit',
};

Set<String> keywords(String text) {
  final out = <String>{};
  for (var word in normalizeText(text).split(' ')) {
    if (word.length < 4 || _stop.contains(word)) continue;
    if (word.length > 4 && (word.endsWith('s') || word.endsWith('x'))) {
      word = word.substring(0, word.length - 1);
    }
    if (word.length > 9) word = word.substring(0, 9);
    out.add(word);
    if (out.length == 60) break;
  }
  return out;
}
