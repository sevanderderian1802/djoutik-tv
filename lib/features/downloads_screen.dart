import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state.dart';
import '../core/ui.dart';
import '../data/downloads/download_manager.dart';
import '../data/episode_stills.dart';
import '../data/library.dart';
import 'actions.dart';
import 'episode_image.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(downloadsProvider);
    final used = all
        .where((d) => d.complete)
        .fold<int>(0, (sum, d) => sum + (d.size ?? 0));
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Downloads', 'Téléchargements')),
        actions: [
          if (used > 0)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text(
                  formatSize(used),
                  style: const TextStyle(color: Palette.muted),
                ),
              ),
            ),
        ],
      ),
      body: all.isEmpty
          ? EmptyState(
              icon: Icons.download_for_offline_outlined,
              title: context.tr('Nothing downloaded', 'Aucun téléchargement'),
              body: context.tr(
                'Choose Download on a movie or an episode to watch it later without internet.',
                'Choisissez Télécharger sur un film ou un épisode pour le regarder plus tard sans internet.',
              ),
            )
          : ListView.builder(
              itemCount: all.length,
              itemBuilder: (context, i) => _Tile(all[i]),
            ),
    );
  }
}

class _Tile extends ConsumerWidget {
  const _Tile(this.entry);

  final DownloadEntry entry;

  String _status(BuildContext context) => switch (entry.status) {
    'complete' => entry.size == null ? '' : formatSize(entry.size!),
    'running' =>
      '${(entry.progress * 100).round()} %${entry.size == null ? '' : ' · ${formatSize(entry.size!)}'}',
    'paused' => context.tr('Paused', 'En pause'),
    'failed' => context.tr(
      'Failed. Select to try again from its page.',
      'Échec. Relancez depuis sa fiche.',
    ),
    'missing' => context.tr(
      'The file is no longer on this device',
      'Le fichier n’est plus sur cet appareil',
    ),
    _ => context.tr('Waiting', 'En attente'),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final manager = ref.read(downloadsProvider.notifier);
    final source = ref.watch(sourceProvider);
    final season = entry.season;
    final number = entry.episode;
    final series = source == null || season == null || number == null
        ? null
        : ref
              .watch(libraryProvider)
              .title(source.id, entry.kind, entry.groupId);
    final active = const {'running', 'queued', 'paused'}.contains(entry.status);
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: series == null ? 44 : 96,
          height: series == null ? 64 : 54,
          child: series == null
              ? NetImage(
                  entry.image,
                  cacheWidth: 140,
                  fallback: const ColoredBox(
                    color: Palette.raised,
                    child: Icon(Icons.movie_outlined, size: 20),
                  ),
                )
              : EpisodeImage(
                  series: series,
                  season: season!,
                  number: number!,
                  image: ref.watch(
                    savedStillsProvider((
                      source: series.sourceId,
                      group: series.groupId,
                    )),
                  )[stillKey(season, number)],
                ),
        ),
      ),
      title: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if (entry.subtitle != null) entry.subtitle!,
              _status(context),
            ].where((s) => s.isNotEmpty).join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Palette.muted),
          ),
          if (active)
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 8),
              child: LinearProgressIndicator(value: entry.progress),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (entry.status == 'running')
            IconButton(
              tooltip: context.tr('Pause', 'Pause'),
              onPressed: () => manager.pause(entry.id),
              icon: const Icon(Icons.pause),
            ),
          if (entry.status == 'paused')
            IconButton(
              tooltip: context.tr('Resume', 'Reprendre'),
              onPressed: () => manager.resume(entry.id),
              icon: const Icon(Icons.play_arrow),
            ),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'delete'
                ? _delete(context, manager)
                : _export(context, manager),
            itemBuilder: (context) => [
              if (entry.complete && Platform.isAndroid)
                PopupMenuItem(
                  value: 'export',
                  child: Text(
                    context.tr(
                      'Copy to the phone’s Movies folder',
                      'Copier dans le dossier Films du téléphone',
                    ),
                  ),
                ),
              PopupMenuItem(
                value: 'delete',
                child: Text(
                  active
                      ? context.tr('Cancel', 'Annuler')
                      : context.tr('Delete', 'Supprimer'),
                ),
              ),
            ],
          ),
        ],
      ),
      onTap: entry.complete ? () => playDownload(context, ref, entry) : null,
    );
  }

  Future<void> _export(BuildContext context, DownloadManager manager) async {
    context.toast(context.tr('Copying…', 'Copie en cours…'));
    bool ok;
    try {
      ok = await manager.exportCopy(entry);
    } on FileSystemException {
      ok = false;
    }
    if (!context.mounted) return;
    context.toast(
      ok
          ? context.tr(
              'Copied to Movies/Djoutik TV',
              'Copié dans Movies/Djoutik TV',
            )
          : context.tr(
              'Copy failed. Check the free space on your phone.',
              'Échec de la copie. Vérifiez l’espace libre du téléphone.',
            ),
    );
  }

  Future<void> _delete(BuildContext context, DownloadManager manager) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          context.tr(
            'Delete “${entry.title}”?',
            'Supprimer « ${entry.title} » ?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Keep', 'Garder')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Delete', 'Supprimer')),
          ),
        ],
      ),
    );
    if (go == true) await manager.remove(entry.id);
  }
}
