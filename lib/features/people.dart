import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/adaptive.dart';
import '../core/state.dart';
import '../core/suggestions.dart';
import '../core/ui.dart';
import '../data/net/http_gateway.dart';
import '../data/tmdb/tmdb_api.dart';
import '../domain/models.dart';
import 'browse.dart';

class CastMember {
  const CastMember(this.name, {this.role, this.photo, this.tmdbId});

  CastMember.tmdb(TmdbPerson p)
    : this(
        p.name,
        role: p.role,
        photo: tmdbImage(p.photo, 'w185'),
        tmdbId: p.id,
      );

  final String name;
  final String? role;
  final String? photo;
  final int? tmdbId;
}

class CastRow extends ConsumerWidget {
  const CastRow(this.cast, {this.wrap = false, super.key});

  final List<CastMember> cast;
  final bool wrap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final missing = [
      for (final c in cast)
        if (c.photo == null) c.name,
    ];
    final photos = missing.isEmpty
        ? const <String, String>{}
        : ref.watch(photosProvider(missing.join('|'))).value ?? const {};
    Widget tile(CastMember c) => PersonTile(
      CastMember(
        c.name,
        role: c.role,
        photo: c.photo ?? photos[c.name],
        tmdbId: c.tmdbId,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(context.tr('Cast', 'Distribution')),
        if (wrap)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [for (final c in cast.take(6)) tile(c)],
            ),
          )
        else
          SizedBox(
            height: 96 + 48 * context.textGrowth,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: cast.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => tile(cast[i]),
            ),
          ),
      ],
    );
  }
}

class PersonFace extends StatelessWidget {
  const PersonFace(this.person, {this.size = 80, super.key});

  final CastMember person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final words = person.name.split(RegExp(r'\s+'));
    final initials = [
      words.first,
      if (words.length > 1) words.last,
    ].map((w) => w.characters.first.toUpperCase()).join();
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: NetImage(
          person.photo,
          cacheWidth: 240,
          alignment: Alignment.topCenter,
          fallback: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF4A4A4A), Palette.panel],
              ),
            ),
            child: Center(
              child: Text(
                initials,
                style: TextStyle(
                  fontSize: size * 0.3,
                  fontWeight: FontWeight.w700,
                  color: Palette.soft,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PersonTile extends StatelessWidget {
  const PersonTile(this.person, {super.key});

  final CastMember person;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(4),
    onTap: () => Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => PersonScreen(person: person)),
    ),
    child: SizedBox(
      width: 86 * math.min(context.textGrowth, 1.5),
      child: Column(
        children: [
          PersonFace(person),
          const SizedBox(height: 8),
          Text(
            person.name,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, height: 1.2),
          ),
          if (person.role != null)
            Text(
              person.role!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Palette.muted),
            ),
        ],
      ),
    ),
  );
}

final _personTitlesProvider = FutureProvider.autoDispose
    .family<List<CatalogItem>, ({String name, int? id})>((ref, person) async {
      final source = ref.watch(sourceProvider);
      if (source == null) return const [];
      final found = {
        for (final i
            in ref.watch(libraryProvider).withPerson(source.id, person.name))
          i.key: i,
      };
      final tmdb = ref.watch(tmdbProvider);
      if (person.id != null && tmdb.enabled) {
        try {
          for (final i in tmdb.inPlaylist(
            source.id,
            await tmdb.personCredits(person.id!),
          )) {
            found.putIfAbsent(i.key, () => i);
          }
        } on SourceException {
          return found.values.toList();
        }
      }
      return found.values.toList();
    });

class PersonScreen extends ConsumerWidget {
  const PersonScreen({required this.person, super.key});

  final CastMember person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref
        .watch(_personTitlesProvider((name: person.name, id: person.tmdbId)))
        .value;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            PersonFace(person, size: 36),
            const SizedBox(width: 12),
            Expanded(child: Text(person.name, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
          ? EmptyState(
              icon: Icons.movie_filter_outlined,
              title: context.tr(
                'Nothing else with ${person.name} yet',
                'Rien d’autre avec ${person.name} pour le moment',
              ),
            )
          : PosterGrid(items: items),
    );
  }
}
