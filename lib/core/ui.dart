import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/net/http_gateway.dart';
import '../data/tmdb/tmdb_api.dart';
import '../domain/models.dart';
import 'state.dart';

abstract final class Palette {
  static const ink = Color(0xFF0B0C10);
  static const panel = Color(0xFF16181F);
  static const raised = Color(0xFF22252F);
  static const line = Color(0xFF2E3240);
  static const text = Color(0xFFF5F3EE);
  static const muted = Color(0xFFA5A8B5);
  static const accent = Color(0xFFFFC53D);
  static const live = Color(0xFFFF5A4F);
  static const profiles = [
    0xFFFFC53D,
    0xFFFF7A59,
    0xFF4FC3A1,
    0xFF6C8CFF,
    0xFFD77BFF,
    0xFFFF6F91,
  ];
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: Palette.accent,
    onPrimary: Palette.ink,
    secondary: Palette.accent,
    onSecondary: Palette.ink,
    surface: Palette.ink,
    onSurface: Palette.text,
    onSurfaceVariant: Palette.muted,
    surfaceContainerHighest: Palette.raised,
    surfaceContainer: Palette.panel,
    surfaceContainerHigh: Palette.panel,
    surfaceContainerLow: Palette.panel,
    outline: Palette.line,
    outlineVariant: Palette.line,
    error: Palette.live,
  );
  final base = ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.ink,
    useMaterial3: true,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.ink,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Palette.ink,
      indicatorColor: Colors.transparent,
      height: 64,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? Palette.accent
              : Palette.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected)
              ? Palette.text
              : Palette.muted,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        minimumSize: const Size(0, 46),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: Palette.panel,
      selectedColor: Palette.accent,
      side: const BorderSide(color: Palette.line),
      shape: const StadiumBorder(),
      showCheckmark: false,
      labelStyle: const TextStyle(color: Palette.text),
      secondaryLabelStyle: const TextStyle(color: Palette.ink),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.panel,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Palette.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Palette.line),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.panel,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Palette.raised,
      contentTextStyle: TextStyle(color: Palette.text),
      behavior: SnackBarBehavior.floating,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Palette.accent,
      linearTrackColor: Palette.line,
    ),
  );
}

class Language extends InheritedWidget {
  const Language({required this.code, required super.child, super.key});

  final String code;

  @override
  bool updateShouldNotify(Language old) => old.code != code;
}

extension Translate on BuildContext {
  bool get french =>
      dependOnInheritedWidgetOfExactType<Language>()?.code == 'fr';

  String tr(String en, String fr) => french ? fr : en;

  void toast(String message) => ScaffoldMessenger.of(this)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  String failure(SourceException e) => switch (e.failure) {
    SourceFailure.network => tr(
      'Cannot reach the server. Check the address and your connection.',
      'Serveur injoignable. Vérifiez l’adresse et votre connexion.',
    ),
    SourceFailure.timeout => tr(
      'The server took too long to answer.',
      'Le serveur met trop de temps à répondre.',
    ),
    SourceFailure.credentials => tr(
      'The server refused this login. Check the username, password and expiry date.',
      'Le serveur refuse cette connexion. Vérifiez l’identifiant, le mot de passe et la date d’expiration.',
    ),
    SourceFailure.server => tr(
      'The server returned an error. Try again later.',
      'Le serveur a renvoyé une erreur. Réessayez plus tard.',
    ),
    SourceFailure.format => tr(
      'This address does not contain a readable playlist.',
      'Cette adresse ne contient pas de playlist lisible.',
    ),
    SourceFailure.empty => tr('This playlist is empty.', 'Playlist vide.'),
  };

  String languageName(String code) {
    final key = code.toLowerCase();
    final names = _languageNames[key.split('-').first];
    return names == null ? code.toUpperCase() : tr(names.$1, names.$2);
  }
}

const _languageNames = {
  'en': ('English', 'Anglais'),
  'eng': ('English', 'Anglais'),
  'fr': ('French', 'Français'),
  'fre': ('French', 'Français'),
  'fra': ('French', 'Français'),
  'es': ('Spanish', 'Espagnol'),
  'spa': ('Spanish', 'Espagnol'),
  'de': ('German', 'Allemand'),
  'ger': ('German', 'Allemand'),
  'deu': ('German', 'Allemand'),
  'it': ('Italian', 'Italien'),
  'ita': ('Italian', 'Italien'),
  'pt': ('Portuguese', 'Portugais'),
  'por': ('Portuguese', 'Portugais'),
  'hy': ('Armenian', 'Arménien'),
  'arm': ('Armenian', 'Arménien'),
  'hye': ('Armenian', 'Arménien'),
  'ru': ('Russian', 'Russe'),
  'rus': ('Russian', 'Russe'),
  'ar': ('Arabic', 'Arabe'),
  'ara': ('Arabic', 'Arabe'),
  'tr': ('Turkish', 'Turc'),
  'tur': ('Turkish', 'Turc'),
  'nl': ('Dutch', 'Néerlandais'),
  'dut': ('Dutch', 'Néerlandais'),
  'nld': ('Dutch', 'Néerlandais'),
  'ja': ('Japanese', 'Japonais'),
  'jpn': ('Japanese', 'Japonais'),
  'ko': ('Korean', 'Coréen'),
  'kor': ('Korean', 'Coréen'),
};

const _aliases = {
  'fre': 'fr',
  'fra': 'fr',
  'eng': 'en',
  'spa': 'es',
  'ger': 'de',
  'deu': 'de',
  'ita': 'it',
  'por': 'pt',
  'arm': 'hy',
  'hye': 'hy',
  'rus': 'ru',
  'ara': 'ar',
  'tur': 'tr',
  'dut': 'nl',
  'nld': 'nl',
  'jpn': 'ja',
  'kor': 'ko',
};

String canonicalLanguage(String code) {
  final base = code.toLowerCase().split('-').first;
  return _aliases[base] ?? base;
}

String clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

String formatMinutes(int minutes) => minutes >= 60
    ? '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}'
    : '$minutes min';

String formatSize(int bytes) => bytes > 1 << 30
    ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
    : '${(bytes / (1 << 20)).toStringAsFixed(0)} MB';

final artworkProvider = FutureProvider.autoDispose.family<TmdbDetails?, String>(
  (ref, key) async {
    ref.watch(catalogRevisionProvider);
    final tmdb = ref.watch(tmdbProvider);
    final source = ref.watch(sourceProvider);
    if (!tmdb.enabled || source == null) return null;
    final split = key.indexOf(':');
    final kind = MediaKind.values.byName(key.substring(0, split));
    final item = ref
        .watch(libraryProvider)
        .title(source.id, kind, key.substring(split + 1));
    if (item == null || kind == MediaKind.channel) return null;
    try {
      final id = await tmdb.identify(item);
      return id == null ? null : await tmdb.details(kind, id);
    } on SourceException {
      return null;
    }
  },
);

class NetImage extends StatelessWidget {
  const NetImage(
    this.url, {
    required this.fallback,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.alignment = Alignment.center,
    super.key,
  });

  final String? url;
  final Widget fallback;
  final BoxFit fit;
  final int? cacheWidth;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => url == null
      ? fallback
      : CachedNetworkImage(
          imageUrl: url!,
          fit: fit,
          alignment: alignment,
          memCacheWidth: cacheWidth,
          fadeInDuration: const Duration(milliseconds: 180),
          placeholder: (_, _) => const ColoredBox(color: Palette.panel),
          errorWidget: (_, _, _) => fallback,
        );
}

class TitleFallback extends StatelessWidget {
  const TitleFallback(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Palette.raised, Palette.panel],
      ),
    ),
    padding: const EdgeInsets.all(8),
    alignment: Alignment.bottomLeft,
    child: Text(
      title,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 13,
        height: 1.15,
      ),
    ),
  );
}

class Poster extends ConsumerWidget {
  const Poster(this.item, {this.onTap, this.onLongPress, super.key});

  final CatalogItem item;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fallback = TitleFallback(item.cleanTitle);
    final artwork = item.image == null
        ? ref.watch(artworkProvider(item.key)).value?.title.poster
        : null;
    return Semantics(
      button: true,
      label: item.cleanTitle,
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Stack(
            fit: StackFit.expand,
            children: [
              NetImage(
                item.image ?? tmdbImage(artwork, 'w342'),
                cacheWidth: 360,
                fallback: item.image == null
                    ? fallback
                    : _TmdbPoster(item, fallback),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap, onLongPress: onLongPress),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TmdbPoster extends ConsumerWidget {
  const _TmdbPoster(this.item, this.fallback);

  final CatalogItem item;
  final Widget fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) => NetImage(
    tmdbImage(ref.watch(artworkProvider(item.key)).value?.title.poster, 'w342'),
    cacheWidth: 360,
    fallback: fallback,
  );
}

class ChannelLogo extends StatelessWidget {
  const ChannelLogo(this.channel, {this.size = 52, super.key});

  final CatalogItem channel;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size * 1.35,
    height: size,
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: Palette.raised,
      borderRadius: BorderRadius.circular(6),
    ),
    child: NetImage(
      channel.image,
      fit: BoxFit.contain,
      cacheWidth: 220,
      fallback: Center(
        child: Text(
          channel.cleanTitle,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {this.onMore, super.key});

  final String text;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 22, 8, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (onMore != null)
          IconButton(
            tooltip: context.tr('See all', 'Tout voir'),
            onPressed: onMore,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_right, color: Palette.muted),
          ),
      ],
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    this.body,
    this.action,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: Palette.muted),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (body != null) ...[
            const SizedBox(height: 8),
            Text(
              body!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Palette.muted, height: 1.4),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    ),
  );
}

class Badge2 extends StatelessWidget {
  const Badge2(this.text, {this.color = Palette.raised, super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: color == Palette.accent ? Palette.ink : Palette.text,
      ),
    ),
  );
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar(this.profile, {this.size = 32, super.key});

  final Profile profile;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Color(profile.color),
      borderRadius: BorderRadius.circular(size * 0.18),
    ),
    child: Text(
      profile.name.isEmpty ? '?' : profile.name.characters.first.toUpperCase(),
      style: TextStyle(
        color: Palette.ink,
        fontWeight: FontWeight.w800,
        fontSize: size * 0.48,
      ),
    ),
  );
}
