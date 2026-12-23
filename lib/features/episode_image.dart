import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state.dart';
import '../core/ui.dart';
import '../data/episode_stills.dart';
import '../data/net/http_gateway.dart';
import '../data/tmdb/tmdb_api.dart';
import '../domain/models.dart';

typedef _Show = ({String source, String group});

CatalogItem? _series(Ref ref, _Show show) =>
    ref.watch(libraryProvider).title(show.source, MediaKind.series, show.group);

final _publicStillsProvider = FutureProvider.autoDispose
    .family<Map<String, String>, _Show>((ref, show) async {
      final series = _series(ref, show);
      if (series == null) return const {};
      return EpisodeStills(
        ref.watch(gatewayProvider),
        ref.watch(libraryProvider),
      ).find(series);
    });

final _tmdbStillsProvider = FutureProvider.autoDispose
    .family<Map<int, String>, ({_Show show, int season})>((ref, key) async {
      final tmdb = ref.watch(tmdbProvider);
      final series = _series(ref, key.show);
      if (!tmdb.enabled || series == null) return const {};
      try {
        final id = await tmdb.identify(series);
        if (id == null) return const {};
        return {
          for (final e in await tmdb.season(id, key.season))
            e.number: ?tmdbImage(e.still, 'w300'),
        };
      } on SourceException {
        return const {};
      }
    });

final savedStillsProvider = Provider.autoDispose
    .family<Map<String, String>, ({String source, String group})>((ref, show) {
      ref.watch(catalogRevisionProvider);
      final series = _series(ref, show);
      if (series == null) return const {};
      return {
        for (final e
            in ref.watch(libraryProvider).episodes(show.source, series.id))
          stillKey(e.season, e.number): ?e.image,
      };
    });

class EpisodeImage extends ConsumerWidget {
  const EpisodeImage({
    required this.series,
    required this.season,
    required this.number,
    this.image,
    this.cacheWidth = 480,
    super.key,
  });

  final CatalogItem series;
  final int season;
  final int number;
  final String? image;
  final int cacheWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final show = (source: series.sourceId, group: series.groupId);
    final still = ref
        .watch(_tmdbStillsProvider((show: show, season: season)))
        .value?[number];
    final cover = _SeriesCover(series, cacheWidth);
    return NetImage(
      still,
      cacheWidth: cacheWidth,
      placeholder: cover,
      fallback: NetImage(
        image,
        cacheWidth: cacheWidth,
        placeholder: cover,
        fallback: _PublicStill(
          show: show,
          episode: stillKey(season, number),
          cacheWidth: cacheWidth,
          cover: cover,
        ),
      ),
    );
  }
}

class _PublicStill extends ConsumerWidget {
  const _PublicStill({
    required this.show,
    required this.episode,
    required this.cacheWidth,
    required this.cover,
  });

  final _Show show;
  final String episode;
  final int cacheWidth;
  final Widget cover;

  @override
  Widget build(BuildContext context, WidgetRef ref) => NetImage(
    ref.watch(_publicStillsProvider(show)).value?[episode],
    cacheWidth: cacheWidth,
    placeholder: cover,
    fallback: cover,
  );
}

class _SeriesCover extends ConsumerWidget {
  const _SeriesCover(this.series, this.cacheWidth);

  final CatalogItem series;
  final int cacheWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tmdb = ref.watch(artworkProvider(series.key)).value?.title;
    final backdrop =
        tmdbImage(tmdb?.backdrop, 'w780') ??
        ref
            .watch(libraryProvider)
            .metadata(series)
            ?.backdrop
            ?.replaceFirst('/w1280/', '/w780/');
    return NetImage(
      backdrop,
      cacheWidth: cacheWidth,
      fallback: NetImage(
        series.image ?? tmdbImage(tmdb?.poster, 'w342'),
        cacheWidth: cacheWidth,
        alignment: const Alignment(0, -0.4),
        fallback: TitleFallback(series.cleanTitle),
      ),
    );
  }
}
