import 'dart:async';
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart';

import '../domain/genres.dart';
import '../domain/taste.dart';
import 'database/schema.dart';
import 'library.dart' show splitNames;

class HomeSuggestions {
  const HomeSuggestions({
    this.signals = 0,
    this.picks = const {},
    this.because = const [],
    this.genres = const [],
    this.people = const [],
  });

  final int signals;
  final Map<int?, List<TasteMatch>> picks;
  final List<({TasteMatch seed, List<TasteMatch> items})> because;
  final List<({Genre genre, List<TasteMatch> items})> genres;
  final List<({String name, List<TasteMatch> items})> people;
}

class TitleSuggestions {
  const TitleSuggestions({this.percent, this.reason, this.similar = const []});

  final int? percent;
  final ({ReasonKind kind, String text})? reason;
  final List<TasteMatch> similar;
}

class RecommenderCore {
  RecommenderCore(this._db);

  final Database _db;
  final _adult = RegExp(
    r'\b(xxx|adults?|adultes?)\b|\+\s?18|18\s?\+',
    caseSensitive: false,
  );
  TasteIndex _index = TasteIndex();
  String _stamp = '';
  int _seen = 0;
  Set<TitleRef> _hidden = const {};
  final _tastes = <String, Taste>{};

  static const _columns =
      'SELECT t.kind, t.group_id, t.year, t.rating, t.versions, t.added, '
      'i.clean_title, i.category_id, m.genres, m.people, m.directors, m.plot, '
      'm.stored FROM titles t '
      'JOIN items i ON i.source_id = t.source_id AND i.kind = t.kind '
      'AND i.id = t.item_id ';

  TitleFacts _facts(Row r) => TitleFacts(
    kind: r['kind'] as int,
    group: r['group_id'] as String,
    title: r['clean_title'] as String,
    genres: parseGenres(r['genres'] as String?),
    cast: splitNames(r['people']),
    directors: splitNames(r['directors']),
    plot: r['plot'] as String?,
    category: r['category_id'] as String,
    year: r['year'] as int?,
    rating: (r['rating'] as num?)?.toDouble(),
    versions: r['versions'] as int,
    added: (r['added'] as int?) ?? 0,
  );

  void _sync(String source) {
    final state = _db.select(
      'SELECT (SELECT refreshed FROM sync_state WHERE source_id = ?1) AS r, '
      '(SELECT group_concat(kind || id) FROM hidden_categories WHERE source_id = ?1) AS h',
      [source],
    ).first;
    final stamp = '$source ${state['r']} ${state['h']}';
    if (stamp != _stamp) {
      _index = TasteIndex();
      _seen = 0;
      _tastes.clear();
      for (final r in _db.select(
        '$_columns LEFT JOIN metadata m ON m.source_id = t.source_id '
        'AND m.kind = t.kind AND m.group_id = t.group_id '
        'WHERE t.source_id = ? AND t.kind IN (0, 1) ORDER BY t.rowid',
        [source],
      )) {
        _add(r);
      }
      final blocked = {
        for (final r in _db.select(
          'SELECT c.kind, c.id, c.name, h.id IS NOT NULL AS hidden FROM categories c '
          'LEFT JOIN hidden_categories h ON h.source_id = c.source_id '
          'AND h.kind = c.kind AND h.id = c.id WHERE c.source_id = ?',
          [source],
        ))
          if (r['hidden'] == 1 || _adult.hasMatch(r['name'] as String))
            '${r['kind']}:${r['id']}',
      };
      final visible = <TitleRef>{};
      final hidden = <TitleRef>{};
      if (blocked.isNotEmpty) {
        for (final r in _db.select(
          'SELECT kind, group_id, category_id FROM items '
          'WHERE source_id = ? AND kind IN (0, 1)',
          [source],
        )) {
          (blocked.contains('${r['kind']}:${r['category_id']}')
                  ? hidden
                  : visible)
              .add((kind: r['kind'] as int, group: r['group_id'] as String));
        }
      }
      _hidden = hidden.difference(visible);
      _stamp = stamp;
      return;
    }
    final fresh = _db.select(
      '$_columns JOIN metadata m ON m.source_id = t.source_id '
      'AND m.kind = t.kind AND m.group_id = t.group_id '
      'WHERE t.source_id = ?1 AND m.source_id = ?1 AND m.stored >= ?2',
      [source, _seen],
    );
    if (fresh.any((r) => (r['stored'] as int) > _seen)) {
      fresh.forEach(_add);
      _tastes.clear();
    }
  }

  void _add(Row r) {
    _index.put(_facts(r));
    final stored = r['stored'] as int?;
    if (stored != null && stored > _seen) _seen = stored;
  }

  List<TasteSignal> signals(String profile) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final out = <TitleRef, TasteSignal>{};
    TitleRef ref(Row r) =>
        (kind: r['kind'] as int, group: r['group_id'] as String);
    for (final r in _db.select(
      'SELECT kind, group_id, sum(finished) AS done, max(updated) AS at, '
      'max(position) AS position, '
      'max(CASE WHEN duration > 0 THEN 1.0 * position / duration ELSE 0 END) AS fraction '
      'FROM progress WHERE profile_id = ? AND kind IN (0, 1) GROUP BY kind, group_id',
      [profile],
    )) {
      final key = ref(r);
      out[key] = TasteSignal(
        key,
        watchWeight(
          series: key.kind == 1,
          finished: r['done'] as int,
          fraction: (r['fraction'] as num).toDouble(),
          position: Duration(milliseconds: r['position'] as int),
          age: Duration(milliseconds: now - (r['at'] as int)),
        ),
        SignalSource.watched,
        at: r['at'] as int,
      );
    }
    for (final r in _db.select(
      'SELECT kind, group_id, added FROM my_list WHERE profile_id = ? AND kind IN (0, 1)',
      [profile],
    )) {
      final key = ref(r);
      final old = out[key];
      out[key] = old == null
          ? TasteSignal(key, 0.6, SignalSource.listed, at: r['added'] as int)
          : TasteSignal(key, old.weight + 0.3, old.source, at: old.at);
    }
    for (final r in _db.select(
      'SELECT kind, group_id, value, updated FROM feedback WHERE profile_id = ?',
      [profile],
    )) {
      final key = ref(r);
      out[key] = TasteSignal(
        key,
        ratingWeights[r['value']] ?? 0,
        SignalSource.rated,
        at: r['updated'] as int,
      );
    }
    return out.values.toList();
  }

  Taste _taste(String profile) {
    final list = signals(profile);
    final key = [
      profile,
      for (final s in list)
        '${s.ref.kind}${s.ref.group}${s.weight.toStringAsFixed(2)}${s.source.index}',
    ].join(' ');
    final hit = _tastes[key];
    if (hit != null) return hit;
    _tastes.clear();
    return _tastes[key] = _index.taste(list);
  }

  HomeSuggestions home(String source, String profile) {
    _sync(source);
    final taste = _taste(profile);
    if (!taste.ready) return const HomeSuggestions();
    final used = {..._hidden};
    List<TasteMatch> claim(List<TasteMatch> items, [int visible = 12]) {
      used.addAll(items.take(visible).map((m) => m.ref));
      return items;
    }

    final picks = {
      null: claim(taste.picks(skip: _hidden)),
      0: taste.picks(kind: 0, skip: _hidden),
      1: taste.picks(kind: 1, skip: _hidden),
    };
    final seeds =
        signals(profile)
            .where(
              (s) =>
                  s.weight >= 0.3 &&
                  s.source != SignalSource.listed &&
                  _index.contains(s.ref),
            )
            .toList()
          ..sort((a, b) => b.at.compareTo(a.at));
    final because = <({TasteMatch seed, List<TasteMatch> items})>[];
    for (final s in seeds.take(6)) {
      final items = taste.similar(s.ref, skip: used);
      if (items.length < 6) continue;
      because.add((
        seed: TasteMatch(
          s.ref,
          s.weight,
          reason: (
            kind: s.source == SignalSource.rated
                ? ReasonKind.liked
                : ReasonKind.watched,
            text: _index.facts(s.ref)!.title,
          ),
        ),
        items: claim(items),
      ));
      if (because.length == 3) break;
    }
    final people = <({String name, List<TasteMatch> items})>[];
    for (final name in taste.favouritePeople().take(8)) {
      final items = taste.picks(person: name, skip: _hidden, limit: 20);
      if (items.length < 4) continue;
      people.add((name: name, items: items));
      if (people.length == 2) break;
    }
    final genres = <({Genre genre, List<TasteMatch> items})>[];
    for (final g in taste.favouriteGenres().take(5)) {
      final items = taste.picks(genre: g, skip: used, limit: 24);
      if (items.length < 6) continue;
      genres.add((genre: g, items: claim(items)));
      if (genres.length == 3) break;
    }
    return HomeSuggestions(
      signals: taste.positiveCount,
      picks: picks,
      because: because,
      genres: genres,
      people: people,
    );
  }

  TitleSuggestions title(
    String source,
    String profile,
    TitleRef ref,
    List<TitleRef> suggested,
  ) {
    _sync(source);
    final taste = _taste(profile);
    return TitleSuggestions(
      percent: taste.positiveCount < 2 ? null : taste.percent(ref),
      reason: taste.reason(ref),
      similar: taste.similar(ref, skip: _hidden, suggested: suggested),
    );
  }

  List<TasteMatch> starters(String source) {
    _sync(source);
    return [
      for (final m in _index.taste(const []).starters(limit: 90))
        if (!_hidden.contains(m.ref)) m,
    ];
  }
}

class Recommender {
  Recommender(this.databasePath);

  final String databasePath;
  final _waiting = <int, Completer<Object?>>{};
  Future<SendPort>? _worker;
  Isolate? _isolate;
  ReceivePort? _inbox;
  int _next = 0;
  bool _closed = false;

  Future<SendPort> _start() async {
    final ready = Completer<SendPort>();
    final inbox = _inbox = ReceivePort();
    inbox.listen((message) {
      switch (message) {
        case final SendPort port:
          ready.complete(port);
        case (final int id, final Object? value, final String? error):
          final waiting = _waiting.remove(id);
          error == null
              ? waiting?.complete(value)
              : waiting?.completeError(StateError(error));
      }
    });
    _isolate = await Isolate.spawn(_serve, (inbox.sendPort, databasePath));
    if (_closed) _stop();
    return ready.future;
  }

  Future<T> _ask<T>(Object? Function(RecommenderCore) question) async {
    final port = await (_worker ??= _start());
    if (_closed) throw StateError('Closed');
    final id = _next++;
    final answer = _waiting[id] = Completer<Object?>();
    port.send((id, question));
    return await answer.future as T;
  }

  Future<HomeSuggestions> home(String source, String profile) =>
      _ask(_homeQuestion(source, profile));

  Future<TitleSuggestions> title(
    String source,
    String profile,
    TitleRef ref, {
    List<TitleRef> suggested = const [],
  }) => _ask(_titleQuestion(source, profile, ref, suggested));

  Future<List<TasteMatch>> starters(String source) =>
      _ask(_startersQuestion(source));

  void _stop() {
    _inbox?.close();
    _isolate?.kill();
    for (final w in _waiting.values) {
      w.completeError(StateError('Closed'));
    }
    _waiting.clear();
  }

  void close() {
    _closed = true;
    _stop();
  }
}

Object? Function(RecommenderCore) _homeQuestion(
  String source,
  String profile,
) =>
    (core) => core.home(source, profile);

Object? Function(RecommenderCore) _titleQuestion(
  String source,
  String profile,
  TitleRef ref,
  List<TitleRef> suggested,
) =>
    (core) => core.title(source, profile, ref, suggested);

Object? Function(RecommenderCore) _startersQuestion(String source) =>
    (core) => core.starters(source);

void _serve((SendPort, String) args) {
  final (out, path) = args;
  final core = RecommenderCore(openDatabase(path));
  final inbox = ReceivePort();
  out.send(inbox.sendPort);
  inbox.listen((message) {
    final (id, question) = message as (int, Object? Function(RecommenderCore));
    try {
      out.send((id, question(core), null));
    } on Object catch (e) {
      out.send((id, null, '$e'));
    }
  });
}
