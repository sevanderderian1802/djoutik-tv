import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/brand.dart';
import '../core/platform.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../data/sync/sync_cipher.dart';
import '../data/catalog_importer.dart';
import '../data/net/http_gateway.dart';
import '../domain/models.dart';

class SourceScreen extends ConsumerStatefulWidget {
  const SourceScreen({
    this.source,
    this.first = false,
    this.assign = false,
    super.key,
  });

  final bool assign;

  final PlaylistSource? source;
  final bool first;

  @override
  ConsumerState<SourceScreen> createState() => _SourceScreenState();
}

class _SourceScreenState extends ConsumerState<SourceScreen> {
  late SourceType _type = widget.source?.type ?? SourceType.xtream;
  late final _name = TextEditingController(text: widget.source?.name);
  late final _host = TextEditingController(text: widget.source?.host);
  late final _user = TextEditingController(text: widget.source?.username);
  late final _pass = TextEditingController(text: widget.source?.password);
  late final _url = TextEditingController(text: widget.source?.m3uUrl);
  late final _epg = TextEditingController(text: widget.source?.epgUrl);
  bool _visible = PlatformBridge.isTv;
  String? _problem;
  String? _detail;

  @override
  void dispose() {
    for (final c in [_name, _host, _user, _pass, _url, _epg]) {
      c.dispose();
    }
    super.dispose();
  }

  PlaylistSource? _build() {
    final id = widget.source?.id ?? newId();
    final name = _name.text.trim();
    if (_type == SourceType.xtream) {
      final host = PlaylistSource.normalizeHost(_host.text);
      if (host.isEmpty || _user.text.trim().isEmpty || _pass.text.isEmpty) {
        return null;
      }
      return PlaylistSource(
        id: id,
        name: name.isEmpty ? Uri.parse(host).host : name,
        type: SourceType.xtream,
        host: host,
        username: _user.text.trim(),
        password: _pass.text.trim(),
        epgUrl: _epg.text.trim(),
      );
    }
    final url = PlaylistSource.cleanAddress(_url.text);
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.scheme.startsWith('http') || uri.host.isEmpty) {
      return null;
    }
    final login = PlaylistSource.xtreamFromM3u(url);
    return PlaylistSource(
      id: id,
      name: name.isEmpty ? uri.host : name,
      type: login == null ? SourceType.m3u : SourceType.xtream,
      host: login?.host ?? '',
      username: login?.username ?? '',
      password: login?.password ?? '',
      m3uUrl: url,
      epgUrl: _epg.text.trim(),
    );
  }

  void _spreadLink() {
    if (_type != SourceType.xtream) return;
    final login = PlaylistSource.xtreamFromM3u(
      PlaylistSource.cleanAddress(_host.text),
    );
    if (login == null) return;
    _host.text = login.host;
    _user.text = login.username;
    _pass.text = login.password;
  }

  Future<void> _submit() async {
    _spreadLink();
    final entered = _build();
    if (entered == null) {
      setState(
        () => _problem = _type == SourceType.xtream
            ? context.tr(
                'Fill in the server address, username and password.',
                'Renseignez l’adresse du serveur, l’identifiant et le mot de passe.',
              )
            : context.tr(
                'Enter a full link starting with http.',
                'Saisissez un lien complet commençant par http.',
              ),
      );
      return;
    }
    final key = SyncCipher.sourceKey(entered);
    final known = widget.source == null
        ? ref.read(sourcesProvider).withKey(key)
        : null;
    final source = known == null ? entered : entered.withId(known.id);
    FocusScope.of(context).unfocus();
    setState(() => _problem = _detail = null);
    await ref.read(refreshProvider.notifier).refresh(source);
    if (!mounted) return;
    final error = ref.read(refreshProvider).error;
    if (error != null) {
      setState(() {
        _problem = context.failure(error);
        _detail = [
          if (source.host.isNotEmpty) source.host,
          error.failure.name,
          if (error.detail.isNotEmpty) redact(error.detail),
        ].join(' · ');
      });
      return;
    }
    await ref.read(sourcesProvider.notifier).save(source);
    if (!mounted) return;
    final profile = ref.read(profileProvider);
    if (widget.assign && profile != null) {
      ref.read(profileProvider.notifier).assign(profile, key);
    }
    if (mounted && !widget.first) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final refresh = ref.watch(refreshProvider);
    final busy = refresh.busy;
    Widget field(
      TextEditingController controller,
      String label, {
      String? hint,
      bool secret = false,
      TextInputType? keyboard,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        enabled: !busy,
        obscureText: secret && !_visible,
        keyboardType: keyboard,
        textInputAction: TextInputAction.next,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          suffixIcon: secret && !PlatformBridge.isTv
              ? IconButton(
                  tooltip: context.tr('Show password', 'Afficher'),
                  onPressed: () => setState(() => _visible = !_visible),
                  icon: Icon(
                    _visible ? Icons.visibility_off : Icons.visibility,
                  ),
                )
              : null,
        ),
      ),
    );
    return Scaffold(
      appBar: widget.first
          ? AppBar(
              toolbarHeight: 64,
              titleSpacing: 20,
              title: const Wordmark(height: 34),
              shape: const Border(bottom: BorderSide(color: Color(0x33FFFFFF))),
            )
          : AppBar(
              title: Text(
                widget.source == null
                    ? context.tr('Add a playlist', 'Ajouter une playlist')
                    : context.tr('Edit playlist', 'Modifier la playlist'),
              ),
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.first) ...[
                  const SizedBox(height: 12),
                  Text(
                    context.tr(
                      'Enter your info to start watching',
                      'Saisissez vos informations pour commencer',
                    ),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    context.tr(
                      'Use your IPTV subscription. Your login stays on this device.',
                      'Utilisez votre abonnement IPTV. Vos identifiants restent sur cet appareil.',
                    ),
                    style: const TextStyle(
                      color: Palette.muted,
                      fontSize: 17,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
                SegmentedButton<SourceType>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: SourceType.xtream,
                      label: Text(
                        context.tr('Username & password', 'Identifiants'),
                      ),
                    ),
                    ButtonSegment(
                      value: SourceType.m3u,
                      label: Text(context.tr('M3U link', 'Lien M3U')),
                    ),
                  ],
                  selected: {_type},
                  onSelectionChanged: busy
                      ? null
                      : (v) => setState(() {
                          _type = v.first;
                          _problem = null;
                        }),
                ),
                const SizedBox(height: 20),
                if (_type == SourceType.xtream) ...[
                  field(
                    _host,
                    context.tr('Server address', 'Adresse du serveur'),
                    hint: 'http://example.com:8080',
                    keyboard: TextInputType.url,
                  ),
                  field(_user, context.tr('Username', 'Identifiant')),
                  field(
                    _pass,
                    context.tr('Password', 'Mot de passe'),
                    secret: true,
                  ),
                ] else
                  field(
                    _url,
                    context.tr('M3U link', 'Lien M3U'),
                    hint: 'http://…',
                    keyboard: TextInputType.url,
                  ),
                field(_name, context.tr('Name (optional)', 'Nom (facultatif)')),
                if (!widget.first)
                  field(
                    _epg,
                    context.tr(
                      'TV guide link (optional)',
                      'Lien du guide TV (facultatif)',
                    ),
                    keyboard: TextInputType.url,
                  ),
                if (_problem != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _problem!,
                      style: const TextStyle(color: Palette.error),
                    ),
                  ),
                if (_problem != null && _detail != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SelectableText(
                      _detail!,
                      style: const TextStyle(
                        color: Palette.muted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                if (busy)
                  _ImportProgress(refresh.stage!)
                else
                  FilledButton(
                    onPressed: _submit,
                    child: Text(
                      widget.source == null
                          ? context.tr('Add playlist', 'Ajouter la playlist')
                          : context.tr('Save', 'Enregistrer'),
                    ),
                  ),
                if (widget.first) ...[
                  const SizedBox(height: 20),
                  const _Help(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Help extends StatelessWidget {
  const _Help();

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(context.tr('Get help', 'Obtenir de l’aide')),
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 16),
    shape: const Border(),
    collapsedShape: const Border(),
    iconColor: Palette.text,
    collapsedIconColor: Palette.text,
    textColor: Palette.text,
    children: [
      Text(
        context.tr(
          'Your provider sent you an address, a username and a password, or one long link. You can paste the long link in “Server address” and leave the other boxes empty.',
          'Votre fournisseur vous a envoyé une adresse, un identifiant et un mot de passe, ou un seul long lien. Vous pouvez coller ce lien dans « Adresse du serveur » et laisser les autres cases vides.',
        ),
        style: const TextStyle(color: Palette.muted, height: 1.4),
      ),
    ],
  );
}

class _ImportProgress extends StatelessWidget {
  const _ImportProgress(this.stage);

  final ImportStage stage;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      LinearProgressIndicator(
        value: (stage.index + 0.5) / ImportStage.values.length,
      ),
      const SizedBox(height: 10),
      Text(switch (stage) {
        ImportStage.connecting => context.tr('Connecting…', 'Connexion…'),
        ImportStage.channels => context.tr(
          'Loading channels…',
          'Chargement des chaînes…',
        ),
        ImportStage.movies => context.tr(
          'Loading movies…',
          'Chargement des films…',
        ),
        ImportStage.series => context.tr(
          'Loading TV shows…',
          'Chargement des séries…',
        ),
        _ => context.tr(
          'Organizing your library…',
          'Organisation de votre bibliothèque…',
        ),
      }, style: const TextStyle(color: Palette.muted)),
    ],
  );
}
