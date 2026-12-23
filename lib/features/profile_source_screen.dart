import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/platform.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../data/sync/sync_cipher.dart';
import 'source_screen.dart';

class ProfileSourceScreen extends ConsumerWidget {
  const ProfileSourceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider)!;
    final sources = ref.watch(sourcesProvider).all;
    void add() => Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => const SourceScreen(assign: true)),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) =>
          ref.read(profileProvider.notifier).choose(null),
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            onPressed: () => ref.read(profileProvider.notifier).choose(null),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Center(child: ProfileAvatar(profile, size: 84)),
                  const SizedBox(height: 18),
                  Text(
                    context.tr(
                      'Which source should ${profile.name} use?',
                      'Quelle source pour ${profile.name} ?',
                    ),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    profile.source == null
                        ? context.tr(
                            'Each profile uses one source. Several profiles can share the same one.',
                            'Chaque profil utilise une seule source. Plusieurs profils peuvent partager la même.',
                          )
                        : context.tr(
                            'The login for this profile’s source is not on this device. Add it again, or choose another source.',
                            'Les identifiants de la source de ce profil ne sont pas sur cet appareil. Ajoutez-les de nouveau ou choisissez une autre source.',
                          ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Palette.muted, height: 1.35),
                  ),
                  const SizedBox(height: 24),
                  for (final (i, s) in sources.indexed)
                    ListTile(
                      autofocus: PlatformBridge.isTv && i == 0,
                      leading: const Icon(Icons.playlist_play),
                      title: Text(s.name),
                      subtitle: s.username.isEmpty
                          ? null
                          : Text(
                              s.username,
                              style: const TextStyle(color: Palette.muted),
                            ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Palette.muted,
                      ),
                      onTap: () => ref
                          .read(profileProvider.notifier)
                          .assign(profile, SyncCipher.sourceKey(s)),
                    ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    autofocus: PlatformBridge.isTv && sources.isEmpty,
                    onPressed: add,
                    icon: const Icon(Icons.add),
                    label: Text(
                      context.tr('Add a source', 'Ajouter une source'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
