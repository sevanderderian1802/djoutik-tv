import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/adaptive.dart';
import '../core/settings.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../data/library.dart';
import '../data/net/http_gateway.dart';
import '../domain/models.dart';
import 'actions.dart';

const _favorites = '*favorites';

class LiveScreen extends ConsumerStatefulWidget {
  const LiveScreen({super.key});

  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> {
  String? _category;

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
    final mode = ref.watch(settingsProvider.select((s) => s.guideMode));
    final guide = ref.watch(settingsProvider.select((s) => s.guideEnabled));
    final categories = library.categories(source.id, MediaKind.channel);
    final favorites = library.favorites(source.id, profile.id);
    final selected =
        _category ??
        (favorites.isNotEmpty ? _favorites : categories.firstOrNull?.id);
    final channels = selected == _favorites
        ? favorites
        : library.titles(
            source.id,
            MediaKind.channel,
            filter: TitleFilter(categoryId: selected),
            limit: 3000,
          );
    final list = channels.isEmpty
        ? EmptyState(
            icon: Icons.star_outline,
            title: selected == _favorites
                ? context.tr(
                    'No favorite channels yet',
                    'Aucune chaîne favorite',
                  )
                : context.tr('No channels here', 'Aucune chaîne ici'),
            body: selected == _favorites
                ? context.tr(
                    'Select the star next to a channel to find it here.',
                    'Choisissez l’étoile à côté d’une chaîne pour la retrouver ici.',
                  )
                : null,
          )
        : switch (guide ? mode : GuideMode.channels) {
            GuideMode.channels => _ChannelList(channels: channels),
            GuideMode.grid => _GuideGrid(channels: channels),
            GuideMode.columns => _GuideColumns(channels: channels),
          };
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Live TV', 'TV en direct')),
        actions: [
          if (selected == _favorites && favorites.length > 1)
            IconButton(
              tooltip: context.tr(
                'Reorder favorites',
                'Réorganiser les favoris',
              ),
              onPressed: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(builder: (_) => const _ReorderScreen()),
              ),
              icon: const Icon(Icons.swap_vert),
            ),
          if (guide)
            PopupMenuButton<GuideMode>(
              tooltip: context.tr('Display', 'Affichage'),
              initialValue: mode,
              onSelected: (v) => ref
                  .read(settingsProvider.notifier)
                  .update((s) => s.copyWith(guideMode: v)),
              icon: Icon(switch (mode) {
                GuideMode.channels => Icons.view_list,
                GuideMode.grid => Icons.calendar_view_week,
                GuideMode.columns => Icons.view_column_outlined,
              }),
              itemBuilder: (context) => [
                for (final (v, label) in [
                  (GuideMode.channels, context.tr('Channels', 'Chaînes')),
                  (GuideMode.grid, context.tr('Guide: grid', 'Guide : grille')),
                  (
                    GuideMode.columns,
                    context.tr('Guide: columns', 'Guide : colonnes'),
                  ),
                ])
                  PopupMenuItem(value: v, child: Text(label)),
              ],
            ),
        ],
        bottom: context.wide
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(52),
                child: SizedBox(
                  height: 52,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: categories.length + 1,
                    itemBuilder: (context, i) {
                      final id = i == 0 ? _favorites : categories[i - 1].id;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            i == 0
                                ? context.tr('Favorites', 'Favoris')
                                : categories[i - 1].name,
                          ),
                          selected: selected == id,
                          onSelected: (_) => setState(() => _category = id),
                        ),
                      );
                    },
                  ),
                ),
              ),
      ),
      body: context.wide
          ? Row(
              children: [
                SizedBox(
                  width: 208 * math.min(context.textGrowth, 1.25),
                  child: _CategoryPane(
                    entries: [
                      (_favorites, context.tr('Favorites', 'Favoris')),
                      for (final c in categories) (c.id, c.name),
                    ],
                    selected: selected,
                    onSelected: (id) => setState(() => _category = id),
                  ),
                ),
                Expanded(child: list),
              ],
            )
          : list,
    );
  }
}

class _CategoryPane extends StatelessWidget {
  const _CategoryPane({
    required this.entries,
    required this.selected,
    required this.onSelected,
  });

  final List<(String, String)> entries;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0x66000000),
    child: ListView.builder(
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final (id, name) = entries[i];
        final on = id == selected;
        return Semantics(
          button: true,
          selected: on,
          child: InkWell(
            onTap: () => onSelected(id),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.fromLTRB(13, 8, 10, 8),
              decoration: BoxDecoration(
                color: on ? Palette.raised : null,
                border: Border(
                  left: BorderSide(
                    width: 3,
                    color: on ? Palette.accent : Colors.transparent,
                  ),
                ),
              ),
              child: Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.2,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  color: on ? Palette.text : Palette.muted,
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _ChannelList extends ConsumerWidget {
  const _ChannelList({required this.channels});

  final List<CatalogItem> channels;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final profile = ref.watch(profileProvider)!;
    final now = DateTime.now();
    return ListView.builder(
      itemExtent: 36 + 44 * context.textGrowth,
      itemCount: channels.length,
      itemBuilder: (context, i) {
        final c = channels[i];
        final programme = library.nowPlaying(c.sourceId, c);
        final favorite = library.isFavorite(profile.id, c.groupId);
        return InkWell(
          onTap: () => playChannel(context, ref, c, channels: channels),
          onLongPress: () => showChannelSheet(context, ref, c),
          child: Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Row(
              children: [
                ChannelLogo(c),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.cleanTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      if (programme != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          programme.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Palette.muted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: programme.progressAt(now),
                          minHeight: 2,
                        ),
                      ],
                    ],
                  ),
                ),
                if (c.hasArchive)
                  IconButton(
                    tooltip: context.tr('Replays', 'Replays'),
                    onPressed: () => openReplays(context, c),
                    icon: const Icon(Icons.history, color: Palette.muted),
                  ),
                IconButton(
                  tooltip: favorite
                      ? context.tr('Remove favorite', 'Retirer des favoris')
                      : context.tr('Add favorite', 'Ajouter aux favoris'),
                  onPressed: () {
                    library.setFavorite(profile.id, c.groupId, !favorite);
                    ref.read(revisionProvider.notifier).bump();
                  },
                  icon: Icon(
                    favorite ? Icons.star : Icons.star_outline,
                    color: favorite ? Palette.accent : Palette.muted,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

void openReplays(BuildContext context, CatalogItem channel) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(builder: (_) => ReplayScreen(channel: channel)));

void showChannelSheet(BuildContext context, WidgetRef ref, CatalogItem c) {
  final library = ref.read(libraryProvider);
  final profile = ref.read(profileProvider)!;
  final versions = library.versions(c.sourceId, c.kind, c.groupId);
  final current = preferredVersion(ref, c).id;
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: ChannelLogo(c, size: 38),
            title: Text(
              c.cleanTitle,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          if (versions.length > 1)
            for (final v in versions)
              ListTile(
                leading: Icon(
                  Icons.check,
                  color: v.id == current ? Palette.text : Colors.transparent,
                ),
                title: Text(v.versionLabel),
                subtitle: Text(v.title),
                onTap: () {
                  library.chooseVersion(profile.id, v);
                  Navigator.pop(sheet);
                  playChannel(context, ref, c);
                },
              ),
          if (c.hasArchive)
            ListTile(
              leading: const Icon(Icons.history),
              title: Text(context.tr('See replays', 'Voir les replays')),
              onTap: () {
                Navigator.pop(sheet);
                openReplays(context, c);
              },
            ),
        ],
      ),
    ),
  );
}

void _showProgramme(
  BuildContext context,
  WidgetRef ref,
  CatalogItem channel,
  Programme p,
  List<CatalogItem> channels,
) {
  final now = DateTime.now();
  final live = p.isLiveAt(now);
  final past = p.stop.isBefore(now);
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              '${channel.cleanTitle} · ${clock(p.start)}–${clock(p.stop)}',
              style: const TextStyle(color: Palette.muted),
            ),
            if (p.description?.isNotEmpty == true) ...[
              const SizedBox(height: 12),
              Text(
                p.description!,
                maxLines: 8,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 16),
            if (live)
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheet);
                  playChannel(context, ref, channel, channels: channels);
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(context.tr('Watch live', 'Regarder en direct')),
              ),
            if ((live || past) && channel.hasArchive)
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(sheet);
                  playReplay(context, ref, channel, p);
                },
                icon: const Icon(Icons.replay),
                label: Text(
                  context.tr(
                    'Watch from the start',
                    'Regarder depuis le début',
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _GuideGrid extends ConsumerStatefulWidget {
  const _GuideGrid({required this.channels});

  final List<CatalogItem> channels;

  @override
  ConsumerState<_GuideGrid> createState() => _GuideGridState();
}

class _GuideGridState extends ConsumerState<_GuideGrid> {
  static const _minute = 4.2;
  static const _logo = 78.0;
  static const _span = Duration(hours: 30);
  late final DateTime _from;
  late final ScrollController _time;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _from = DateTime(now.year, now.month, now.day, now.hour - 6);
    _time = ScrollController(
      initialScrollOffset: (now.difference(_from).inMinutes - 25) * _minute,
    );
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final to = _from.add(_span);
    final now = DateTime.now();
    final width = _span.inMinutes * _minute;
    double x(DateTime t) =>
        t.difference(_from).inSeconds.clamp(0, _span.inSeconds) / 60 * _minute;
    return SingleChildScrollView(
      controller: _time,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: width + _logo,
        child: Column(
          children: [
            SizedBox(
              height: 14 + 16 * context.textGrowth,
              child: Stack(
                children: [
                  for (var h = 0; h < _span.inHours * 2; h++)
                    Positioned(
                      left: _logo + h * 30 * _minute,
                      top: 6,
                      child: Text(
                        clock(_from.add(Duration(minutes: h * 30))),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Palette.muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemExtent: 22 + 42 * context.textGrowth,
                itemCount: widget.channels.length,
                itemBuilder: (context, i) {
                  final c = widget.channels[i];
                  final programmes = c.epgChannelId == null
                      ? const <Programme>[]
                      : library.programmes(
                          c.sourceId,
                          c.epgChannelId!,
                          _from,
                          to,
                        );
                  return Stack(
                    children: [
                      for (final p in programmes)
                        Positioned(
                          left: _logo + x(p.start) + 2,
                          width: (x(p.stop) - x(p.start) - 4).clamp(
                            2,
                            double.infinity,
                          ),
                          top: 3,
                          bottom: 3,
                          child: Material(
                            color: p.isLiveAt(now)
                                ? Palette.raised
                                : Palette.panel,
                            borderRadius: BorderRadius.circular(4),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _showProgramme(
                                context,
                                ref,
                                c,
                                p,
                                widget.channels,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                child: Text(
                                  p.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: _logo + x(now),
                        top: 0,
                        bottom: 0,
                        width: 2,
                        child: const IgnorePointer(
                          child: ColoredBox(color: Palette.live),
                        ),
                      ),
                      AnimatedBuilder(
                        animation: _time,
                        builder: (context, child) => Positioned(
                          left: _time.hasClients
                              ? _time.offset.clamp(0, width)
                              : _time.initialScrollOffset,
                          top: 0,
                          bottom: 0,
                          width: _logo,
                          child: child!,
                        ),
                        child: GestureDetector(
                          onTap: () => playChannel(
                            context,
                            ref,
                            c,
                            channels: widget.channels,
                          ),
                          child: Container(
                            color: Palette.ink,
                            alignment: Alignment.center,
                            child: ChannelLogo(c, size: 48),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuideColumns extends ConsumerWidget {
  const _GuideColumns({required this.channels});

  final List<CatalogItem> channels;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final now = DateTime.now();
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemExtent: 220 * math.min(context.textGrowth, 1.5),
      itemCount: channels.length,
      itemBuilder: (context, i) {
        final c = channels[i];
        final programmes = c.epgChannelId == null
            ? const <Programme>[]
            : library.programmes(
                c.sourceId,
                c.epgChannelId!,
                now,
                now.add(const Duration(hours: 24)),
              );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () => playChannel(context, ref, c, channels: channels),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      ChannelLogo(c, size: 36),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          c.cleanTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: programmes.length,
                  itemBuilder: (context, j) {
                    final p = programmes[j];
                    return Card(
                      color: p.isLiveAt(now) ? Palette.raised : Palette.panel,
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        dense: true,
                        title: Text(
                          p.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text('${clock(p.start)}–${clock(p.stop)}'),
                        onTap: () =>
                            _showProgramme(context, ref, c, p, channels),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

final _replaysProvider = FutureProvider.autoDispose
    .family<List<Programme>, ({String streamId, String? epgId})>((
      ref,
      key,
    ) async {
      final source = ref.watch(sourceProvider)!;
      final now = DateTime.now();
      final local = key.epgId == null
          ? const <Programme>[]
          : ref
                .watch(libraryProvider)
                .programmes(
                  source.id,
                  key.epgId!,
                  now.subtract(const Duration(days: 7)),
                  now,
                );
      try {
        final remote = await ref
            .watch(xtreamProvider)!
            .channelGuide(key.streamId);
        final replayable = remote
            .where((p) => p.hasArchive && p.start.isBefore(now))
            .toList();
        if (replayable.isNotEmpty) return replayable.reversed.toList();
      } on SourceException {
        if (local.isEmpty) rethrow;
      }
      return local.reversed.toList();
    });

class ReplayScreen extends ConsumerWidget {
  const ReplayScreen({required this.channel, super.key});

  final CatalogItem channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final archive =
        ref
            .read(libraryProvider)
            .versions(channel.sourceId, channel.kind, channel.groupId)
            .where((v) => v.hasArchive)
            .firstOrNull ??
        channel;
    final state = ref.watch(
      _replaysProvider((streamId: archive.id, epgId: archive.epgChannelId)),
    );
    return Scaffold(
      appBar: AppBar(title: Text(channel.cleanTitle)),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          icon: Icons.cloud_off,
          title: context.tr('Replays unavailable', 'Replays indisponibles'),
          body: e is SourceException ? context.failure(e) : null,
        ),
        data: (list) => list.isEmpty
            ? EmptyState(
                icon: Icons.history,
                title: context.tr('No replays', 'Aucun replay'),
              )
            : ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final p = list[i];
                  final header = i == 0 || list[i - 1].start.day != p.start.day;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (header)
                        SectionTitle(
                          MaterialLocalizations.of(
                            context,
                          ).formatFullDate(p.start),
                        ),
                      ListTile(
                        leading: Text(
                          clock(p.start),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        title: Text(p.title),
                        subtitle: p.description?.isNotEmpty == true
                            ? Text(
                                p.description!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              )
                            : null,
                        trailing: const Icon(Icons.play_circle_outline),
                        onTap: () => playReplay(context, ref, archive, p),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

class _ReorderScreen extends ConsumerStatefulWidget {
  const _ReorderScreen();

  @override
  ConsumerState<_ReorderScreen> createState() => _ReorderScreenState();
}

class _ReorderScreenState extends ConsumerState<_ReorderScreen> {
  late final List<CatalogItem> _channels = ref
      .read(libraryProvider)
      .favorites(ref.read(sourceProvider)!.id, ref.read(profileProvider)!.id)
      .toList();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('Reorder favorites', 'Réorganiser les favoris')),
    ),
    body: ReorderableListView.builder(
      itemCount: _channels.length,
      onReorderItem: (from, to) {
        setState(() => _channels.insert(to, _channels.removeAt(from)));
        ref.read(libraryProvider).orderFavorites(
          ref.read(profileProvider)!.id,
          [for (final c in _channels) c.groupId],
        );
        ref.read(revisionProvider.notifier).bump();
      },
      itemBuilder: (context, i) => ListTile(
        key: ValueKey(_channels[i].groupId),
        leading: ChannelLogo(_channels[i], size: 38),
        title: Text(_channels[i].cleanTitle),
        trailing: ReorderableDragStartListener(
          index: i,
          child: const Icon(Icons.drag_handle),
        ),
      ),
    ),
  );
}
