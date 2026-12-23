import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/metadata_collector.dart';
import '../data/net/http_gateway.dart';
import '../data/people_photos.dart';
import '../data/wikidata.dart';
import '../domain/trailer_match.dart';
import '../data/recommender.dart';
import '../data/tmdb/tmdb_api.dart';
import '../domain/genres.dart';
import '../domain/models.dart';
import '../domain/taste.dart';
import 'state.dart';
import 'ui.dart';

class Suggested {
  const Suggested(this.item, this.match);

  final CatalogItem item;
  final TasteMatch match;
}

extension Reasons on BuildContext {
  String? reason(({ReasonKind kind, String text})? reason) =>
      switch (reason?.kind) {
        null => null,
        ReasonKind.watched => tr(
          'Because you watched ${reason!.text}',
          'Parce que vous avez regardé ${reason.text}',
        ),
        ReasonKind.liked => tr(
          'Because you liked ${reason!.text}',
          'Parce que vous avez aimé ${reason.text}',
        ),
        ReasonKind.listed => tr(
          'Because ${reason!.text} is in My List',
          'Parce que ${reason.text} est dans Ma liste',
        ),
        ReasonKind.person => tr('With ${reason!.text}', 'Avec ${reason.text}'),
        ReasonKind.director => tr(
          'Also by ${reason!.text}',
          'Aussi de ${reason.text}',
        ),
        ReasonKind.discovery => tr('Something new', 'À découvrir'),
      };

  List<String> genres(TitleMetadata? data, TmdbDetails? tmdb) {
    if (tmdb != null && tmdb.genres.isNotEmpty) return tmdb.genres;
    final known = parseGenres(data?.genres);
    return known.isEmpty
        ? [?data?.genres]
        : [for (final g in known) tr(g.english, g.french)];
  }

  String matchLabel(int percent) =>
      tr('$percent% Match', 'Recommandé à $percent %');
}

final recommenderProvider = Provider<Recommender>((ref) {
  final worker = Recommender(ref.watch(bootProvider).databasePath);
  ref.onDispose(worker.close);
  return worker;
});

final metadataRevisionProvider = NotifierProvider<Revision, int>(Revision.new);

List<Suggested> resolveSuggestions(
  Ref ref,
  String source,
  List<TasteMatch> matches,
) {
  final library = ref.read(libraryProvider);
  return [
    for (final m in matches)
      if (library.title(source, MediaKind.values[m.ref.kind], m.ref.group)
          case final item?)
        Suggested(item, m),
  ];
}

class HomeRows {
  const HomeRows({
    this.signals = 0,
    this.picks = const {},
    this.rows = const [],
  });

  final int signals;
  final Map<MediaKind?, List<Suggested>> picks;
  final List<({String Function(BuildContext) title, List<CatalogItem> items})>
  rows;
}

final homeSuggestionsProvider = FutureProvider<HomeRows>((ref) async {
  ref
    ..watch(revisionProvider)
    ..watch(catalogRevisionProvider)
    ..watch(metadataRevisionProvider);
  final source = ref.watch(sourceProvider);
  final profile = ref.watch(profileProvider);
  if (source == null || profile == null) return const HomeRows();
  final home = await ref.watch(recommenderProvider).home(source.id, profile.id);
  List<CatalogItem> items(List<TasteMatch> m) => [
    for (final s in resolveSuggestions(ref, source.id, m)) s.item,
  ];
  final because = [
    for (final b in home.because)
      (
        title: (BuildContext c) => c.reason(b.seed.reason)!,
        items: items(b.items),
      ),
  ];
  final genres = [
    for (final g in home.genres)
      (
        title: (BuildContext c) => c.tr(
          '${g.genre.english} picked for you',
          '${g.genre.french} : choisis pour vous',
        ),
        items: items(g.items),
      ),
  ];
  final people = [
    for (final p in home.people)
      (
        title: (BuildContext c) => c.tr('With ${p.name}', 'Avec ${p.name}'),
        items: items(p.items),
      ),
  ];
  return HomeRows(
    signals: home.signals,
    picks: {
      for (final e in home.picks.entries)
        (e.key == null ? null : MediaKind.values[e.key!]): resolveSuggestions(
          ref,
          source.id,
          e.value,
        ),
    },
    rows: [
      for (var i = 0; i < 3; i++) ...[
        if (i < because.length) because[i],
        if (i < genres.length) genres[i],
        if (i < people.length) people[i],
      ],
    ],
  );
});

class TitleInsight {
  const TitleInsight({this.percent, this.reason, this.similar = const []});

  final int? percent;
  final ({ReasonKind kind, String text})? reason;
  final List<Suggested> similar;
}

final insightProvider = FutureProvider.autoDispose.family<TitleInsight, String>(
  (ref, key) async {
    ref.watch(revisionProvider);
    final source = ref.watch(sourceProvider);
    final profile = ref.watch(profileProvider);
    if (source == null || profile == null) return const TitleInsight();
    final split = key.indexOf(':');
    final kind = MediaKind.values.byName(key.substring(0, split));
    final group = key.substring(split + 1);
    final item = ref.read(libraryProvider).title(source.id, kind, group);
    if (item == null) return const TitleInsight();
    await ref.watch(metadataProvider(key).future);
    final artwork = await ref.watch(artworkProvider(key).future);
    final suggested = artwork == null
        ? const <CatalogItem>[]
        : ref.read(tmdbProvider).inPlaylist(source.id, artwork.similar);
    final result = await ref
        .watch(recommenderProvider)
        .title(
          source.id,
          profile.id,
          (kind: kind.index, group: group),
          suggested: [
            for (final s in suggested) (kind: s.kind.index, group: s.groupId),
          ],
        );
    if (result.similar.length < 6) ref.watch(metadataRevisionProvider);
    return TitleInsight(
      percent: result.percent,
      reason: result.reason,
      similar: resolveSuggestions(ref, source.id, result.similar),
    );
  },
);

final metadataProvider = FutureProvider.autoDispose
    .family<TitleMetadata?, String>((ref, key) async {
      final source = ref.watch(sourceProvider);
      if (source == null) return null;
      final library = ref.watch(libraryProvider);
      final split = key.indexOf(':');
      final kind = MediaKind.values.byName(key.substring(0, split));
      final item = library.title(source.id, kind, key.substring(split + 1));
      if (item == null || kind == MediaKind.channel) return null;
      final saved = library.metadata(item);
      if (kind == MediaKind.movie && !(saved?.complete ?? false)) {
        final api = ref.watch(xtreamProvider);
        if (api != null && source.type == SourceType.xtream) {
          try {
            library.saveMetadata([(item, await api.movie(item.id))]);
          } on SourceException {
            return saved;
          }
          return library.metadata(item);
        }
      }
      if (saved == null || saved.cast.isEmpty) {
        final artwork = await ref.watch(artworkProvider(key).future);
        if (artwork != null) {
          library.saveMetadata([
            (
              item,
              TitleMetadata(
                genres: artwork.genres.isEmpty
                    ? null
                    : artwork.genres.join(', '),
                cast: [for (final p in artwork.cast.take(12)) p.name],
                directors: [?artwork.director],
                plot: artwork.title.overview,
                minutes: artwork.runtime,
                complete: true,
              ),
            ),
          ]);
          return library.metadata(item);
        }
      }
      return saved;
    });

final startersProvider = FutureProvider.autoDispose<List<CatalogItem>>((
  ref,
) async {
  ref.watch(catalogRevisionProvider);
  final source = ref.watch(sourceProvider);
  if (source == null) return const [];
  final found = await ref.watch(recommenderProvider).starters(source.id);
  return [
    for (final s in resolveSuggestions(ref, source.id, found))
      if (s.item.image != null) s.item,
  ];
});

final photosProvider = FutureProvider.autoDispose
    .family<Map<String, String>, String>(
      (ref, names) => PeoplePhotos(
        ref.watch(gatewayProvider),
        ref.watch(libraryProvider),
      ).find(names.split('|')),
    );

final trailerProvider = FutureProvider.autoDispose
    .family<({bool available, String? title}), String>((ref, key) async {
      final library = ref.watch(libraryProvider);
      final cacheKey = 'trailer:$key';
      final saved = library.cached(cacheKey, const Duration(days: 14));
      if (saved != null) return (available: saved != '-', title: saved);
      try {
        final body = await ref
            .watch(gatewayProvider)
            .bytes(
              Uri.https('www.youtube.com', '/oembed', {
                'url': 'https://www.youtube.com/watch?v=$key',
                'format': 'json',
              }),
            );
        final title = trailerTitle(body);
        library.cache(cacheKey, title);
        return (available: true, title: title);
      } on SourceException catch (e) {
        final gone = e.detail == 'HTTP 404' || e.detail == 'HTTP 400';
        if (gone) library.cache(cacheKey, '-');
        return (available: !gone, title: null);
      } on FormatException {
        return (available: true, title: null);
      }
    });

final checkedTrailerProvider = FutureProvider.autoDispose
    .family<String?, ({String item, String video})>((ref, key) async {
      final trailer = await ref.watch(trailerProvider(key.video).future);
      final title = trailer.title;
      final source = ref.watch(sourceProvider);
      if (!trailer.available || title == null || source == null) return null;
      final library = ref.watch(libraryProvider);
      final split = key.item.indexOf(':');
      final kind = MediaKind.values.byName(key.item.substring(0, split));
      final item = library.title(
        source.id,
        kind,
        key.item.substring(split + 1),
      );
      if (item == null) return null;
      if (trailerMatches(title, [
        item.cleanTitle,
        for (final v in library.versions(source.id, kind, item.groupId))
          v.cleanTitle,
      ])) {
        return title;
      }
      final tmdb = (await ref.watch(artworkProvider(key.item).future))?.title;
      if (tmdb != null &&
          trailerMatches(title, [tmdb.title, tmdb.originalTitle])) {
        return title;
      }
      try {
        final known = await Wikidata(
          ref.watch(gatewayProvider),
          library,
        ).find(item);
        return trailerMatches(title, known.names) ? title : null;
      } on SourceException {
        return null;
      } on FormatException {
        return null;
      }
    });

class CollectorController extends Notifier<int> {
  MetadataCollector? _collector;

  @override
  int build() {
    ref.watch(catalogRevisionProvider);
    final source = ref.watch(sourceProvider);
    final api = ref.watch(xtreamProvider);
    ref.onDispose(() {
      _collector?.stop();
      _collector = null;
    });
    if (source == null || api == null || source.type != SourceType.xtream) {
      return 0;
    }
    final collector = _collector = MetadataCollector(
      source: source.id,
      library: ref.watch(libraryProvider),
      fetch: (item) => api.movie(item.id),
      mayRun: () =>
          !Playback.active &&
          !ref.read(refreshProvider).busy &&
          (WidgetsBinding.instance.lifecycleState ??
                  AppLifecycleState.resumed) ==
              AppLifecycleState.resumed,
      unmetered: () async {
        final links = await Connectivity().checkConnectivity();
        return links.contains(ConnectivityResult.wifi) ||
            links.contains(ConnectivityResult.ethernet);
      },
      onProgress: () => ref.read(metadataRevisionProvider.notifier).bump(),
    );
    unawaited(Future<void>.delayed(const Duration(seconds: 4), collector.run));
    return 0;
  }

  void focus(CatalogItem item) => _collector?.focus(item);
}

final collectorProvider = NotifierProvider<CollectorController, int>(
  CollectorController.new,
);
