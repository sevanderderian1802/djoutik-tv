import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/adaptive.dart';
import '../core/brand.dart';
import '../core/platform.dart';
import '../core/state.dart';
import '../core/suggestions.dart';
import '../core/ui.dart';
import '../data/downloads/download_manager.dart';
import '../data/net/http_gateway.dart';
import '../data/tmdb/tmdb_api.dart';
import '../domain/models.dart';
import 'actions.dart';
import 'episode_image.dart';
import 'people.dart';
import 'rating.dart';
import 'similar.dart';
import 'trailers.dart';

class DetailsScreen extends ConsumerStatefulWidget {
  const DetailsScreen({required this.item, super.key});

  final CatalogItem item;

  @override
  ConsumerState<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends ConsumerState<DetailsScreen> {
  late CatalogItem _version = preferredVersion(ref, widget.item);
  List<Episode>? _episodes;
  SourceException? _error;
  int? _season;
  int _tab = 0;
  final _stills = <int, Map<int, TmdbEpisode>>{};

  CatalogItem get item => widget.item;

  @override
  void initState() {
    super.initState();
    if (item.kind == MediaKind.series) unawaited(_loadEpisodes());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(collectorProvider.notifier).focus(item);
    });
  }

  Future<void> _loadEpisodes() async {
    setState(() {
      _episodes = null;
      _error = null;
    });
    try {
      final episodes = await loadEpisodes(ref, _version);
      if (!mounted) return;
      final next = nextUp(episodes, _progress());
      setState(() {
        _episodes = episodes;
        _season = next?.episode.season;
      });
      unawaited(_loadStills());
    } on SourceException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadStills() async {
    final season = _season;
    final tmdb = ref.read(tmdbProvider);
    if (season == null || !tmdb.enabled || _stills.containsKey(season)) return;
    try {
      final id = await tmdb.identify(item);
      if (id == null) return;
      final list = await tmdb.season(id, season);
      if (mounted) {
        setState(() => _stills[season] = {for (final e in list) e.number: e});
      }
    } on SourceException {
      return;
    }
  }

  List<WatchProgress> _progress() => ref
      .read(libraryProvider)
      .progressFor(ref.read(profileProvider)!.id, item);

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    final library = ref.watch(libraryProvider);
    final profile = ref.watch(profileProvider)!;
    final artwork = ref.watch(artworkProvider(item.key));
    final tmdb = artwork.value;
    final data =
        ref.watch(metadataProvider(item.key)).value ?? library.metadata(item);
    final insight = ref.watch(insightProvider(item.key)).value;
    final rating = library.feedback(profile.id, item);
    final listed = library.inMyList(profile.id, item);
    final progress = _progress();
    final next = item.kind == MediaKind.series && _episodes != null
        ? nextUp(_episodes!, progress)
        : null;
    final resume = item.kind == MediaKind.movie
        ? progress.where((p) => !p.finished).firstOrNull
        : next?.progress;
    final backdrop = tmdbImage(tmdb?.title.backdrop, 'w1280') ?? data?.backdrop;
    final overview = tmdb?.title.overview ?? data?.plot;
    final runtime = tmdb?.runtime ?? data?.minutes;
    final genres = context.genres(data, tmdb);
    final directors = tmdb?.director == null
        ? data?.directors ?? const <String>[]
        : [tmdb!.director!];
    final cast = tmdb != null && tmdb.cast.isNotEmpty
        ? [for (final p in tmdb.cast) CastMember.tmdb(p)]
        : [for (final n in data?.cast ?? const <String>[]) CastMember(n)];
    final trailers = tmdb?.trailers ?? const <Trailer>[];
    final seasons = {for (final e in _episodes ?? const <Episode>[]) e.season};
    final why = context.reason(insight?.reason);
    final versions = item.versionCount > 1
        ? library.versions(item.sourceId, item.kind, item.groupId)
        : const <CatalogItem>[];

    final main = [
      Align(alignment: Alignment.centerLeft, child: KindLabel(item.kind)),
      const SizedBox(height: 6),
      Text(
        tmdb?.title.title ?? item.cleanTitle,
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (insight?.percent case final percent? when percent >= 50)
            Text(
              context.matchLabel(percent),
              style: const TextStyle(
                color: Palette.match,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (item.year ?? tmdb?.title.year case final year?)
            Text('$year', style: const TextStyle(color: Palette.muted)),
          if (runtime != null && runtime > 0)
            Text(
              formatMinutes(runtime),
              style: const TextStyle(color: Palette.muted),
            ),
          if (seasons.isNotEmpty)
            Text(
              context.tr(
                '${seasons.length} season${seasons.length > 1 ? 's' : ''}',
                '${seasons.length} saison${seasons.length > 1 ? 's' : ''}',
              ),
              style: const TextStyle(color: Palette.muted),
            ),
          if ((tmdb?.rating ?? item.rating ?? 0) > 0)
            Text(
              '★ ${(tmdb?.rating ?? item.rating!).toStringAsFixed(1)}',
              style: const TextStyle(color: Palette.muted),
            ),
          if (_version.language != null) Badge2(_version.language!),
          for (final t in _version.tags) Badge2(t),
        ],
      ),
      if (why != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(why, style: const TextStyle(fontSize: 14)),
        ),
      const SizedBox(height: 16),
      if (resume != null) ...[
        LinearProgressIndicator(value: resume.fraction),
        const SizedBox(height: 10),
      ],
      FilledButton.icon(
        autofocus: PlatformBridge.isTv,
        style: lightButton,
        onPressed: item.kind == MediaKind.series && next == null
            ? null
            : () => item.kind == MediaKind.movie
                  ? playItem(context, ref, item)
                  : playEpisode(
                      context,
                      ref,
                      _version,
                      next!.episode,
                      _episodes!,
                    ),
        icon: const Icon(Icons.play_arrow_rounded),
        label: Text(_playLabel(context, resume != null, next?.episode)),
      ),
      const SizedBox(height: 10),
      _Shortcuts(
        children: [
          _Shortcut(
            icon: listed ? Icons.check : Icons.add,
            label: context.tr('My List', 'Ma liste'),
            onTap: () {
              library.setMyList(profile.id, item, !listed);
              ref.read(revisionProvider.notifier).bump();
            },
          ),
          _Shortcut(
            icon: rating == null
                ? Icons.thumb_up_outlined
                : ratingLook(context, rating).on,
            label: rating == null
                ? context.tr('Rate', 'Évaluer')
                : context.tr('Rated', 'Évalué'),
            onTap: () => showRatingSheet(context, item),
          ),
          if (item.kind == MediaKind.movie) _DownloadShortcut(item: item),
          if (item.kind == MediaKind.movie && resume != null)
            _Shortcut(
              icon: Icons.replay,
              label: context.tr('From start', 'Depuis le début'),
              onTap: () => playItem(context, ref, item, fromStart: true),
            ),
          if (versions.length > 1)
            _Shortcut(
              icon: Icons.tune,
              label: context.tr(
                '${versions.length} versions',
                '${versions.length} versions',
              ),
              onTap: () => _chooseVersion(versions),
            ),
        ],
      ),
    ];
    final about = [
      if (overview != null) ...[
        const SizedBox(height: 14),
        _Expandable(overview),
      ],
      if (genres.isNotEmpty) ...[
        const SizedBox(height: 14),
        _Fact(context.tr('Genres', 'Genres'), genres.join(', ')),
      ],
      if (directors.isNotEmpty) ...[
        const SizedBox(height: 4),
        _Fact(
          item.kind == MediaKind.series
              ? context.tr('Created by', 'Création')
              : context.tr('Director', 'Réalisation'),
          directors.join(', '),
        ),
      ],
    ];

    return Scaffold(
      backgroundColor: Palette.ink,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: (backdrop ?? item.image) == null
                ? 120
                : context.wide
                ? (MediaQuery.sizeOf(context).width * 0.5).clamp(340, 420)
                : 300,
            backgroundColor: Palette.ink,
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) => switch (v) {
                  'match' => _correctMatch(),
                  'watched' => _markMovie(true),
                  'unwatched' => _markMovie(false),
                  _ => unawaited(_loadEpisodes()),
                },
                itemBuilder: (context) => [
                  if (item.kind == MediaKind.movie)
                    progress.any((p) => p.finished)
                        ? PopupMenuItem(
                            value: 'unwatched',
                            child: Text(
                              context.tr(
                                'Mark as not watched',
                                'Marquer comme non vu',
                              ),
                            ),
                          )
                        : PopupMenuItem(
                            value: 'watched',
                            child: Text(
                              context.tr('Mark as watched', 'Marquer comme vu'),
                            ),
                          ),
                  if (ref.read(tmdbProvider).enabled)
                    PopupMenuItem(
                      value: 'match',
                      child: Text(
                        context.tr(
                          'Wrong title or image?',
                          'Mauvais titre ou image ?',
                        ),
                      ),
                    ),
                  if (item.kind == MediaKind.series)
                    PopupMenuItem(
                      value: 'reload',
                      child: Text(
                        context.tr(
                          'Check for new episodes',
                          'Chercher de nouveaux épisodes',
                        ),
                      ),
                    ),
                ],
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  NetImage(
                    backdrop ?? item.image,
                    alignment: Alignment.topCenter,
                    cacheWidth: 1280,
                    fallback: NetImage(
                      item.image,
                      alignment: Alignment.topCenter,
                      cacheWidth: 1280,
                      fallback: const ColoredBox(color: Palette.panel),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x66000000),
                          Color(0x00000000),
                          Palette.ink,
                        ],
                        stops: [0, 0.45, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: context.wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 11, child: _column(main)),
                        const SizedBox(width: 32),
                        Expanded(flex: 10, child: _column(about)),
                      ],
                    )
                  : _column([...main, ...about]),
            ),
          ),
          SliverToBoxAdapter(
            child: CastAndTrailers(
              cast: cast,
              trailers: trailers,
              item: item.key,
              suggested: data?.trailer,
              name: tmdb?.title.title ?? item.cleanTitle,
              backdrop: backdrop,
            ),
          ),
          SliverToBoxAdapter(
            child: _Tabs(
              labels: [
                if (item.kind == MediaKind.series)
                  context.tr('Episodes', 'Épisodes'),
                context.tr('More Like This', 'Titres similaires'),
              ],
              selected: _tab,
              onSelected: (i) => setState(() => _tab = i),
            ),
          ),
          if (item.kind == MediaKind.series && _tab == 0)
            ..._episodeSlivers(progress)
          else if (insight == null)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else
            SimilarGrid(insight.similar),
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  Widget _column(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );

  String _playLabel(BuildContext context, bool resuming, Episode? episode) {
    final action = resuming
        ? context.tr('Resume', 'Reprendre')
        : context.tr('Play', 'Lecture');
    return episode == null
        ? action
        : '$action ${episodeLabel(context, episode.season, episode.number)}';
  }

  List<Widget> _episodeSlivers(List<WatchProgress> progress) {
    if (_error != null) {
      return [
        SliverToBoxAdapter(
          child: EmptyState(
            icon: Icons.cloud_off,
            title: context.tr('Episodes unavailable', 'Épisodes indisponibles'),
            body: context.failure(_error!),
            action: FilledButton(
              onPressed: _loadEpisodes,
              child: Text(context.tr('Try again', 'Réessayer')),
            ),
          ),
        ),
      ];
    }
    final all = _episodes;
    if (all == null) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }
    if (all.isEmpty) return const [];
    final seasons = {for (final e in all) e.season}.toList()..sort();
    final shown = all.where((e) => e.season == _season).toList();
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: PopupMenuButton<int>(
                    enabled: seasons.length > 1,
                    initialValue: _season,
                    tooltip: context.tr(
                      'Choose a season',
                      'Choisir une saison',
                    ),
                    onSelected: (s) {
                      setState(() => _season = s);
                      unawaited(_loadStills());
                    },
                    itemBuilder: (context) => [
                      for (final s in seasons)
                        PopupMenuItem(
                          value: s,
                          child: Text(context.tr('Season $s', 'Saison $s')),
                        ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF242424),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Palette.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.tr('Season $_season', 'Saison $_season'),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (seasons.length > 1)
                            const Icon(Icons.arrow_drop_down),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: context.tr('Download season', 'Télécharger la saison'),
                onPressed: () => _downloadSeason(shown),
                icon: const Icon(Icons.download_for_offline_outlined),
              ),
            ],
          ),
        ),
      ),
      SliverList.builder(
        itemCount: shown.length,
        itemBuilder: (context, i) {
          final e = shown[i];
          return _EpisodeTile(
            series: _version,
            episode: e,
            extra: _stills[_season]?[e.number],
            progress: progress
                .where((p) => p.season == e.season && p.episode == e.number)
                .firstOrNull,
            onPlay: () => playEpisode(context, ref, _version, e, all),
          );
        },
      ),
    ];
  }

  Future<void> _downloadSeason(List<Episode> episodes) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          context.tr(
            'Download ${episodes.length} episodes?',
            'Télécharger ${episodes.length} épisodes ?',
          ),
        ),
        content: Text(
          context.tr(
            'They download one after the other and can take several gigabytes.',
            'Ils se téléchargent l’un après l’autre et peuvent occuper plusieurs gigaoctets.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel', 'Annuler')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Download', 'Télécharger')),
          ),
        ],
      ),
    );
    if (go == true && mounted) {
      await startDownload(context, ref, _version, episodes: episodes);
    }
  }

  void _markMovie(bool watched) {
    final library = ref.read(libraryProvider);
    final profile = ref.read(profileProvider)!;
    if (watched) {
      library.saveProgress(
        profile.id,
        item,
        position: Duration.zero,
        duration: Duration.zero,
        finished: true,
      );
    } else {
      library.clearProgress(profile.id, item);
    }
    ref.read(revisionProvider.notifier).bump();
  }

  void _chooseVersion(List<CatalogItem> versions) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final v in versions)
              ListTile(
                leading: Icon(
                  Icons.check,
                  color: v.id == _version.id
                      ? Palette.text
                      : Colors.transparent,
                ),
                title: Text(v.versionLabel),
                subtitle: Text(
                  v.title,
                  style: const TextStyle(color: Palette.muted),
                ),
                onTap: () {
                  ref
                      .read(libraryProvider)
                      .chooseVersion(ref.read(profileProvider)!.id, v);
                  setState(() => _version = v);
                  Navigator.pop(sheet);
                  if (item.kind == MediaKind.series) unawaited(_loadEpisodes());
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _correctMatch() async {
    final result = await Navigator.of(
      context,
    ).push<int>(MaterialPageRoute(builder: (_) => _MatchScreen(item: item)));
    if (result == null || !mounted) return;
    ref.read(libraryProvider).setCorrection(item, result == 0 ? null : result);
    _stills.clear();
    ref.invalidate(artworkProvider(item.key));
    unawaited(_loadStills());
  }
}

class _MatchScreen extends ConsumerStatefulWidget {
  const _MatchScreen({required this.item});

  final CatalogItem item;

  @override
  ConsumerState<_MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends ConsumerState<_MatchScreen> {
  late final _query = TextEditingController(text: widget.item.cleanTitle);
  List<TmdbTitle> _results = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_search());
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_query.text.trim().isEmpty) return;
    try {
      final r = await ref
          .read(tmdbProvider)
          .searchKind(widget.item.kind, _query.text.trim());
      if (mounted) setState(() => _results = r);
    } on SourceException catch (e) {
      if (mounted) context.toast(context.failure(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('Choose the right title', 'Choisir le bon titre')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, 0),
          child: Text(context.tr('Reset', 'Réinitialiser')),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search)),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _results.length,
            itemBuilder: (context, i) {
              final t = _results[i];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                leading: SizedBox(
                  width: 44,
                  child: NetImage(
                    tmdbImage(t.poster, 'w154'),
                    fallback: const Icon(Icons.movie_outlined),
                  ),
                ),
                title: Text(
                  '${t.title}${t.year == null ? '' : ' (${t.year})'}',
                ),
                subtitle: Text(
                  t.overview ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(context, t.id),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final perRow = context.largeText && children.length > 3
        ? (children.length == 4 ? 2 : 3)
        : children.length;
    return LayoutBuilder(
      builder: (context, box) => Wrap(
        children: [
          for (final child in children)
            SizedBox(width: box.maxWidth / perRow, child: child),
        ],
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(4),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
      child: Column(
        children: [
          Icon(icon),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Palette.muted),
          ),
        ],
      ),
    ),
  );
}

class _DownloadShortcut extends ConsumerWidget {
  const _DownloadShortcut({required this.item});

  final CatalogItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref
        .watch(downloadsProvider)
        .where((d) => d.id == downloadId(item))
        .firstOrNull;
    return _Shortcut(
      icon: switch (entry?.status) {
        'complete' => Icons.download_done,
        null || 'failed' || 'missing' => Icons.download_outlined,
        _ => Icons.downloading,
      },
      label: switch (entry?.status) {
        'complete' => context.tr('Downloaded', 'Téléchargé'),
        null || 'failed' || 'missing' => context.tr('Download', 'Télécharger'),
        _ => '${(entry!.progress * 100).round()} %',
      },
      onTap: () => startDownload(context, ref, item),
    );
  }
}

class _Expandable extends StatefulWidget {
  const _Expandable(this.text);

  final String text;

  @override
  State<_Expandable> createState() => _ExpandableState();
}

class _ExpandableState extends State<_Expandable> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => _open = !_open),
    child: AnimatedSize(
      duration: const Duration(milliseconds: 180),
      alignment: Alignment.topCenter,
      child: Text(
        widget.text,
        maxLines: _open ? null : (context.wide ? 7 : 4),
        overflow: _open ? null : TextOverflow.ellipsis,
        style: const TextStyle(height: 1.45, fontSize: 15),
      ),
    ),
  );
}

class _EpisodeTile extends ConsumerWidget {
  const _EpisodeTile({
    required this.series,
    required this.episode,
    required this.onPlay,
    this.extra,
    this.progress,
  });

  final CatalogItem series;
  final Episode episode;
  final TmdbEpisode? extra;
  final WatchProgress? progress;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final download = ref
        .watch(downloadsProvider)
        .where((d) => d.id == downloadId(series, episode: episode))
        .firstOrNull;
    final title =
        extra?.name ??
        (episode.title.isEmpty
            ? context.tr(
                'Episode ${episode.number}',
                'Épisode ${episode.number}',
              )
            : episode.title);
    final plot = extra?.overview ?? episode.plot;
    final minutes = (episode.durationSecs ?? 0) ~/ 60;
    final wide = context.wide;
    return InkWell(
      onTap: onPlay,
      onLongPress: () => _menu(context, ref),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    width: wide ? 208 : 128,
                    height: wide ? 117 : 72,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        EpisodeImage(
                          series: series,
                          season: episode.season,
                          number: episode.number,
                          image: episode.image,
                        ),
                        const Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Color(0x80000000),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.play_circle_outline, size: 36),
                          ),
                        ),
                        if (progress != null)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: LinearProgressIndicator(
                              value: progress!.finished
                                  ? 1
                                  : progress!.fraction,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${episode.number}. $title',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (minutes > 0 || progress?.finished == true)
                        Text(
                          [
                            if (minutes > 0) formatMinutes(minutes),
                            if (progress?.finished == true)
                              context.tr('Watched', 'Vu'),
                          ].join(' · '),
                          style: const TextStyle(
                            color: Palette.muted,
                            fontSize: 13,
                          ),
                        ),
                      if (wide && plot != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: _plot(plot),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Download', 'Télécharger'),
                  onPressed: () =>
                      startDownload(context, ref, series, episodes: [episode]),
                  icon: switch (download?.status) {
                    'complete' => const Icon(
                      Icons.download_done,
                      color: Palette.text,
                    ),
                    null ||
                    'failed' ||
                    'missing' => const Icon(Icons.download_outlined),
                    _ => SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        value: download!.progress == 0
                            ? null
                            : download.progress,
                      ),
                    ),
                  },
                ),
              ],
            ),
            if (!wide && plot != null)
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 8),
                child: _plot(plot),
              ),
          ],
        ),
      ),
    );
  }

  Widget _plot(String text) => Text(
    text,
    maxLines: 3,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(color: Palette.muted, fontSize: 13, height: 1.4),
  );

  void _menu(BuildContext context, WidgetRef ref) {
    final library = ref.read(libraryProvider);
    final profile = ref.read(profileProvider)!;
    final watched = progress?.finished == true;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListTile(
          leading: Icon(watched ? Icons.visibility_off : Icons.visibility),
          title: Text(
            watched
                ? context.tr('Mark as not watched', 'Marquer comme non vu')
                : context.tr('Mark as watched', 'Marquer comme vu'),
          ),
          onTap: () {
            if (watched) {
              library.clearProgress(
                profile.id,
                series,
                season: episode.season,
                episode: episode.number,
              );
            } else {
              library.saveProgress(
                profile.id,
                series,
                season: episode.season,
                episode: episode.number,
                position: Duration.zero,
                duration: Duration.zero,
                finished: true,
              );
            }
            ref.read(revisionProvider.notifier).bump();
            Navigator.pop(sheet);
          },
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: context.tr('$label: ', '$label : '),
          style: const TextStyle(color: Color(0xFF8C8C8C)),
        ),
        TextSpan(text: value),
      ],
    ),
    style: const TextStyle(fontSize: 14, height: 1.4),
  );
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 24, bottom: 4),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Palette.line)),
    ),
    child: Row(
      children: [
        for (final (i, label) in labels.indexed)
          Padding(
            padding: const EdgeInsets.only(right: 24),
            child: Semantics(
              button: true,
              selected: i == selected,
              child: InkWell(
                onTap: () => onSelected(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        width: 4,
                        color: i == selected
                            ? Palette.accent
                            : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: i == selected ? Palette.text : Palette.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
