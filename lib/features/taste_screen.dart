import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state.dart';
import '../core/suggestions.dart';
import '../core/ui.dart';
import '../domain/models.dart';

class TasteInvite extends StatelessWidget {
  const TasteInvite({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 22, 16, 4),
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5A060B), Palette.panel],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('What do you like?', 'Qu’aimez-vous regarder ?'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            context.tr(
              'Choose a few titles to get suggestions made for you.',
              'Choisissez quelques titres pour recevoir des suggestions faites pour vous.',
            ),
            style: const TextStyle(color: Palette.soft, height: 1.35),
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: lightButton,
            onPressed: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(builder: (_) => const TasteScreen()),
            ),
            child: Text(context.tr('Choose titles', 'Choisir des titres')),
          ),
        ],
      ),
    ),
  );
}

class TasteScreen extends ConsumerStatefulWidget {
  const TasteScreen({super.key});

  @override
  ConsumerState<TasteScreen> createState() => _TasteScreenState();
}

class _TasteScreenState extends ConsumerState<TasteScreen> {
  final _query = TextEditingController();
  final _chosen = <String, CatalogItem>{};

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _toggle(CatalogItem item) {
    final liked = _isLiked(item);
    ref
        .read(libraryProvider)
        .setFeedback(ref.read(profileProvider)!.id, item, liked ? null : 1);
    setState(() => liked ? _chosen.remove(item.key) : _chosen[item.key] = item);
  }

  bool _isLiked(CatalogItem item) =>
      (ref
              .read(libraryProvider)
              .feedback(ref.read(profileProvider)!.id, item) ??
          0) >
      0;

  @override
  Widget build(BuildContext context) {
    final starters = ref.watch(startersProvider).value;
    final source = ref.watch(sourceProvider);
    final query = _query.text.trim();
    final items = query.isEmpty || source == null
        ? starters
        : [
            for (final h
                in ref
                    .read(libraryProvider)
                    .search(source.id, query, limit: 60))
              if (h.item.kind != MediaKind.channel) h.item,
          ];
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (popped && _chosen.isNotEmpty) {
          ref.read(revisionProvider.notifier).bump();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(context.tr('Your tastes', 'Vos goûts'))),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Text(
                context.tr(
                  'Tap the movies and TV shows you like. Three is enough to start, more is better.',
                  'Choisissez les films et séries que vous aimez. Trois suffisent pour commencer, plus c’est mieux.',
                ),
                style: const TextStyle(color: Palette.muted, height: 1.35),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _query,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: context.tr('Find a title', 'Chercher un titre'),
                ),
              ),
            ),
            Expanded(
              child: items == null
                  ? const Center(child: CircularProgressIndicator())
                  : GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 136,
                            childAspectRatio: 2 / 3,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final liked = _isLiked(items[i]);
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            Poster(items[i], onTap: () => _toggle(items[i])),
                            if (liked)
                              IgnorePointer(
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: const Color(0x99000000),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: Palette.accent,
                                      width: 3,
                                    ),
                                  ),
                                  child: const Icon(Icons.thumb_up, size: 36),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.tr('Done', 'Terminé')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
