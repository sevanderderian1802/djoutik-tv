import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/settings.dart';
import '../core/state.dart';
import '../core/suggestions.dart';
import '../core/sync.dart';
import '../core/ui.dart';
import '../data/sync/sync_cipher.dart';
import '../data/net/http_gateway.dart';
import '../domain/models.dart';
import 'profiles_screen.dart';
import 'source_screen.dart';
import 'taste_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final sources = ref.watch(sourcesProvider);
    final profile = ref.watch(profileProvider);
    final refresh = ref.watch(refreshProvider);
    ref.watch(catalogRevisionProvider);
    void update(Settings Function(Settings) f) =>
        ref.read(settingsProvider.notifier).update(f);
    void open(Widget screen) => Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));

    Widget choice<T>(
      String title,
      T value,
      Map<T, String> options,
      void Function(T) set,
    ) => ListTile(
      title: Text(title),
      subtitle: Text(
        options[value] ?? '$value',
        style: const TextStyle(color: Palette.muted),
      ),
      trailing: const Icon(Icons.chevron_right, color: Palette.muted),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final e in options.entries)
                ListTile(
                  title: Text(e.value),
                  trailing: e.key == value
                      ? const Icon(Icons.check, color: Palette.text)
                      : null,
                  onTap: () {
                    set(e.key);
                    Navigator.pop(sheet);
                  },
                ),
            ],
          ),
        ),
      ),
    );

    final languages = {
      '': context.tr('Default of the video', 'Par défaut de la vidéo'),
      for (final code in const [
        'fr',
        'en',
        'hy',
        'es',
        'it',
        'de',
        'pt',
        'ru',
        'ar',
        'tr',
      ])
        code: context.languageName(code),
    };

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Settings', 'Réglages'))),
      body: ListView(
        children: [
          SectionTitle(
            context.tr(
              'Source for ${ref.watch(profileProvider)?.name ?? ''}',
              'Source de ${ref.watch(profileProvider)?.name ?? ''}',
            ),
          ),
          for (final source in sources.all)
            _SourceTile(
              source: source,
              active: source.id == ref.watch(sourceProvider)?.id,
              users: [
                for (final p in ref.watch(profilesProvider))
                  if (p.source == SyncCipher.sourceKey(source)) p.name,
              ],
              onEdit: () => open(SourceScreen(source: source)),
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: Text(context.tr('Add a playlist', 'Ajouter une playlist')),
            onTap: () => open(const SourceScreen()),
          ),
          ListTile(
            leading: refresh.busy
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            title: Text(context.tr('Refresh now', 'Actualiser maintenant')),
            subtitle: refresh.error == null
                ? null
                : Text(
                    context.failure(refresh.error!),
                    style: const TextStyle(color: Palette.error),
                  ),
            onTap: refresh.busy
                ? null
                : () => ref.read(refreshProvider.notifier).refresh(),
          ),
          if (ref.watch(syncRemoteProvider) != null) const _SyncTile(),
          const _SuggestionsTile(),
          choice(
            context.tr('Refresh automatically', 'Actualisation automatique'),
            s.refreshDays,
            {
              0: context.tr('Never', 'Jamais'),
              1: context.tr('Every day', 'Chaque jour'),
              3: context.tr('Every 3 days', 'Tous les 3 jours'),
              7: context.tr('Every week', 'Chaque semaine'),
            },
            (v) => update((s) => s.copyWith(refreshDays: v)),
          ),
          ListTile(
            title: Text(context.tr('Hidden categories', 'Catégories masquées')),
            trailing: const Icon(Icons.chevron_right, color: Palette.muted),
            onTap: () => open(const _CategoriesScreen()),
          ),
          SwitchListTile(
            title: Text(context.tr('TV guide', 'Guide TV')),
            value: s.guideEnabled,
            onChanged: (v) {
              update((s) => s.copyWith(guideEnabled: v));
              final source = ref.read(sourceProvider);
              if (v && source != null) {
                ref.read(refreshProvider.notifier).refreshGuide(source);
              }
            },
          ),
          SectionTitle(
            context.tr('Pictures and descriptions', 'Images et descriptions'),
          ),
          ListTile(
            title: Text(context.tr('TMDB key', 'Clé TMDB')),
            subtitle: Text(
              s.tmdbKey.isEmpty
                  ? context.tr(
                      'Optional: weekly Top 10, character names and more trailers',
                      'Facultatif : Top 10 de la semaine, rôles et plus de bandes-annonces',
                    )
                  : context.tr('Active', 'Active'),
              style: TextStyle(color: Palette.muted),
            ),
            trailing: const Icon(Icons.chevron_right, color: Palette.muted),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => const TmdbDialog(),
            ),
          ),
          SectionTitle(context.tr('Player', 'Lecteur')),
          choice(
            context.tr('Audio language', 'Langue audio'),
            s.audioLanguage,
            languages,
            (v) => update((s) => s.copyWith(audioLanguage: v)),
          ),
          SwitchListTile(
            title: Text(
              context.tr('Show subtitles', 'Afficher les sous-titres'),
            ),
            value: s.subtitlesOn,
            onChanged: (v) => update((s) => s.copyWith(subtitlesOn: v)),
          ),
          choice(
            context.tr('Subtitle language', 'Langue des sous-titres'),
            s.subtitleLanguage,
            languages,
            (v) => update((s) => s.copyWith(subtitleLanguage: v)),
          ),
          choice(
            context.tr('Subtitle size', 'Taille des sous-titres'),
            s.subtitleSize,
            {
              0.75: context.tr('Small', 'Petit'),
              1.0: context.tr('Normal', 'Normal'),
              1.4: context.tr('Large', 'Grand'),
            },
            (v) => update((s) => s.copyWith(subtitleSize: v)),
          ),
          choice(
            context.tr('Play next episodes', 'Lecture automatique'),
            s.autoplay,
            {
              AutoplayScope.off: context.tr(
                'Stop after each episode',
                'S’arrêter après chaque épisode',
              ),
              AutoplayScope.season: context.tr(
                'Until the end of the season',
                'Jusqu’à la fin de la saison',
              ),
              AutoplayScope.series: context.tr(
                'Until the end of the series',
                'Jusqu’à la fin de la série',
              ),
            },
            (v) => update((s) => s.copyWith(autoplay: v)),
          ),
          choice(
            context.tr('Video buffer', 'Mémoire tampon'),
            s.bufferSeconds,
            {
              0: context.tr('Automatic', 'Automatique'),
              10: '10 s',
              30: '30 s',
              60: '60 s',
            },
            (v) => update((s) => s.copyWith(bufferSeconds: v)),
          ),
          SwitchListTile(
            title: Text(context.tr('Hardware decoding', 'Décodage matériel')),
            subtitle: Text(
              context.tr(
                'Uses less battery. Turn off if the image is broken.',
                'Consomme moins. Désactivez si l’image est abîmée.',
              ),
              style: const TextStyle(color: Palette.muted),
            ),
            value: s.hardwareDecoding,
            onChanged: (v) => update((s) => s.copyWith(hardwareDecoding: v)),
          ),
          choice(
            context.tr('Open videos with', 'Ouvrir les vidéos avec'),
            s.externalPlayer,
            {
              ExternalPlayer.none: 'Djoutik TV',
              ExternalPlayer.vlc: 'VLC',
              ExternalPlayer.system: context.tr(
                'Another app on this device',
                'Une autre app de l’appareil',
              ),
            },
            (v) => update((s) => s.copyWith(externalPlayer: v)),
          ),
          SectionTitle(context.tr('Downloads', 'Téléchargements')),
          SwitchListTile(
            title: Text(context.tr('Wi-Fi only', 'Wi-Fi uniquement')),
            value: s.wifiOnlyDownloads,
            onChanged: (v) => update((s) => s.copyWith(wifiOnlyDownloads: v)),
          ),
          SectionTitle(context.tr('General', 'Général')),
          choice(
            context.tr('App language', 'Langue de l’application'),
            s.language,
            {
              '': context.tr('Same as the device', 'Celle de l’appareil'),
              'en': 'English',
              'fr': 'Français',
            },
            (v) => update((s) => s.copyWith(language: v)),
          ),
          if (profile != null)
            ListTile(
              title: Text(context.tr('Edit profile', 'Modifier le profil')),
              trailing: ProfileAvatar(profile, size: 28),
              onTap: () => editProfile(context, ref, profile),
            ),
          ListTile(
            title: Text(context.tr('User agent', 'User agent')),
            subtitle: Text(
              s.userAgent,
              style: const TextStyle(color: Palette.muted),
            ),
            onTap: () => _editUserAgent(context, ref),
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'This product uses the TMDB API but is not endorsed or certified by TMDB. '
              'Some episode pictures: TVmaze.com (CC BY-SA).',
              style: TextStyle(color: Palette.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editUserAgent(BuildContext context, WidgetRef ref) async {
    final text = TextEditingController(
      text: ref.read(settingsProvider).userAgent,
    );
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(context.tr('User agent', 'User agent')),
        content: TextField(controller: text),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(context, HttpGateway.defaultUserAgent),
            child: Text(context.tr('Reset', 'Réinitialiser')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, text.text.trim()),
            child: Text(context.tr('Save', 'Enregistrer')),
          ),
        ],
      ),
    );
    if (value != null && value.isNotEmpty) {
      ref
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(userAgent: value));
    }
  }
}

class _SourceTile extends ConsumerWidget {
  const _SourceTile({
    required this.source,
    required this.active,
    required this.users,
    required this.onEdit,
  });

  final PlaylistSource source;
  final bool active;
  final List<String> users;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    int count(MediaKind k) => library.count(source.id, k);
    final date = library.syncState(source.id).refreshed;
    return ListTile(
      leading: Icon(
        active ? Icons.radio_button_checked : Icons.radio_button_off,
        color: active ? Palette.accent : Palette.muted,
      ),
      title: Text(source.name),
      subtitle: Text(
        [
          users.isEmpty
              ? context.tr(
                  'Not used by any profile',
                  'Utilisée par aucun profil',
                )
              : context.tr(
                  'Used by ${users.join(', ')}',
                  'Utilisée par ${users.join(', ')}',
                ),
          context.tr(
            '${count(MediaKind.movie)} movies · ${count(MediaKind.series)} shows · ${count(MediaKind.channel)} channels',
            '${count(MediaKind.movie)} films · ${count(MediaKind.series)} séries · ${count(MediaKind.channel)} chaînes',
          ),
          if (date != null)
            context.tr(
              'Updated ${date.day}/${date.month} ${clock(date)}',
              'Actualisé le ${date.day}/${date.month} à ${clock(date)}',
            ),
        ].join('\n'),
        style: const TextStyle(color: Palette.muted),
      ),
      onTap: active
          ? null
          : () => ref
                .read(profileProvider.notifier)
                .assign(
                  ref.read(profileProvider)!,
                  SyncCipher.sourceKey(source),
                ),
      trailing: PopupMenuButton<String>(
        onSelected: (v) => v == 'edit' ? onEdit() : _remove(context, ref),
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'edit',
            child: Text(context.tr('Edit', 'Modifier')),
          ),
          PopupMenuItem(
            value: 'remove',
            child: Text(context.tr('Remove', 'Retirer')),
          ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          context.tr('Remove ${source.name}?', 'Retirer ${source.name} ?'),
        ),
        content: Text(
          context.tr(
            'Profiles using it keep their history but will ask for a source. You will need to type the login again to add it back.',
            'Les profils qui l’utilisent gardent leur historique mais demanderont une source. Il faudra ressaisir les identifiants pour la remettre.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Keep', 'Garder')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Remove', 'Retirer')),
          ),
        ],
      ),
    );
    if (go == true) await ref.read(sourcesProvider.notifier).remove(source.id);
  }
}

class TmdbDialog extends ConsumerStatefulWidget {
  const TmdbDialog({super.key});

  @override
  ConsumerState<TmdbDialog> createState() => _TmdbDialogState();
}

class _TmdbDialogState extends ConsumerState<TmdbDialog> {
  late final _key = TextEditingController(
    text: ref.read(settingsProvider).tmdbKey,
  );
  bool _checking = false;
  bool _failed = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final before = ref.read(settingsProvider).tmdbKey;
    final settings = ref.read(settingsProvider.notifier);
    final value = _key.text.trim();
    settings.update((s) => s.copyWith(tmdbKey: value));
    if (value.isNotEmpty) {
      setState(() {
        _checking = true;
        _failed = false;
      });
      final ok = await ref.read(tmdbProvider).validate();
      if (!mounted) return;
      if (!ok) {
        settings.update((s) => s.copyWith(tmdbKey: before));
        setState(() {
          _checking = false;
          _failed = true;
        });
        return;
      }
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(context.tr('TMDB key', 'Clé TMDB')),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr(
            'Create a free account on themoviedb.org, open Settings > API, and paste the key here.',
            'Créez un compte gratuit sur themoviedb.org, ouvrez Paramètres > API, puis collez la clé ici.',
          ),
        ),
        TextButton(
          onPressed: () => launchUrl(
            Uri.parse('https://www.themoviedb.org/settings/api'),
            mode: LaunchMode.externalApplication,
          ),
          child: Text(context.tr('Open TMDB', 'Ouvrir TMDB')),
        ),
        TextField(
          controller: _key,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: context.tr('Key', 'Clé'),
            errorText: _failed
                ? context.tr(
                    'TMDB did not accept this key.',
                    'TMDB n’a pas accepté cette clé.',
                  )
                : null,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('Cancel', 'Annuler')),
      ),
      FilledButton(
        onPressed: _checking ? null : _save,
        child: Text(context.tr('Save', 'Enregistrer')),
      ),
    ],
  );
}

class _CategoriesScreen extends ConsumerStatefulWidget {
  const _CategoriesScreen();

  @override
  ConsumerState<_CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<_CategoriesScreen> {
  MediaKind _kind = MediaKind.channel;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final source = ref.watch(sourceProvider);
    final library = ref.watch(libraryProvider);
    if (source == null) return const SizedBox.shrink();
    final all = library
        .categories(source.id, _kind, includeHidden: true)
        .where(
          (c) => '${context.categoryName(c)}\n${c.name}'.toLowerCase().contains(
            _query.toLowerCase(),
          ),
        )
        .toList();
    void changed() {
      ref.read(catalogRevisionProvider.notifier).bump();
      setState(() {});
    }

    void setAll(bool hidden) {
      for (final c in all) {
        library.setCategoryHidden(source.id, c, hidden);
      }
      changed();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Hidden categories', 'Catégories masquées')),
        actions: [
          PopupMenuButton<bool>(
            onSelected: setAll,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: false,
                child: Text(context.tr('Show all', 'Tout afficher')),
              ),
              PopupMenuItem(
                value: true,
                child: Text(context.tr('Hide all', 'Tout masquer')),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<MediaKind>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: MediaKind.channel,
                  label: Text(context.tr('Channels', 'Chaînes')),
                ),
                ButtonSegment(
                  value: MediaKind.movie,
                  label: Text(context.tr('Movies', 'Films')),
                ),
                ButtonSegment(
                  value: MediaKind.series,
                  label: Text(context.tr('Shows', 'Séries')),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (v) => setState(() => _kind = v.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: context.tr('Filter', 'Filtrer'),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: all.length,
              itemBuilder: (context, i) => SwitchListTile(
                title: Text(context.categoryName(all[i])),
                subtitle: context.categoryName(all[i]) == all[i].name
                    ? null
                    : Text(
                        all[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Palette.muted),
                      ),
                value: !all[i].hidden,
                onChanged: (v) {
                  library.setCategoryHidden(source.id, all[i], !v);
                  changed();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SuggestionsTile extends ConsumerWidget {
  const _SuggestionsTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref
      ..watch(metadataRevisionProvider)
      ..watch(catalogRevisionProvider);
    final source = ref.watch(sourceProvider);
    if (source == null) return const SizedBox.shrink();
    final p = ref.watch(libraryProvider).metadataProgress(source.id);
    return ListTile(
      title: Text(context.tr('Your tastes', 'Vos goûts')),
      subtitle: Text(
        p.done >= p.total
            ? context.tr(
                'All ${p.total} titles are analysed',
                'Les ${p.total} titres sont analysés',
              )
            : context.tr(
                '${p.done} of ${p.total} titles analysed, continues on Wi-Fi',
                '${p.done} titres analysés sur ${p.total}, suite en Wi-Fi',
              ),
        style: const TextStyle(color: Palette.muted),
      ),
      trailing: const Icon(Icons.chevron_right, color: Palette.muted),
      onTap: () => Navigator.of(
        context,
        rootNavigator: true,
      ).push(MaterialPageRoute<void>(builder: (_) => const TasteScreen())),
    );
  }
}

class _SyncTile extends ConsumerWidget {
  const _SyncTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncProvider);
    final last = sync.last;
    final time = last == null ? null : clock(last);
    return ListTile(
      leading: sync.busy
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              sync.failed
                  ? Icons.cloud_off_outlined
                  : Icons.cloud_done_outlined,
            ),
      title: Text(
        context.tr('Sync between devices', 'Synchronisation des appareils'),
      ),
      subtitle: Text(
        sync.failed
            ? context.tr(
                'Not synced for now. New attempt soon.',
                'Pas synchronisé pour le moment. Nouvel essai bientôt.',
              )
            : time == null
            ? context.tr('In progress…', 'En cours…')
            : context.tr('Up to date at $time', 'À jour à $time'),
        style: const TextStyle(color: Palette.muted),
      ),
      onTap: sync.busy ? null : () => ref.read(syncProvider.notifier).sync(),
    );
  }
}
