import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state.dart';
import '../core/ui.dart';
import '../domain/models.dart';

class ProfilesScreen extends ConsumerWidget {
  const ProfilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(profilesProvider);
    return Scaffold(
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
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 32),
                Wrap(
                  spacing: 24,
                  runSpacing: 24,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final p in profiles)
                      _Tile(
                        label: p.name,
                        onTap: () =>
                            ref.read(profileProvider.notifier).choose(p),
                        onLongPress: () => editProfile(context, ref, p),
                        child: ProfileAvatar(p, size: 96),
                      ),
                    if (profiles.length < 6)
                      _Tile(
                        label: context.tr('Add profile', 'Ajouter un profil'),
                        onTap: () => editProfile(context, ref, null),
                        child: Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(17),
                            border: Border.all(color: Palette.line, width: 2),
                          ),
                          child: const Icon(Icons.add, size: 40),
                        ),
                      ),
                  ],
                ),
                if (profiles.isNotEmpty) ...[
                  const SizedBox(height: 36),
                  Text(
                    context.tr(
                      'Press and hold a profile to edit it',
                      'Maintenez un profil pour le modifier',
                    ),
                    style: const TextStyle(color: Palette.muted, fontSize: 13),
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
  });

  final String label;
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(17),
    onTap: onTap,
    onLongPress: onLongPress,
    child: SizedBox(
      width: 112,
      child: Column(
        children: [
          child,
          const SizedBox(height: 10),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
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

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final profile = Profile(
      id: widget.profile?.id ?? newId(),
      name: name,
      color: _color,
    );
    ref.read(libraryProvider).saveProfile(profile);
    ref.read(revisionProvider.notifier).bump();
    if (ref.read(profileProvider)?.id == profile.id) {
      ref.read(profileProvider.notifier).choose(profile);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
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
                    borderRadius: BorderRadius.circular(8),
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
            style: const TextStyle(color: Palette.live),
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

  Future<void> _confirmDelete() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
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
