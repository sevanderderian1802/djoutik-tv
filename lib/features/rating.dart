import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state.dart';
import '../core/ui.dart';
import '../domain/models.dart';

({IconData off, IconData on, String label}) ratingLook(
  BuildContext context,
  int value,
) => switch (value) {
  -1 => (
    off: Icons.thumb_down_outlined,
    on: Icons.thumb_down,
    label: context.tr('Not for me', 'Pas pour moi'),
  ),
  2 => (
    off: Icons.favorite_border,
    on: Icons.favorite,
    label: context.tr('Love this!', 'J’adore !'),
  ),
  _ => (
    off: Icons.thumb_up_outlined,
    on: Icons.thumb_up,
    label: context.tr('I like this', 'J’aime'),
  ),
};

class RatingChoices extends ConsumerWidget {
  const RatingChoices({required this.item, this.onRated, super.key});

  final CatalogItem item;
  final VoidCallback? onRated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(revisionProvider);
    final library = ref.watch(libraryProvider);
    final profile = ref.watch(profileProvider)!;
    final current = library.feedback(profile.id, item);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final value in const [-1, 1, 2])
          Builder(
            builder: (context) {
              final look = ratingLook(context, value);
              final chosen = current == value;
              return Semantics(
                button: true,
                selected: chosen,
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () {
                    library.setFeedback(
                      profile.id,
                      item,
                      chosen ? null : value,
                    );
                    ref.read(revisionProvider.notifier).bump();
                    onRated?.call();
                  },
                  child: SizedBox(
                    width: 104,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleButton(
                            icon: chosen ? look.on : look.off,
                            filled: chosen,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            look.label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: chosen ? Palette.text : Palette.muted,
                              fontWeight: chosen
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class CircleButton extends StatelessWidget {
  const CircleButton({
    required this.icon,
    this.onTap,
    this.filled = false,
    this.size = 48,
    this.tooltip,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final bool filled;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? Palette.text : const Color(0x992A2A2A),
        border: Border.all(
          color: filled ? Palette.text : const Color(0x80FFFFFF),
          width: 1.5,
        ),
      ),
      child: Icon(
        icon,
        size: size * 0.5,
        color: filled ? Palette.ink : Palette.text,
      ),
    );
    if (onTap == null) return circle;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: circle,
    );
  }
}

void showRatingSheet(BuildContext context, CatalogItem item) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.cleanTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                context.tr(
                  'Your answer improves your suggestions.',
                  'Votre avis améliore vos suggestions.',
                ),
                style: const TextStyle(color: Palette.muted),
              ),
              const SizedBox(height: 16),
              RatingChoices(item: item, onRated: () => Navigator.pop(sheet)),
            ],
          ),
        ),
      ),
    );
