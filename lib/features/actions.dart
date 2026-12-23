import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/settings.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../data/downloads/download_manager.dart';
import '../data/library.dart';
import '../data/net/http_gateway.dart';
import '../domain/models.dart';
import 'details_screen.dart';
import 'player_screen.dart';
import 'rating.dart';

void openDetails(BuildContext context, CatalogItem item) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(builder: (_) => DetailsScreen(item: item)));

CatalogItem preferredVersion(WidgetRef ref, CatalogItem item) {
  final library = ref.read(libraryProvider);
  final versions = library.versions(item.sourceId, item.kind, item.groupId);
  if (versions.isEmpty) return item;
  final profile = ref.read(profileProvider);
  final chosen = profile == null
      ? null
      : library.versionChoice(profile.id, item);
  final saved = versions.where((v) => v.id == chosen).firstOrNull;
  if (saved != null) return saved;
  final french = ref.read(languageProvider) == 'fr';
  int score(CatalogItem v) {
    final frenchVersion =
        v.language == 'FR' || v.tags.contains('VF') || v.tags.contains('MULTI');
    return (frenchVersion == french ? 100 : 0) +
        (v.tags.contains('Full HD')
            ? 3
            : v.tags.contains('4K')
            ? 2
            : v.tags.contains('SD') || v.tags.contains('LOW')
            ? 0
            : 1);
  }

  return versions.reduce((a, b) => score(b) > score(a) ? b : a);
}

Future<List<Episode>> loadEpisodes(
  WidgetRef ref,
  CatalogItem series, {
  bool force = false,
}) async {
  final library = ref.read(libraryProvider);
  final saved = library.episodes(series.sourceId, series.id);
  final source = ref.read(sourceProvider);
  if (source?.type != SourceType.xtream) return saved;
  final key = 'episodes:${series.sourceId}:${series.id}';
  if (!force &&
      saved.isNotEmpty &&
      library.cached(key, const Duration(hours: 6)) != null) {
    return saved;
  }
  try {
    final details = await ref.read(xtreamProvider)!.series(series.id);
    library.saveMetadata([(series, details.metadata)]);
    if (details.episodes.isNotEmpty) {
      library
        ..saveEpisodes(series, details.episodes)
        ..cache(key, '1');
    }
    return details.episodes;
  } on SourceException {
    if (saved.isNotEmpty) return saved;
    rethrow;
  }
}

({Episode episode, WatchProgress? progress})? nextUp(
  List<Episode> episodes,
  List<WatchProgress> progress,
) {
  if (episodes.isEmpty) return null;
  final last = progress.firstOrNull;
  if (last == null) return (episode: episodes.first, progress: null);
  final index = episodes.indexWhere(
    (e) => e.season == last.season && e.number == last.episode,
  );
  if (index < 0) return (episode: episodes.first, progress: null);
  if (!last.finished) return (episode: episodes[index], progress: last);
  final next = episodes[index + 1 < episodes.length ? index + 1 : 0];
  final own = progress
      .where((p) => p.season == next.season && p.episode == next.number)
      .firstOrNull;
  return (episode: next, progress: own == null || own.finished ? null : own);
}

Future<void> _launch(
  BuildContext context,
  WidgetRef ref,
  PlayRequest request,
) async {
  final settings = ref.read(settingsProvider);
  final external = settings.externalPlayer;
  if (external == ExternalPlayer.vlc && Platform.isMacOS && !request.isLocal) {
    final opened = await Process.run('open', ['-a', 'VLC', request.url]);
    if (opened.exitCode == 0) return;
    if (context.mounted) {
      context.toast(
        context.tr(
          'VLC not found. Playing here instead.',
          'VLC introuvable. Lecture dans l’application.',
        ),
      );
    }
  } else if (external != ExternalPlayer.none && !request.isLocal) {
    final url = external == ExternalPlayer.vlc
        ? Uri.parse(
            Platform.isAndroid
                ? request.url.replaceFirst(RegExp('^https?'), 'vlc')
                : 'vlc-x-callback://x-callback-url/stream?url=${Uri.encodeComponent(request.url)}',
          )
        : Uri.parse(request.url);
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } on Object {
      if (!context.mounted) return;
    }
    if (context.mounted) {
      context.toast(
        context.tr(
          'External player not found. Playing here instead.',
          'Lecteur externe introuvable. Lecture dans l’application.',
        ),
      );
    }
  }
  if (!context.mounted) return;
  final downloads = ref.read(downloadsProvider.notifier);
  final revision = ref.read(revisionProvider.notifier);
  if (!request.isLocal) await downloads.holdForPlayback();
  if (!context.mounted) return;
  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PlayerScreen(request: request),
    ),
  );
  revision.bump();
  unawaited(downloads.releaseAfterPlayback());
}

DownloadEntry? _localFile(WidgetRef ref, String id) {
  final entry = ref
      .read(downloadsProvider)
      .where((d) => d.id == id && d.complete)
      .firstOrNull;
  return entry != null && File(entry.path).existsSync() ? entry : null;
}

Future<void> playItem(
  BuildContext context,
  WidgetRef ref,
  CatalogItem item, {
  bool fromStart = false,
}) async {
  switch (item.kind) {
    case MediaKind.channel:
      await playChannel(context, ref, item);
    case MediaKind.movie:
      final profile = ref.read(profileProvider)!;
      final version = preferredVersion(ref, item);
      final progress = ref
          .read(libraryProvider)
          .progressFor(profile.id, item)
          .firstOrNull;
      final local = _localFile(ref, downloadId(item));
      await _launch(
        context,
        ref,
        PlayRequest(
          item: version,
          url: local?.path ?? ref.read(xtreamProvider)!.movieUrl(version),
          isLocal: local != null,
          title: item.cleanTitle,
          start: fromStart || progress == null || progress.finished
              ? Duration.zero
              : Duration(milliseconds: progress.positionMs),
        ),
      );
    case MediaKind.series:
      final version = preferredVersion(ref, item);
      try {
        final episodes = await loadEpisodes(ref, version);
        if (!context.mounted) return;
        final profile = ref.read(profileProvider)!;
        final next = nextUp(
          episodes,
          ref.read(libraryProvider).progressFor(profile.id, item),
        );
        if (next == null) {
          context.toast(
            context.tr(
              'Your provider lists no episodes for this series.',
              'Votre fournisseur ne propose aucun épisode pour cette série.',
            ),
          );
          return;
        }
        await playEpisode(context, ref, version, next.episode, episodes);
      } on SourceException catch (e) {
        if (context.mounted) context.toast(context.failure(e));
      }
  }
}

String episodeLabel(BuildContext context, int season, int number) =>
    context.tr('S$season E$number', 'S$season É$number');

PlayRequest episodeRequest(
  BuildContext context,
  WidgetRef ref,
  CatalogItem series,
  Episode episode,
  List<Episode> episodes, {
  bool fromStart = false,
}) {
  final progress = ref
      .read(libraryProvider)
      .progressFor(ref.read(profileProvider)!.id, series)
      .where((p) => p.season == episode.season && p.episode == episode.number)
      .firstOrNull;
  final local = _localFile(ref, downloadId(series, episode: episode));
  return PlayRequest(
    item: series,
    url: local?.path ?? ref.read(xtreamProvider)!.episodeUrl(episode),
    isLocal: local != null,
    title: series.cleanTitle,
    subtitle: [
      episodeLabel(context, episode.season, episode.number),
      if (episode.title.isNotEmpty) episode.title,
    ].join(' · '),
    episode: episode,
    episodes: episodes,
    start: fromStart || progress == null || progress.finished
        ? Duration.zero
        : Duration(milliseconds: progress.positionMs),
  );
}

Future<void> playEpisode(
  BuildContext context,
  WidgetRef ref,
  CatalogItem series,
  Episode episode,
  List<Episode> episodes, {
  bool fromStart = false,
}) => _launch(
  context,
  ref,
  episodeRequest(context, ref, series, episode, episodes, fromStart: fromStart),
);

Future<void> playChannel(
  BuildContext context,
  WidgetRef ref,
  CatalogItem channel, {
  List<CatalogItem> channels = const [],
}) async {
  final version = preferredVersion(ref, channel);
  final api = ref.read(xtreamProvider)!;
  if (api.source.type == SourceType.xtream) {
    try {
      final account = await api.account().timeout(const Duration(seconds: 3));
      final limit = account.maxConnections ?? 0;
      if (context.mounted &&
          limit > 0 &&
          (account.activeConnections ?? 0) >= limit) {
        final go = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: Text(
              context.tr(
                'Someone may already be watching',
                'Quelqu’un regarde peut-être déjà',
              ),
            ),
            content: Text(
              context.tr(
                'Your subscription allows $limit screen(s) and the server says all are in use. It can take a few minutes to update after someone stops.',
                'Votre abonnement autorise $limit écran(s) et le serveur indique qu’ils sont tous utilisés. La mise à jour peut prendre quelques minutes après un arrêt.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.tr('Cancel', 'Annuler')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(context.tr('Watch anyway', 'Regarder quand même')),
              ),
            ],
          ),
        );
        if (go != true) return;
      }
    } on Object {
      if (!context.mounted) return;
    }
  }
  if (!context.mounted) return;
  await _launch(
    context,
    ref,
    PlayRequest(
      item: version,
      url: api.liveUrl(version),
      title: channel.cleanTitle,
      isLive: true,
      channels: channels,
    ),
  );
}

Future<void> playReplay(
  BuildContext context,
  WidgetRef ref,
  CatalogItem channel,
  Programme programme,
) async {
  final api = ref.read(xtreamProvider)!;
  try {
    final offset = await api.serverOffset();
    if (!context.mounted) return;
    await _launch(
      context,
      ref,
      PlayRequest(
        item: channel,
        url: api.replayUrl(channel, programme, serverOffset: offset),
        title: programme.title,
        subtitle: '${channel.cleanTitle} · ${clock(programme.start)}',
        isReplay: true,
      ),
    );
  } on SourceException catch (e) {
    if (context.mounted) context.toast(context.failure(e));
  }
}

Future<void> playDownload(
  BuildContext context,
  WidgetRef ref,
  DownloadEntry entry,
) async {
  final source = ref.read(sourceProvider);
  final library = ref.read(libraryProvider);
  final item =
      (source == null
          ? null
          : library.title(source.id, entry.kind, entry.groupId)) ??
      CatalogItem(
        sourceId: source?.id ?? '',
        kind: entry.kind,
        id: entry.groupId,
        title: entry.title,
        cleanTitle: entry.title,
        groupId: entry.groupId,
        image: entry.image,
      );
  final progress = library
      .progressFor(ref.read(profileProvider)!.id, item)
      .where((p) => p.season == entry.season && p.episode == entry.episode)
      .firstOrNull;
  await _launch(
    context,
    ref,
    PlayRequest(
      item: item,
      url: entry.path,
      isLocal: true,
      title: entry.title,
      subtitle: entry.subtitle,
      episode: entry.season == null
          ? null
          : Episode(
              id: entry.id,
              season: entry.season!,
              number: entry.episode!,
              title: '',
            ),
      start: progress == null || progress.finished
          ? Duration.zero
          : Duration(milliseconds: progress.positionMs),
    ),
  );
}

Future<void> startDownload(
  BuildContext context,
  WidgetRef ref,
  CatalogItem item, {
  List<Episode> episodes = const [],
}) async {
  final manager = ref.read(downloadsProvider.notifier);
  final api = ref.read(xtreamProvider)!;
  final version = item.kind == MediaKind.movie
      ? preferredVersion(ref, item)
      : item;
  context.toast(
    episodes.length > 1
        ? context.tr(
            '${episodes.length} episodes added to downloads',
            '${episodes.length} épisodes ajoutés aux téléchargements',
          )
        : context.tr('Added to downloads', 'Ajouté aux téléchargements'),
  );
  if (item.kind == MediaKind.movie) {
    await manager.add(version, api.movieUrl(version));
  } else {
    for (final e in episodes) {
      await manager.add(version, api.episodeUrl(e), episode: e);
    }
  }
}

void showItemSheet(
  BuildContext context,
  WidgetRef ref,
  CatalogItem item, {
  bool history = false,
}) {
  final profile = ref.read(profileProvider)!;
  final library = ref.read(libraryProvider);
  final listed = library.inMyList(profile.id, item);
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(
              item.cleanTitle,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.play_arrow_rounded),
            title: Text(context.tr('Play', 'Lecture')),
            onTap: () {
              Navigator.pop(sheet);
              playItem(context, ref, item);
            },
          ),
          ListTile(
            leading: Icon(listed ? Icons.check : Icons.add),
            title: Text(
              listed
                  ? context.tr('Remove from My List', 'Retirer de Ma liste')
                  : context.tr('Add to My List', 'Ajouter à Ma liste'),
            ),
            onTap: () {
              library.setMyList(profile.id, item, !listed);
              ref.read(revisionProvider.notifier).bump();
              Navigator.pop(sheet);
            },
          ),
          if (item.kind != MediaKind.channel)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: RatingChoices(
                item: item,
                onRated: () => Navigator.pop(sheet),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(context.tr('Details', 'Détails')),
            onTap: () {
              Navigator.pop(sheet);
              openDetails(context, item);
            },
          ),
          if (history)
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: Text(
                context.tr('Remove from this row', 'Retirer de cette ligne'),
              ),
              onTap: () {
                library.hideFromHistory(profile.id, item);
                ref.read(revisionProvider.notifier).bump();
                Navigator.pop(sheet);
              },
            ),
        ],
      ),
    ),
  );
}
