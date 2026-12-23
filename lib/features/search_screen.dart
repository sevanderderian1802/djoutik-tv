import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state.dart';
import '../core/ui.dart';
import '../data/library.dart';
import '../data/net/http_gateway.dart';
import '../data/tmdb/tmdb_api.dart';
import '../domain/models.dart';
import 'actions.dart';
import 'episode_image.dart';
import 'browse.dart';
import 'people.dart';
import 'home_screen.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  Timer? _remote;
  int _serial = 0;
  String _query = '';
  MediaKind? _kind;
  String? _quality;
  String? _language;
  int? _decade;
  List<CatalogItem> _titles = const [];
  List<CatalogItem> _extra = const [];
  List<TmdbPerson> _people = const [];
  List<ProgrammeHit> _programmes = const [];
  List<EpisodeHit> _episodes = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _remote?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 90), () => _run(value));
    setState(() {});
  }

  void _run(String value) {
    final source = ref.read(sourceProvider);
    final query = value.trim();
    final serial = ++_serial;
    _remote?.cancel();
    if (source == null || query.isEmpty) {
      setState(() {
        _query = '';
        _titles = _extra = const [];
        _people = const [];
        _programmes = const [];
        _episodes = const [];
      });
      return;
    }
    final library = ref.read(libraryProvider);
    setState(() {
      _query = query;
      _titles = [
        for (final h in library.search(source.id, query, limit: 120)) h.item,
      ];
      _programmes = library.searchProgrammes(source.id, query);
      _episodes = library.searchEpisodes(source.id, query);
    });
    final tmdb = ref.read(tmdbProvider);
    if (!tmdb.enabled || query.length < 2) return;
    _remote = Timer(const Duration(milliseconds: 280), () async {
      try {
        final result = await tmdb.search(query);
        if (!mounted || serial != _serial) return;
        setState(() {
          _extra = tmdb.inPlaylist(source.id, result.titles);
          _people = result.people.where((p) => p.photo != null).toList();
        });
      } on SourceException {
        return;
      }
    });
  }

  void _remember() {
    final profile = ref.read(profileProvider);
    if (profile != null && _query.length > 1) {
      ref.read(libraryProvider).addRecentSearch(profile.id, _query);
    }
  }

  bool _matches(CatalogItem item) {
    if (_kind != null && item.kind != _kind) return false;
    if (_decade != null &&
        (item.year == null || item.year! ~/ 10 * 10 != _decade)) {
      return false;
    }
    if (_quality == null && _language == null) return true;
    final versions = item.versionCount == 1
        ? [item]
        : ref
              .read(libraryProvider)
              .versions(item.sourceId, item.kind, item.groupId);
    return versions.any(
      (v) =>
          (_quality == null || v.tags.contains(_quality)) &&
          (_language == null ||
              v.language == _language ||
              v.tags.contains(_language)),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(catalogRevisionProvider);
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _text,
              focusNode: _focus,
              onChanged: _changed,
              onSubmitted: (_) => _remember(),
              textInputAction: TextInputAction.search,
              autocorrect: false,
              decoration: InputDecoration(
                hintText: context.tr(
                  'Movies, shows, channels, actors',
                  'Films, séries, chaînes, acteurs',
                ),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _text.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: context.tr('Clear', 'Effacer'),
                        onPressed: () {
                          _text.clear();
                          _changed('');
                          _focus.requestFocus();
                        },
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
          ),
          Expanded(child: _query.isEmpty ? _start() : _results()),
        ],
      ),
    );
  }

  Widget _start() {
    final profile = ref.watch(profileProvider);
    final library = ref.watch(libraryProvider);
    final recent = profile == null
        ? const <String>[]
        : library.recentSearches(profile.id);
    final trending = [
      ...?ref
          .watch(discoveryProvider((kind: MediaKind.movie, genre: null)))
          .value,
    ];
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        if (recent.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: SectionTitle(
                  context.tr('Recent searches', 'Recherches récentes'),
                ),
              ),
              TextButton(
                onPressed: () {
                  library.clearRecentSearches(profile!.id);
                  setState(() {});
                },
                child: Text(context.tr('Clear', 'Effacer')),
              ),
              const SizedBox(width: 8),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                for (final q in recent)
                  ActionChip(
                    label: Text(q),
                    onPressed: () {
                      _text.text = q;
                      _run(q);
                    },
                  ),
              ],
            ),
          ),
        ],
        if (trending.isNotEmpty)
          PosterRow(
            title: context.tr('Popular searches', 'Recherches populaires'),
            items: trending,
          ),
        if (recent.isEmpty && trending.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 80),
            child: EmptyState(
              icon: Icons.search,
              title: context.tr('Find anything', 'Trouvez tout'),
              body: context.tr(
                'Accents and small typing mistakes are fine.',
                'Les accents et petites fautes ne posent pas de problème.',
              ),
            ),
          ),
      ],
    );
  }

  Widget _results() {
    final seen = <String>{};
    final all = [
      ..._titles.take(6),
      ..._extra,
      ..._titles.skip(6),
    ].where((i) => seen.add(i.key) && _matches(i)).toList();
    List<CatalogItem> of(MediaKind k) => all.where((i) => i.kind == k).toList();
    final movies = of(MediaKind.movie);
    final series = of(MediaKind.series);
    final channels = of(MediaKind.channel);
    final top = all.firstOrNull;
    final plain =
        _kind == null &&
        _quality == null &&
        _language == null &&
        _decade == null;
    final empty =
        all.isEmpty &&
        (!plain ||
            (_people.isEmpty && _programmes.isEmpty && _episodes.isEmpty));
    return Column(
      children: [
        _filters(),
        Expanded(
          child: empty
              ? EmptyState(
                  icon: Icons.search_off,
                  title: context.tr(
                    'No result for “$_query”',
                    'Aucun résultat pour « $_query »',
                  ),
                  body: plain
                      ? context.tr(
                          'Your playlist does not seem to include it.',
                          'Votre playlist ne semble pas l’inclure.',
                        )
                      : context.tr(
                          'Try removing a filter.',
                          'Essayez de retirer un filtre.',
                        ),
                )
              : _kind == MediaKind.movie || _kind == MediaKind.series
              ? PosterGrid(items: all)
              : ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    if (top != null && top.kind != MediaKind.channel)
                      _TopResult(item: top, onOpen: _remember),
                    if (movies.isNotEmpty)
                      PosterRow(
                        title: context.tr('Movies', 'Films'),
                        items: movies,
                        onMore: () => setState(() => _kind = MediaKind.movie),
                      ),
                    if (series.isNotEmpty)
                      PosterRow(
                        title: context.tr('TV shows', 'Séries'),
                        items: series,
                        onMore: () => setState(() => _kind = MediaKind.series),
                      ),
                    if (channels.isNotEmpty) ...[
                      SectionTitle(context.tr('Channels', 'Chaînes')),
                      for (final c in channels.take(
                        _kind == MediaKind.channel ? 100 : 6,
                      ))
                        ListTile(
                          leading: ChannelLogo(c, size: 40),
                          title: Text(c.cleanTitle),
                          subtitle: Text(
                            ref
                                    .read(libraryProvider)
                                    .nowPlaying(c.sourceId, c)
                                    ?.title ??
                                '',
                            maxLines: 1,
                          ),
                          onTap: () {
                            _remember();
                            playChannel(context, ref, c, channels: channels);
                          },
                        ),
                    ],
                    if (plain && _people.isNotEmpty) ...[
                      SectionTitle(context.tr('People', 'Personnes')),
                      SizedBox(
                        height: 130,
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          scrollDirection: Axis.horizontal,
                          itemCount: _people.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (_, i) =>
                              PersonTile(CastMember.tmdb(_people[i])),
                        ),
                      ),
                    ],
                    if (plain && _programmes.isNotEmpty) ...[
                      SectionTitle(context.tr('On TV', 'À la télé')),
                      for (final p in _programmes)
                        ListTile(
                          leading: ChannelLogo(p.channel, size: 40),
                          title: Text(p.programme.title),
                          subtitle: Text(
                            '${p.channel.cleanTitle} · ${_when(p.programme.start)}',
                          ),
                          onTap: () => playChannel(context, ref, p.channel),
                        ),
                    ],
                    if (plain && _episodes.isNotEmpty) ...[
                      SectionTitle(context.tr('Episodes', 'Épisodes')),
                      for (final e in _episodes)
                        ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: SizedBox(
                              width: 96,
                              height: 54,
                              child: EpisodeImage(
                                series: e.series,
                                season: e.episode.season,
                                number: e.episode.number,
                                image: e.episode.image,
                              ),
                            ),
                          ),
                          title: Text(e.episode.title),
                          subtitle: Text(
                            '${e.series.cleanTitle} · ${episodeLabel(context, e.episode.season, e.episode.number)}',
                          ),
                          onTap: () => openDetails(context, e.series),
                        ),
                    ],
                    const SizedBox(height: 32),
                  ],
                ),
        ),
      ],
    );
  }

  String _when(DateTime t) {
    final now = DateTime.now();
    if (!t.isAfter(now)) return context.tr('Now', 'Maintenant');
    final day = DateTime(
      t.year,
      t.month,
      t.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
    return switch (day) {
      0 => clock(t),
      1 => '${context.tr('Tomorrow', 'Demain')} ${clock(t)}',
      _ => '${t.day}/${t.month} ${clock(t)}',
    };
  }

  Widget _filters() {
    Widget menu<T>(
      String label,
      T? value,
      Map<T, String> options,
      void Function(T?) set,
    ) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: value != null
          ? InputChip(
              label: Text(options[value]!),
              selected: true,
              onPressed: () => setState(() => set(null)),
              onDeleted: () => setState(() => set(null)),
              deleteIconColor: Palette.ink,
            )
          : PopupMenuButton<T>(
              tooltip: label,
              onSelected: (v) => setState(() => set(v)),
              itemBuilder: (_) => [
                for (final e in options.entries)
                  PopupMenuItem(value: e.key, child: Text(e.value)),
              ],
              child: Chip(
                label: Text(label),
                deleteIcon: const Icon(Icons.expand_more, size: 18),
                onDeleted: null,
              ),
            ),
    );
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final (k, label) in [
            (MediaKind.movie, context.tr('Movies', 'Films')),
            (MediaKind.series, context.tr('TV shows', 'Séries')),
            (MediaKind.channel, context.tr('Channels', 'Chaînes')),
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(label),
                selected: _kind == k,
                onSelected: (on) => setState(() => _kind = on ? k : null),
              ),
            ),
          menu(context.tr('Quality', 'Qualité'), _quality, const {
            '4K': '4K',
            'Full HD': 'Full HD',
            'HD': 'HD',
          }, (v) => _quality = v),
          menu(context.tr('Language', 'Langue'), _language, {
            'FR': context.tr('French', 'Français'),
            'VF': 'VF',
            'VOSTFR': 'VOSTFR',
            'MULTI': 'Multi',
            'EN': context.tr('English', 'Anglais'),
          }, (v) => _language = v),
          menu(context.tr('Years', 'Années'), _decade, {
            for (var y = DateTime.now().year ~/ 10 * 10; y >= 1950; y -= 10)
              y: context.tr('${y}s', 'Années $y'),
          }, (v) => _decade = v),
        ],
      ),
    );
  }
}

class _TopResult extends ConsumerWidget {
  const _TopResult({required this.item, required this.onOpen});

  final CatalogItem item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(artworkProvider(item.key)).value;
    return InkWell(
      onTap: () {
        onOpen();
        openDetails(context, item);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 150),
          child: Row(
            children: [
              IgnorePointer(child: SizedBox(height: 150, child: Poster(item))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.cleanTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        item.kind == MediaKind.movie
                            ? context.tr('Movie', 'Film')
                            : context.tr('TV show', 'Série'),
                        if (item.year != null) '${item.year}',
                        if (item.versionCount > 1)
                          context.tr(
                            '${item.versionCount} versions',
                            '${item.versionCount} versions',
                          ),
                        ...?details?.genres.take(1),
                      ].join(' · '),
                      style: const TextStyle(color: Palette.muted),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      style: lightButton.copyWith(
                        minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
                      ),
                      onPressed: () {
                        onOpen();
                        playItem(context, ref, item);
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(context.tr('Play', 'Lecture')),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
