import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/adaptive.dart';
import '../core/state.dart';
import '../core/suggestions.dart';
import '../core/ui.dart';
import '../data/tmdb/tmdb_api.dart';
import 'actions.dart';
import 'rating.dart';

class SimilarGrid extends StatelessWidget {
  const SimilarGrid(this.items, {super.key});

  final List<Suggested> items;

  @override
  Widget build(BuildContext context) => items.isEmpty
      ? SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              context.tr(
                'Similar titles appear here once your playlist is analysed.',
                'Les titres similaires apparaîtront ici une fois votre playlist analysée.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Palette.muted),
            ),
          ),
        )
      : SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 260 * context.textGrowth,
              mainAxisExtent: 292 * context.textGrowth,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) => SimilarCard(items[i]),
          ),
        );
}

class SimilarCard extends ConsumerWidget {
  const SimilarCard(this.suggested, {super.key});

  final Suggested suggested;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref
      ..watch(revisionProvider)
      ..watch(metadataRevisionProvider);
    final item = suggested.item;
    final library = ref.watch(libraryProvider);
    final profile = ref.watch(profileProvider)!;
    final data = library.metadata(item);
    final tmdb = ref.watch(artworkProvider(item.key)).value;
    final listed = library.inMyList(profile.id, item);
    final backdrop =
        tmdbImage(tmdb?.title.backdrop, 'w780') ??
        data?.backdrop?.replaceFirst('/w1280/', '/w780/');
    final percent = suggested.match.percent;
    final note =
        context.reason(suggested.match.reason) ??
        context.genres(data, tmdb).take(3).join(', ');
    return Semantics(
      button: true,
      label: item.cleanTitle,
      child: Material(
        color: const Color(0xFF2F2F2F),
        borderRadius: BorderRadius.circular(4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openDetails(context, item),
          onLongPress: () => showItemSheet(context, ref, item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 108 * context.textGrowth,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NetImage(
                      backdrop ?? item.image,
                      cacheWidth: 560,
                      alignment: backdrop == null
                          ? const Alignment(0, -0.4)
                          : Alignment.center,
                      fallback: NetImage(
                        item.image,
                        cacheWidth: 560,
                        alignment: const Alignment(0, -0.4),
                        fallback: const ColoredBox(color: Palette.raised),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x80171717),
                            Color(0x00171717),
                            Color(0xD9171717),
                          ],
                          stops: [0, 0.4, 1],
                        ),
                      ),
                    ),
                    if (data?.minutes case final minutes?)
                      Positioned(
                        top: 6,
                        right: 8,
                        child: Text(
                          formatMinutes(minutes),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 6,
                      child: Text(
                        tmdb?.title.title ?? item.cleanTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 2, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        children: [
                          if (percent != null && percent >= 50)
                            Text(
                              '$percent${context.tr('', ' ')}%',
                              style: const TextStyle(
                                color: Palette.match,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          if (item.year != null)
                            Text(
                              '${item.year}',
                              style: const TextStyle(
                                color: Palette.muted,
                                fontSize: 14,
                              ),
                            ),
                        ],
                      ),
                    ),
                    CircleButton(
                      size: 34,
                      icon: listed ? Icons.check : Icons.add,
                      tooltip: listed
                          ? context.tr(
                              'Remove from My List',
                              'Retirer de Ma liste',
                            )
                          : context.tr('Add to My List', 'Ajouter à Ma liste'),
                      onTap: () {
                        library.setMyList(profile.id, item, !listed);
                        ref.read(revisionProvider.notifier).bump();
                      },
                    ),
                  ],
                ),
              ),
              if (note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                  child: Text(
                    tmdb?.title.overview ?? data?.plot ?? '',
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Palette.soft,
                      fontSize: 13,
                      height: 1.35,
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
