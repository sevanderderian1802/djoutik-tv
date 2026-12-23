import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/adaptive.dart';
import '../core/brand.dart';
import '../core/platform.dart';
import '../core/state.dart';
import '../core/suggestions.dart';
import '../core/ui.dart';
import '../data/library.dart';
import '../data/net/http_gateway.dart';
import '../data/tmdb/tmdb_api.dart';
import '../domain/models.dart';
import 'actions.dart';
import 'browse.dart';
import 'profile_source_screen.dart';
import 'profiles_screen.dart';
import 'taste_screen.dart';

typedef RowKey = ({MediaKind kind, int? genre});

final discoveryProvider = FutureProvider.family<List<CatalogItem>, RowKey>((
  ref,
  key,
) async {
  ref.watch(catalogRevisionProvider);
  final tmdb = ref.watch(tmdbProvider);
  final source = ref.watch(sourceProvider);
  if (!tmdb.enabled || source == null) return const [];
  try {
    final titles = key.genre == null
        ? await tmdb.trending(key.kind)
        : await tmdb.discover(key.kind, key.genre!);
    return tmdb.inPlaylist(source.id, titles);
  } on SourceException {
    return const [];
  }
});

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({required this.onOpenLive, super.key});

  final VoidCallback onOpenLive;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  MediaKind? _kind;

  Widget Function()? _personal(HomeRows? home, int index) {
    if (home == null || index >= home.rows.length) return null;
    final row = home.rows[index];
    final items = [
      for (final i in row.items)
        if (_kind == null || i.kind == _kind) i,
    ];
    return items.length < 4
        ? null
        : () => PosterRow(title: row.title(context), items: items);
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..watch(revisionProvider)
      ..watch(catalogRevisionProvider)
      ..watch(guideRevisionProvider);
    final library = ref.watch(libraryProvider);
    final source = ref.watch(sourceProvider);
    final profile = ref.watch(profileProvider);
    if (source == null || profile == null) return const SizedBox.shrink();
    final refresh = ref.watch(refreshProvider);
    final kinds = _kind == null
        ? const [MediaKind.movie, MediaKind.series]
        : [_kind!];
    bool wanted(CatalogItem i) => _kind == null || i.kind == _kind;

    final resume = library
        .continueWatching(source.id, profile.id)
        .where((e) => wanted(e.item))
        .toList();
    final again = library
        .watchAgain(source.id, profile.id)
        .where((e) => wanted(e.item))
        .toList();
    final list = library.myList(source.id, profile.id).where(wanted).toList();
    final favorites = _kind == null
        ? library.favorites(source.id, profile.id)
        : const <CatalogItem>[];
    final trending = {
      for (final k in kinds)
        k:
            ref.watch(discoveryProvider((kind: k, genre: null))).value ??
            const <CatalogItem>[],
    };
    final recent = {
      for (final k in kinds)
        k: library.titles(
          source.id,
          k,
          filter: const TitleFilter(sort: TitleSort.recent),
          limit: 30,
        ),
    };
    final forYou = ref.watch(homeSuggestionsProvider).value;
    final picks = forYou?.picks[_kind] ?? const <Suggested>[];
    final candidates = [
      for (final p in picks.take(6))
        if (p.item.image != null) p.item,
      for (final k in kinds) ...trending[k]!.take(4),
      for (final k in kinds)
        ...recent[k]!.where((i) => i.image != null).take(2),
    ];
    final hero = candidates.isEmpty
        ? null
        : candidates[DateTime.now().day % candidates.length.clamp(1, 6)];
    final hasTmdb = ref.watch(tmdbProvider).enabled;

    void seeAll(String title, List<CatalogItem> items) =>
        Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => GridScreen(title: title, items: items),
          ),
        );
    void browse(MediaKind kind, {String? category, TitleSort? sort}) =>
        Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => BrowseScreen(
              kind: kind,
              initialCategory: category,
              initialSort: sort ?? TitleSort.playlist,
            ),
          ),
        );
    String kindName(MediaKind k) => k == MediaKind.movie
        ? context.tr('Movies', 'Films')
        : context.tr('TV shows', 'Séries');

    final sections = <Widget Function()>[
      if (resume.isNotEmpty)
        () => ContinueRow(
          title: context.tr('Continue watching', 'Reprendre la lecture'),
          entries: resume,
        ),
      if (picks.isNotEmpty)
        () {
          final title = context.tr(
            'Top Picks for ${profile.name}',
            'Sélection pour ${profile.name}',
          );
          final items = [for (final p in picks) p.item];
          return PosterRow(
            title: title,
            items: items,
            onMore: () => seeAll(title, items),
          );
        },
      if (forYou != null &&
          forYou.signals < 3 &&
          recent.values.any((r) => r.isNotEmpty))
        () => const TasteInvite(),
      ?_personal(forYou, 0),
      if (favorites.isNotEmpty)
        () => LiveNowRow(channels: favorites, onMore: widget.onOpenLive),
      if (list.isNotEmpty)
        () {
          final title = context.tr('My List', 'Ma liste');
          return PosterRow(
            title: title,
            items: list,
            onMore: () => seeAll(title, list),
          );
        },
      for (final k in kinds)
        if (trending[k]!.isNotEmpty)
          () {
            final title = context.tr(
              'Trending ${k == MediaKind.movie ? 'movies' : 'TV shows'}',
              '${kindName(k)} en tendance',
            );
            return trending[k]!.length < 10
                ? PosterRow(
                    title: title,
                    items: trending[k]!,
                    onMore: () => seeAll(title, trending[k]!),
                  )
                : TopTenRow(
                    title: context.tr(
                      'Top 10 ${k == MediaKind.movie ? 'movies' : 'TV shows'} this week',
                      'Top 10 des ${k == MediaKind.movie ? 'films' : 'séries'} cette semaine',
                    ),
                    items: trending[k]!.take(10).toList(),
                    onMore: () => seeAll(title, trending[k]!),
                  );
          },
      for (final k in kinds)
        if (recent[k]!.isNotEmpty)
          () => PosterRow(
            title: context.tr(
              'Recently added ${k == MediaKind.movie ? 'movies' : 'TV shows'}',
              '${kindName(k)} ajoutés récemment',
            ),
            items: recent[k]!,
            onMore: () => browse(k, sort: TitleSort.recent),
          ),
      for (var i = 1; i < (forYou?.rows.length ?? 0); i++)
        ?_personal(forYou, i),
      if (hasTmdb)
        for (final k in kinds)
          for (final e
              in (k == MediaKind.movie ? movieGenres : seriesGenres).entries)
            () => _GenreRow(
              rowKey: (kind: k, genre: e.key),
              title: _kind == null
                  ? '${context.tr(e.value.$1, e.value.$2)} · ${kindName(k)}'
                  : context.tr(e.value.$1, e.value.$2),
              onMore: seeAll,
            )
      else
        for (final k in kinds)
          for (final c in library.categories(source.id, k).take(12))
            () => _CategoryRow(
              category: c,
              title: _kind == null
                  ? '${context.categoryName(c)} · ${kindName(k)}'
                  : context.categoryName(c),
              onMore: () => browse(k, category: c.id),
            ),
      if (again.isNotEmpty)
        () => PosterRow(
          title: context.tr('Watch again', 'À revoir'),
          items: [for (final e in again) e.item],
        ),
    ];

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => ref.read(refreshProvider.notifier).refresh(),
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              floating: true,
              titleSpacing: 16,
              flexibleSpace: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xB3000000),
                      Color(0x80000000),
                      Color(0x00000000),
                    ],
                    stops: [0, 0.6, 1],
                  ),
                ),
              ),
              title: const Wordmark(height: 30),
              actions: [
                if (refresh.busy || refresh.guideLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                IconButton(
                  tooltip: context.tr('Switch profile', 'Changer de profil'),
                  onPressed: () =>
                      ref.read(profileProvider.notifier).choose(null),
                  icon: ProfileAvatar(profile, size: 28),
                ),
                const SizedBox(width: 4),
              ],
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final k in const [MediaKind.series, MediaKind.movie])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(kindName(k)),
                            selected: _kind == k,
                            onSelected: (on) =>
                                setState(() => _kind = on ? k : null),
                          ),
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.folder_outlined, size: 18),
                        label: Text(context.tr('Categories', 'Catégories')),
                        onPressed: () => browse(_kind ?? MediaKind.movie),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (refresh.error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    context.failure(refresh.error!),
                    style: const TextStyle(color: Palette.error),
                  ),
                ),
              ),
            if (hero != null) SliverToBoxAdapter(child: _Hero(item: hero)),
            if (sections.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.live_tv,
                  title: refresh.busy
                      ? context.tr(
                          'Preparing your library…',
                          'Préparation de votre bibliothèque…',
                        )
                      : context.tr('Nothing to show yet', 'Rien à afficher'),
                ),
              ),
            SliverList.builder(
              itemCount: sections.length,
              itemBuilder: (context, i) => sections[i](),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.item});

  final CatalogItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(artworkProvider(item.key)).value;
    final profile = ref.watch(profileProvider)!;
    final library = ref.watch(libraryProvider);
    final listed = library.inMyList(profile.id, item);
    final poster = tmdbImage(details?.title.poster, 'w780') ?? item.image;
    final logo = tmdbImage(details?.logo, 'w500');
    final wide = context.wide;
    final title = Text(
      details?.title.title ?? item.cleanTitle,
      textAlign: wide ? TextAlign.start : TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.headlineMedium,
    );
    if (wide) {
      final data =
          ref.watch(metadataProvider(item.key)).value ?? library.metadata(item);
      return _WideHero(
        item: item,
        image: tmdbImage(details?.title.backdrop, 'w1280') ?? data?.backdrop,
        poster: poster,
        title: logo == null
            ? title
            : SizedBox(
                height: 96,
                child: NetImage(
                  logo,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomLeft,
                  fallback: title,
                ),
              ),
        facts: [
          if (item.year != null) '${item.year}',
          if (data?.minutes case final minutes?) formatMinutes(minutes),
          ...context.genres(data, details).take(3),
        ],
        plot: details?.title.overview ?? data?.plot,
        listed: listed,
        onList: () {
          library.setMyList(profile.id, item, !listed);
          ref.read(revisionProvider.notifier).bump();
        },
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: GestureDetector(
        onTap: () => openDetails(context, item),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [
              BoxShadow(color: Color(0x99000000), blurRadius: 28),
            ],
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0x40FFFFFF)),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.62,
            ),
            child: AspectRatio(
              aspectRatio: 0.74,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  NetImage(
                    poster,
                    cacheWidth: 900,
                    alignment: Alignment.topCenter,
                    fallback: const ColoredBox(color: Palette.panel),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0xF2000000)],
                        stops: [0.45, 1],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        KindLabel(item.kind),
                        const SizedBox(height: 8),
                        if (logo == null)
                          title
                        else
                          SizedBox(
                            height: 90,
                            child: NetImage(
                              logo,
                              fit: BoxFit.contain,
                              fallback: title,
                            ),
                          ),
                        if (details != null && details.genres.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              details.genres.take(3).join('  •  '),
                              style: const TextStyle(
                                color: Palette.text,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                style: lightButton,
                                onPressed: () => playItem(context, ref, item),
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: Text(context.tr('Play', 'Lecture')),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                style: greyButton,
                                onPressed: () {
                                  library.setMyList(profile.id, item, !listed);
                                  ref.read(revisionProvider.notifier).bump();
                                },
                                icon: Icon(listed ? Icons.check : Icons.add),
                                label: Text(context.tr('My List', 'Ma liste')),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WideHero extends ConsumerWidget {
  const _WideHero({
    required this.item,
    required this.image,
    required this.poster,
    required this.title,
    required this.facts,
    required this.plot,
    required this.listed,
    required this.onList,
  });

  final CatalogItem item;
  final String? image;
  final String? poster;
  final Widget title;
  final List<String> facts;
  final String? plot;
  final bool listed;
  final VoidCallback onList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final percent = ref.watch(insightProvider(item.key)).value?.percent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: GestureDetector(
        onTap: () => openDetails(context, item),
        child: Container(
          height:
              (MediaQuery.sizeOf(context).height * 0.5).clamp(340, 460) *
              (context.largeText ? 1.2 : 1),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Palette.panel,
            borderRadius: BorderRadius.circular(10),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0x40FFFFFF)),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (image != null)
                NetImage(
                  image,
                  cacheWidth: 1280,
                  alignment: Alignment.topCenter,
                  fallback: const ColoredBox(color: Palette.panel),
                )
              else
                Align(
                  alignment: Alignment.centerRight,
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: NetImage(
                      poster,
                      cacheWidth: 780,
                      fallback: const ColoredBox(color: Palette.panel),
                    ),
                  ),
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xD9000000), Color(0x00000000)],
                    stops: [0, 0.85],
                  ),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xD9000000)],
                    stops: [0.35, 1],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: context.largeText ? 600 : 440,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        KindLabel(item.kind),
                        const SizedBox(height: 8),
                        title,
                        const SizedBox(height: 10),
                        Text.rich(
                          TextSpan(
                            children: [
                              if (percent != null && percent >= 50)
                                TextSpan(
                                  text: '${context.matchLabel(percent)}   ',
                                  style: const TextStyle(
                                    color: Palette.match,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              TextSpan(text: facts.join('  •  ')),
                            ],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14),
                        ),
                        if (plot != null && !context.largeText) ...[
                          const SizedBox(height: 8),
                          Text(
                            plot!,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Palette.soft,
                              fontSize: 14,
                              height: 1.4,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilledButton.icon(
                              autofocus: PlatformBridge.isTv,
                              style: lightButton,
                              onPressed: () => playItem(context, ref, item),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: Text(context.tr('Play', 'Lecture')),
                            ),
                            const SizedBox(width: 10),
                            FilledButton.icon(
                              style: greyButton,
                              onPressed: onList,
                              icon: Icon(listed ? Icons.check : Icons.add),
                              label: Text(context.tr('My List', 'Ma liste')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GenreRow extends ConsumerWidget {
  const _GenreRow({
    required this.rowKey,
    required this.title,
    required this.onMore,
  });

  final RowKey rowKey;
  final String title;
  final void Function(String title, List<CatalogItem> items) onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(discoveryProvider(rowKey)).value;
    return items == null || items.length < 3
        ? const SizedBox(height: 1)
        : PosterRow(
            title: title,
            items: items,
            onMore: () => onMore(title, items),
          );
  }
}

class _CategoryRow extends ConsumerWidget {
  const _CategoryRow({
    required this.category,
    required this.title,
    required this.onMore,
  });

  final Category category;
  final String title;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(sourceProvider)!;
    final items = ref
        .watch(libraryProvider)
        .titles(
          source.id,
          category.kind,
          filter: TitleFilter(categoryId: category.id),
          limit: 20,
        );
    return items.isEmpty
        ? const SizedBox(height: 1)
        : PosterRow(title: title, items: items, onMore: onMore);
  }
}

class LiveNowRow extends ConsumerWidget {
  const LiveNowRow({required this.channels, required this.onMore, super.key});

  final List<CatalogItem> channels;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(context.tr('Live now', 'En direct'), onMore: onMore),
        SizedBox(
          height: 46 + 72 * context.textGrowth,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: channels.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final c = channels[i];
              final now = library.nowPlaying(c.sourceId, c);
              return Material(
                color: Palette.panel,
                borderRadius: BorderRadius.circular(4),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => playChannel(context, ref, c, channels: channels),
                  child: Container(
                    width: 190 * context.textGrowth.clamp(1, 1.5),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ChannelLogo(c, size: 34),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                c.cleanTitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          now?.title ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Palette.muted,
                          ),
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: now?.progressAt(DateTime.now()) ?? 0,
                          minHeight: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class ProfileGate extends ConsumerWidget {
  const ProfileGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(profileProvider) == null
      ? const ProfilesScreen()
      : ref.watch(sourceProvider) == null
      ? const ProfileSourceScreen()
      : child;
}
