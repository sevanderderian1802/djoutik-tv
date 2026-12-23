import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/net/http_gateway.dart';
import '../data/tmdb/tmdb_api.dart';
import '../domain/categories.dart';
import '../domain/models.dart';
import 'brand.dart';
import 'state.dart';

abstract final class Palette {
  static const ink = Color(0xFF000000);
  static const panel = Color(0xFF1F1F1F);
  static const raised = Color(0xFF333333);
  static const secondary = Color(0xB36D6D6E);
  static const line = Color(0xFF404040);
  static const border = Color(0xFF808080);
  static const text = Color(0xFFFFFFFF);
  static const soft = Color(0xFFD2D2D2);
  static const muted = Color(0xFFBCBCBC);
  static const accent = Color(0xFFE50914);
  static const accentDark = Color(0xFFB1060F);
  static const live = Color(0xFFF50723);
  static const error = Color(0xFFFF5A5F);
  static const match = Color(0xFF46D369);
  static const profiles = [
    0xFFE50914,
    0xFF0E9FB5,
    0xFF7A0BE0,
    0xFFF5A300,
    0xFF1FA463,
    0xFF0071EB,
  ];
}

class FieldBorder extends OutlineInputBorder {
  const FieldBorder({super.borderSide})
    : super(borderRadius: const BorderRadius.all(Radius.circular(4)));

  @override
  bool get isOutline => false;

  @override
  FieldBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => FieldBorder(borderSide: borderSide ?? this.borderSide);

  @override
  FieldBorder scale(double t) => FieldBorder(borderSide: borderSide.scale(t));

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is FieldBorder
      ? FieldBorder(borderSide: BorderSide.lerp(a.borderSide, borderSide, t))
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is FieldBorder
      ? FieldBorder(borderSide: BorderSide.lerp(borderSide, b.borderSide, t))
      : super.lerpTo(b, t);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) => super.paint(canvas, rect, textDirection: textDirection);
}

final lightButton = FilledButton.styleFrom(
  backgroundColor: Palette.text,
  foregroundColor: Palette.ink,
);

final greyButton = FilledButton.styleFrom(
  backgroundColor: Palette.secondary,
  foregroundColor: Palette.text,
);

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: Palette.accent,
    onPrimary: Palette.text,
    secondary: Palette.accent,
    onSecondary: Palette.text,
    secondaryContainer: Palette.raised,
    onSecondaryContainer: Palette.text,
    surface: Palette.ink,
    onSurface: Palette.text,
    onSurfaceVariant: Palette.muted,
    surfaceContainerHighest: Palette.raised,
    surfaceContainer: Palette.panel,
    surfaceContainerHigh: Palette.panel,
    surfaceContainerLow: Palette.panel,
    outline: Palette.border,
    outlineVariant: Palette.line,
    error: Palette.error,
  );
  final base = ThemeData(
    colorScheme: scheme,
    fontFamily: 'HankenGrotesk',
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: Colors.transparent,
    useMaterial3: true,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(4));
  const buttonText = TextStyle(
    fontFamily: 'HankenGrotesk',
    fontWeight: FontWeight.w700,
    fontSize: 16,
  );
  return base.copyWith(
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final p in TargetPlatform.values) p: const CinemaTransitions(),
      },
    ),
    textTheme: base.textTheme.copyWith(
      bodyLarge: base.textTheme.bodyLarge?.copyWith(letterSpacing: 0),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(letterSpacing: 0),
      bodySmall: base.textTheme.bodySmall?.copyWith(letterSpacing: 0),
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        fontSize: 30,
        height: 1.15,
        letterSpacing: -0.4,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: 19,
        letterSpacing: -0.1,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'HankenGrotesk',
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: Palette.text,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xFF0B0B0B),
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      height: 62,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 25,
          color: s.contains(WidgetState.selected)
              ? Palette.text
              : const Color(0xFF999999),
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: s.contains(WidgetState.selected)
              ? Palette.text
              : const Color(0xFF999999),
        ),
      ),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: Color(0xFF0B0B0B),
      minWidth: 84,
      useIndicator: false,
      selectedIconTheme: IconThemeData(size: 26, color: Palette.text),
      unselectedIconTheme: IconThemeData(size: 26, color: Color(0xFF999999)),
      selectedLabelTextStyle: TextStyle(
        fontFamily: 'HankenGrotesk',
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: Palette.text,
      ),
      unselectedLabelTextStyle: TextStyle(
        fontFamily: 'HankenGrotesk',
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: Color(0xFF999999),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Palette.accent,
        foregroundColor: Palette.text,
        disabledBackgroundColor: Palette.raised,
        disabledForegroundColor: Palette.border,
        shape: shape,
        minimumSize: const Size(0, 46),
        iconSize: 26,
        textStyle: buttonText,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: Palette.text),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Palette.text,
        side: const BorderSide(color: Palette.border),
        shape: shape,
        minimumSize: const Size(0, 46),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Palette.text,
        shape: shape,
        textStyle: buttonText.copyWith(fontSize: 15),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: const Color(0x80000000),
        foregroundColor: Palette.muted,
        selectedBackgroundColor: const Color(0x33FFFFFF),
        selectedForegroundColor: Palette.text,
        side: const BorderSide(color: Palette.border),
        shape: shape,
        minimumSize: const Size(0, 44),
        textStyle: buttonText.copyWith(fontSize: 15),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: Colors.transparent,
      selectedColor: Palette.text,
      side: const BorderSide(color: Palette.border),
      shape: const StadiumBorder(),
      showCheckmark: false,
      iconTheme: const IconThemeData(color: Palette.text),
      labelStyle: const TextStyle(
        fontFamily: 'HankenGrotesk',
        fontWeight: FontWeight.w500,
        color: Palette.text,
      ),
      secondaryLabelStyle: const TextStyle(
        fontFamily: 'HankenGrotesk',
        fontWeight: FontWeight.w700,
        color: Palette.ink,
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Color(0xB3161616),
      contentPadding: EdgeInsets.fromLTRB(16, 10, 16, 10),
      constraints: BoxConstraints(minHeight: 56),
      labelStyle: TextStyle(color: Palette.muted),
      floatingLabelStyle: TextStyle(color: Palette.muted),
      hintStyle: TextStyle(color: Palette.border),
      suffixIconColor: Palette.muted,
      prefixIconColor: Palette.muted,
      border: FieldBorder(borderSide: BorderSide(color: Palette.border)),
      enabledBorder: FieldBorder(borderSide: BorderSide(color: Palette.border)),
      disabledBorder: FieldBorder(borderSide: BorderSide(color: Palette.line)),
      focusedBorder: FieldBorder(
        borderSide: BorderSide(color: Palette.text, width: 2),
      ),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: Palette.text,
      selectionColor: Color(0x66E50914),
      selectionHandleColor: Palette.accent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.panel,
      surfaceTintColor: Colors.transparent,
      shape: shape,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: const Color(0xF2141414),
      surfaceTintColor: Colors.transparent,
      shape: shape.copyWith(side: const BorderSide(color: Palette.line)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.panel,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Palette.border,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: Palette.soft,
      selectedColor: Palette.text,
      selectedTileColor: Palette.raised,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Palette.text),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Palette.accent
            : const Color(0xFF5A5A5A),
      ),
    ),
    sliderTheme: const SliderThemeData(
      trackHeight: 4,
      activeTrackColor: Palette.live,
      secondaryActiveTrackColor: Palette.soft,
      inactiveTrackColor: Palette.border,
      thumbColor: Palette.live,
      overlayColor: Color(0x33F50723),
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 8),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Palette.raised,
      contentTextStyle: TextStyle(
        fontFamily: 'HankenGrotesk',
        color: Palette.text,
      ),
      behavior: SnackBarBehavior.floating,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Palette.accent,
      linearTrackColor: Color(0xFF4D4D4D),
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

  String categoryName(Category c) => categoryLabel(c, french: french);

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
    this.placeholder = const ColoredBox(color: Palette.panel),
    super.key,
  });

  final String? url;
  final Widget fallback;
  final Widget placeholder;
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
          placeholder: (_, _) => placeholder,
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
    alignment: Alignment.center,
    child: Text(
      title,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
      textAlign: TextAlign.center,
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
          borderRadius: BorderRadius.circular(4),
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
              if (item.isNew)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(6, 2, 6, 3),
                    decoration: const BoxDecoration(
                      color: Palette.accent,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(3),
                      ),
                    ),
                    child: Text(
                      context.tr('Recently added', 'Ajout récent'),
                      textScaler: TextScaler.noScaling,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 10.5,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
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
  const Badge2(this.text, {this.color, super.key});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
    decoration: BoxDecoration(
      color: color,
      border: color == null ? Border.all(color: Palette.border) : null,
      borderRadius: BorderRadius.circular(3),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: color == null ? FontWeight.w500 : FontWeight.w700,
      ),
    ),
  );
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar(this.profile, {this.size = 32, super.key});

  final Profile profile;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: profile.name,
    child: CustomPaint(
      size: Size.square(size),
      painter: _FacePainter(Color(profile.color)),
    ),
  );
}

class _FacePainter extends CustomPainter {
  const _FacePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final box = Offset.zero & size;
    final eye = Paint()..color = Palette.text;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(box, Radius.circular(s * 0.05)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color, Color.lerp(color, Palette.text, 0.3)!],
            stops: const [0.45, 1],
          ).createShader(box),
      )
      ..drawCircle(Offset(s * 0.25, s * 0.36), s * 0.065, eye)
      ..drawCircle(Offset(s * 0.75, s * 0.36), s * 0.065, eye)
      ..drawPath(
        Path()
          ..moveTo(s * 0.34, s * 0.62)
          ..quadraticBezierTo(s * 0.6, s * 0.76, s * 0.8, s * 0.58),
        Paint()
          ..color = Palette.text
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = s * 0.05,
      );
  }

  @override
  bool shouldRepaint(_FacePainter old) => old.color != color;
}
