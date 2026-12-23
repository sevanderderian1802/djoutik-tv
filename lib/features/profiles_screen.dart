import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/adaptive.dart';
import '../core/brand.dart';
import '../core/platform.dart';
import '../core/state.dart';
import '../core/sync.dart';
import '../core/ui.dart';
import '../data/sync/sync_cipher.dart';
import '../domain/models.dart';

class ProfilesScreen extends ConsumerStatefulWidget {
  const ProfilesScreen({super.key});

  @override
  ConsumerState<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends ConsumerState<ProfilesScreen> {
  bool _managing = false;

  @override
  Widget build(BuildContext context) {
    final profiles = ref.watch(profilesProvider);
    final sync = ref.watch(syncProvider);
    if (profiles.isEmpty && sync.busy && sync.last == null && !sync.failed) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 24),
              Text(
                context.tr(
                  'Looking for your profiles…',
                  'Recherche de vos profils…',
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Wordmark(height: 30)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  profiles.isEmpty
                      ? context.tr('Who are you?', 'Qui êtes-vous ?')
                      : context.tr('Who’s watching?', 'Qui regarde ?'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 32),
                ),
                const SizedBox(height: 32),
                Wrap(
                  spacing: 22,
                  runSpacing: 22,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final p in profiles)
                      _Tile(
                        autofocus: PlatformBridge.isTv && p == profiles.first,
                        label: p.name,
                        onTap: () => _managing
                            ? editProfile(context, ref, p)
                            : ref.read(profileProvider.notifier).choose(p),
                        onLongPress: () => editProfile(context, ref, p),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            ProfileAvatar(p, size: 108),
                            if (_managing)
                              const SizedBox.square(
                                dimension: 108,
                                child: ColoredBox(
                                  color: Color(0x99000000),
                                  child: Icon(Icons.edit_outlined, size: 34),
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (profiles.length < 6)
                      _Tile(
                        autofocus: PlatformBridge.isTv && profiles.isEmpty,
                        label: context.tr('Add profile', 'Ajouter un profil'),
                        onTap: () => editProfile(context, ref, null),
                        child: const SizedBox.square(
                          dimension: 108,
                          child: Icon(
                            Icons.add_circle,
                            size: 72,
                            color: Palette.border,
                          ),
                        ),
                      ),
                  ],
                ),
                if (profiles.isNotEmpty) ...[
                  const SizedBox(height: 44),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Palette.muted,
                      shape: const RoundedRectangleBorder(),
                    ),
                    onPressed: () => setState(() => _managing = !_managing),
                    child: Text(
                      _managing
                          ? context.tr('Done', 'Terminé')
                          : context.tr('Manage profiles', 'Gérer les profils'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.autofocus = false,
  });

  final bool autofocus;
  final String label;
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(4),
    autofocus: autofocus,
    onTap: onTap,
    onLongPress: onLongPress,
    child: SizedBox(
      width: 124 * context.textGrowth.clamp(1, 1.4),
      child: Column(
        children: [
          child,
          const SizedBox(height: 10),
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Palette.muted, fontSize: 16),
          ),
        ],
      ),
    ),
  );
}

Future<void> editProfile(BuildContext context, WidgetRef ref, Profile? p) =>
    showDialog<void>(
      context: context,
      builder: (_) => _EditProfile(profile: p),
    );

class _EditProfile extends ConsumerStatefulWidget {
  const _EditProfile({this.profile});

  final Profile? profile;

  @override
  ConsumerState<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends ConsumerState<_EditProfile> {
  late final _name = TextEditingController(text: widget.profile?.name);
  late int _color =
      widget.profile?.color ??
      Palette.profiles[ref.read(profilesProvider).length %
          Palette.profiles.length];

  late String? _source = widget.profile == null
      ? _firstSource()
      : widget.profile!.source;

  String? _firstSource() {
    final only = ref.read(sourcesProvider).active;
    return only == null || ref.read(profilesProvider).isNotEmpty
        ? null
        : SyncCipher.sourceKey(only);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    var profile = Profile(
      id: widget.profile?.id ?? newId(),
      name: name,
      color: _color,
      source: widget.profile?.source,
    );
    final current = ref.read(profileProvider)?.id == profile.id;
    final library = ref.read(libraryProvider)..saveProfile(profile);
    if (_source != null && _source != profile.source) {
      profile = library.giveSource(profile, _source!);
    }
    ref.read(revisionProvider.notifier).bump();
    if (current) ref.read(profileProvider.notifier).choose(profile);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(sourcesProvider).all;
    return AlertDialog(
      scrollable: true,
      title: Text(
        widget.profile == null
            ? context.tr('New profile', 'Nouveau profil')
            : context.tr('Edit profile', 'Modifier le profil'),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(labelText: context.tr('Name', 'Nom')),
          ),
          const SizedBox(height: 16),
          if (sources.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              initialValue: _source,
              isExpanded: true,
              dropdownColor: Palette.raised,
              decoration: InputDecoration(
                labelText: context.tr('IPTV source', 'Source IPTV'),
              ),
              items: [
                if (widget.profile?.source == null)
                  DropdownMenuItem(
                    child: Text(
                      context.tr('None for now', 'Aucune pour le moment'),
                    ),
                  ),
                if (widget.profile?.source case final missing?
                    when ref.read(sourcesProvider).withKey(missing) == null)
                  DropdownMenuItem(
                    value: missing,
                    child: Text(
                      context.tr(
                        'Login not on this device',
                        'Identifiants absents de cet appareil',
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                for (final s in sources)
                  DropdownMenuItem(
                    value: SyncCipher.sourceKey(s),
                    child: Text(s.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _source = v),
            ),
            const SizedBox(height: 16),
          ],
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final c in Palette.profiles)
                InkWell(
                  onTap: () => setState(() => _color = c),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Color(c),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: c == _color ? Palette.text : Colors.transparent,
                        width: 3,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      actions: [
        if (widget.profile != null)
          TextButton(
            onPressed: _confirmDelete,
            child: Text(
              context.tr('Delete', 'Supprimer'),
              style: const TextStyle(color: Palette.error),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Cancel', 'Annuler')),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(context.tr('Save', 'Enregistrer')),
        ),
      ],
    );
  }

  Future<void> _confirmDelete() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          context.tr('Delete this profile?', 'Supprimer ce profil ?'),
        ),
        content: Text(
          context.tr(
            'Its list, favorites and history will be lost.',
            'Sa liste, ses favoris et son historique seront perdus.',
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
    if (go != true || !mounted) return;
    ref.read(libraryProvider).deleteProfile(widget.profile!.id);
    if (ref.read(profileProvider)?.id == widget.profile!.id) {
      ref.read(profileProvider.notifier).choose(null);
    }
    ref.read(revisionProvider.notifier).bump();
    Navigator.pop(context);
  }
}
