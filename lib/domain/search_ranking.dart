import 'dart:math';

int editDistance(String a, String b, int limit) {
  if ((a.length - b.length).abs() > limit) return limit + 1;
  var before = List<int>.filled(b.length + 1, 0);
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, i);
    var best = i;
    for (var j = 1; j <= b.length; j++) {
      final same = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1);
      var value = min(
        min(previous[j] + 1, current[j - 1] + 1),
        previous[j - 1] + (same ? 0 : 1),
      );
      if (i > 1 &&
          j > 1 &&
          a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
          a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
        value = min(value, before[j - 2] + 1);
      }
      current[j] = value;
      best = min(best, value);
    }
    if (best > limit) return limit + 1;
    before = previous;
    previous = current;
  }
  return previous[b.length];
}

double scoreMatch(String query, String candidate) {
  var best = 0.0;
  for (final name in candidate.split(' / ')) {
    best = max(best, _scoreName(query, name));
  }
  return best;
}

final _digits = RegExp(r'^\d+$');

double _scoreName(String query, String name) {
  if (query.isEmpty || name.isEmpty) return 0;
  if (query == name) return 100;
  if (query.replaceAll(' ', '') == name.replaceAll(' ', '')) return 98;
  final queryWords = query.split(' ');
  final nameWords = name.split(' ');
  var total = 0.0;
  var weight = 0.0;
  var ordered = true;
  var lastIndex = -1;
  for (var q = 0; q < queryWords.length; q++) {
    final word = queryWords[q];
    final wordWeight = word.length.toDouble();
    weight += wordWeight;
    var wordScore = 0.0;
    var at = -1;
    for (var n = 0; n < nameWords.length; n++) {
      final other = nameWords[n];
      double s;
      if (other == word) {
        s = 1;
      } else if (other.startsWith(word)) {
        s = 0.8 + 0.15 * word.length / other.length;
      } else {
        final limit = _digits.hasMatch(word)
            ? 0
            : word.length >= 8
            ? 2
            : word.length >= 4 || (word.length == 3 && queryWords.length > 1)
            ? 1
            : 0;
        if (limit == 0) continue;
        var distance = editDistance(word, other, limit);
        if (distance > limit && word.length > 3 && other.length > word.length) {
          distance = editDistance(word, other.substring(0, word.length), limit);
          if (distance <= limit) distance = max(distance, 1);
        }
        if (distance > limit) continue;
        s = 0.72 - 0.15 * (distance - 1);
      }
      if (s > wordScore) {
        wordScore = s;
        at = n;
      }
    }
    if (wordScore == 0) return 0;
    if (at < lastIndex) ordered = false;
    lastIndex = at;
    total += wordScore * wordWeight;
  }
  final quality = total / weight;
  final coverage = min(1.0, query.length / name.length);
  var score = quality * 70 + coverage * 15;
  if (name.startsWith(query)) {
    score += 12;
  } else if (ordered) {
    score += 4;
  }
  return min(score, 97);
}
