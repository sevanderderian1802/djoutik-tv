import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/adaptive.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../data/library.dart';
import '../domain/models.dart';
import 'actions.dart';

class PosterRow extends ConsumerWidget {
  const PosterRow({
    required this.title,
    required this.items,
    this.onMore,
    super.key,
  });

  final String title;
  final List<CatalogItem> items;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionTitle(title, onMore: onMore),
      SizedBox(
        height: context.wide ? 204 : 168,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, i) => Poster(
            items[i],
            onTap: () => openDetails(context, items[i]),
            onLongPress: () => showItemSheet(context, ref, items[i]),
          ),
        ),
      ),
    ],
  );
}

class TopTenRow extends ConsumerWidget {
  const TopTenRow({
    required this.title,
    required this.items,
    this.onMore,
    super.key,
  });

  final String title;
  final List<CatalogItem> items;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionTitle(title, onMore: onMore),
      SizedBox(
        height: 168,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, i) => SizedBox(
            width: i == 9 ? 236 : 182,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 4,
                  bottom: -16,
                  child: ExcludeSemantics(child: _Rank(i + 1)),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Poster(
                    items[i],
                    onTap: () => openDetails(context, items[i]),
                    onLongPress: () => showItemSheet(context, ref, items[i]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class _Rank extends StatelessWidget {
  const _Rank(this.number);

  final int number;

  @override
  Widget build(BuildContext context) {
    TextStyle style(Paint paint) => TextStyle(
      fontFamily: 'HankenGrotesk',
      fontSize: 158,
      height: 1,
      fontWeight: FontWeight.w800,
      letterSpacing: -14,
      foreground: paint,
    );
    return Stack(
      children: [
        Text(
          '$number',
          textScaler: TextScaler.noScaling,
          style: style(
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5
              ..strokeJoin = StrokeJoin.round
              ..color = Palette.border,
          ),
        ),
        Text(
          '$number',
          textScaler: TextScaler.noScaling,
          style: style(Paint()..color = Palette.ink),
        ),
      ],
    );
  }
}

class ContinueRow extends ConsumerWidget {
  const ContinueRow({required this.title, required this.entries, super.key});

  final String title;
  final List<ContinueEntry> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionTitle(title),
      SizedBox(
        height: (context.wide ? 226 : 190) + 16 * context.textGrowth,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          scrollDirection: Axis.horizontal,
          itemCount: entries.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final e = entries[i];
            return SizedBox(
              width: context.wide ? 136 : 112,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Poster(
                        e.item,
                        onTap: () => playItem(context, ref, e.item),
                        onLongPress: () =>
                            showItemSheet(context, ref, e.item, history: true),
                      ),
                      const IgnorePointer(
                        child: Icon(
                          Icons.play_circle_fill,
                          size: 42,
                          color: Color(0xDDFFFFFF),
                          shadows: [Shadow(blurRadius: 12)],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: e.progress.finished ? 0 : e.progress.fraction,
                    minHeight: 3,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    e.progress.season == null
                        ? e.item.cleanTitle
                        : '${episodeLabel(context, e.progress.season!, e.progress.episode!)} · ${e.item.cleanTitle}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Palette.muted),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ],
  );
}

class PosterGrid extends ConsumerWidget {
  const PosterGrid({
    required this.items,
    this.controller,
    this.padding = const EdgeInsets.all(16),
    super.key,
  });

  final List<CatalogItem> items;
  final ScrollController? controller;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GridView.builder(
    controller: controller,
    padding: padding,
    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: context.wide ? 168 : 136,
      childAspectRatio: 2 / 3,
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
    ),
    itemCount: items.length,
    itemBuilder: (context, i) => Poster(
      items[i],
      onTap: () => openDetails(context, items[i]),
      onLongPress: () => showItemSheet(context, ref, items[i]),
    ),
  );
}

class CategoryGroup {
  const CategoryGroup(this.name, this.ids);

  final String name;
  final List<String> ids;
}

class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({
    required this.kind,
    this.initialCategory,
    this.initialSort = TitleSort.playlist,
    super.key,
  });

  final MediaKind kind;
  final String? initialCategory;
  final TitleSort initialSort;

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  static const _page = 90;
  final _scroll = ScrollController();
  late String? _category = widget.initialCategory;
  late TitleSort _sort = widget.initialSort;
  List<CatalogItem> _items = const [];
  bool _end = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_end && _scroll.position.extentAfter < 1200) _more();
    });
    _items = _load(0);
    _end = _items.length < _page;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<CatalogItem> _load(int offset) {
    final source = ref.read(sourceProvider);
    if (source == null) return const [];
    return ref
        .read(libraryProvider)
        .titles(
          source.id,
          widget.kind,
          filter: TitleFilter(categoryId: _category, sort: _sort),
          limit: _page,
          offset: offset,
        );
  }

  void _more() {
    final next = _load(_items.length);
    setState(() {
      _items = [..._items, ...next];
      _end = next.length < _page;
    });
  }

  void _reset() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _items = _load(0);
      _end = _items.length < _page;
    });
  }

  @override
  Widget build(BuildContext context) {
    final source = ref.watch(sourceProvider);
    final categories = source == null
        ? const <Category>[]
        : ref.watch(libraryProvider).categories(source.id, widget.kind);
    final chosen = categories.where((c) => c.id == _category).firstOrNull;
    final name = chosen == null ? null : context.categoryName(chosen);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.kind == MediaKind.movie
              ? context.tr('Movies', 'Films')
              : context.tr('TV shows', 'Séries'),
        ),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ActionChip(
                  avatar: const Icon(Icons.folder_outlined, size: 18),
                  label: Text(
                    name ??
                        context.tr('All categories', 'Toutes les catégories'),
                  ),
                  onPressed: () => _chooseCategory(categories),
                ),
                const SizedBox(width: 8),
                for (final (sort, label) in [
                  (
                    TitleSort.playlist,
                    context.tr('Provider order', 'Ordre du fournisseur'),
                  ),
                  (TitleSort.recent, context.tr('Newest', 'Nouveautés')),
                  (TitleSort.title, 'A–Z'),
                  (TitleSort.year, context.tr('Year', 'Année')),
                  (TitleSort.rating, context.tr('Rating', 'Note')),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _sort == sort,
                      onSelected: (_) {
                        _sort = sort;
                        _reset();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _items.isEmpty
                ? EmptyState(
                    icon: Icons.movie_filter_outlined,
                    title: context.tr('Nothing here', 'Rien ici'),
                  )
                : PosterGrid(items: _items, controller: _scroll),
          ),
        ],
      ),
    );
  }

  Future<void> _chooseCategory(List<Category> categories) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      builder: (context) => ListView.builder(
        itemCount: categories.length + 1,
        itemBuilder: (context, i) => i == 0
            ? ListTile(
                title: Text(
                  context.tr('All categories', 'Toutes les catégories'),
                ),
                onTap: () => Navigator.pop(context, ''),
              )
            : ListTile(
                title: Text(context.categoryName(categories[i - 1])),
                selected: categories[i - 1].id == _category,
                onTap: () => Navigator.pop(context, categories[i - 1].id),
              ),
      ),
    );
    if (chosen == null) return;
    _category = chosen.isEmpty ? null : chosen;
    _reset();
  }
}

class GridScreen extends StatelessWidget {
  const GridScreen({required this.title, required this.items, super.key});

  final String title;
  final List<CatalogItem> items;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: PosterGrid(items: items),
  );
}
