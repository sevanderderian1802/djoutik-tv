import 'dart:async';
import 'dart:ui';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'core/adaptive.dart';
import 'core/brand.dart';
import 'core/platform.dart';
import 'core/state.dart';
import 'core/suggestions.dart';
import 'core/sync.dart';
import 'core/tv.dart';
import 'core/ui.dart';
import 'data/downloads/download_manager.dart';
import 'features/downloads_screen.dart';
import 'features/home_screen.dart';
import 'features/live_screen.dart';
import 'features/search_screen.dart';
import 'features/settings_screen.dart';
import 'features/source_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await PlatformBridge.initialize();
  unawaited(forgetFinishedDownloads());
  final support = await getApplicationSupportDirectory();
  final boot = await Boot.load(
    databasePath: '${support.path}/library.db',
    secrets: const DeviceSecretStore(),
  );
  runApp(
    ProviderScope(
      overrides: [bootProvider.overrideWithValue(boot)],
      child: const DjoutikApp(),
    ),
  );
}

class DjoutikApp extends ConsumerStatefulWidget {
  const DjoutikApp({super.key});

  @override
  ConsumerState<DjoutikApp> createState() => _DjoutikAppState();
}

class _DjoutikAppState extends ConsumerState<DjoutikApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncLanguage());
  }

  @override
  void didChangeLocales(List<Locale>? locales) => _syncLanguage();

  void _syncLanguage() => ref
      .read(systemLanguageProvider.notifier)
      .set(WidgetsBinding.instance.platformDispatcher.locale.languageCode);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = ref.watch(languageProvider);
    final hasSource = ref.watch(
      sourcesProvider.select((s) => s.all.isNotEmpty),
    );
    final hasProfile = ref.watch(profilesProvider.select((p) => p.isNotEmpty));
    if (hasSource) ref.listen(syncProvider, (_, _) {});
    return Language(
      code: code,
      child: MaterialApp(
        title: 'Djoutik TV',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        builder: (context, child) => TvFrame(child: child!),
        scrollBehavior: const MaterialScrollBehavior().copyWith(
          dragDevices: PointerDeviceKind.values.toSet(),
        ),
        locale: Locale(code),
        supportedLocales: const [Locale('en'), Locale('fr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Intro(
          child: hasSource || hasProfile
              ? const ProfileGate(child: Shell())
              : const SourceScreen(first: true),
        ),
      ),
    );
  }
}

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  final _visited = {0};
  final _content = GlobalKey();
  final _menu = FocusNode(canRequestFocus: false, skipTraversal: true);
  bool _offline = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _connectivity = Connectivity().onConnectivityChanged.listen(
      _onConnectivity,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(refreshProvider.notifier).refreshIfStale());
      ref.listenManual(sourceProvider, (before, now) {
        if (now == null || before?.id == now.id) return;
        ref.read(catalogRevisionProvider.notifier).bump();
        unawaited(ref.read(refreshProvider.notifier).refreshIfStale());
      });
      ref.listenManual(collectorProvider, (_, _) {});
      unawaited(
        ref
            .read(downloadsProvider.notifier)
            .start(
              title: context.tr('Downloading', 'Téléchargement'),
              done: context.tr('Ready to watch', 'Prêt à regarder'),
            ),
      );
    });
  }

  void _onConnectivity(List<ConnectivityResult> results) {
    if (!mounted) return;
    setState(
      () => _offline = results.every((r) => r == ConnectivityResult.none),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(refreshProvider.notifier).refreshIfStale());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivity?.cancel();
    _menu.dispose();
    super.dispose();
  }

  void _go(int tab) => setState(() {
    _tab = tab;
    _visited.add(tab);
  });

  Widget _frame(BuildContext context, Widget content) {
    final tabs = [
      (Icons.home_outlined, Icons.home, context.tr('Home', 'Accueil')),
      (Icons.search, Icons.search, context.tr('Search', 'Recherche')),
      (Icons.live_tv_outlined, Icons.live_tv, context.tr('Live', 'Direct')),
      (
        Icons.download_outlined,
        Icons.download,
        context.tr('Downloads', 'Téléchargés'),
      ),
      (
        Icons.settings_outlined,
        Icons.settings,
        context.tr('Settings', 'Réglages'),
      ),
    ];
    if (context.wide) {
      return Scaffold(
        body: Row(
          children: [
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Focus(
                focusNode: _menu,
                child: NavigationRail(
                  scrollable: true,
                  selectedIndex: _tab,
                  onDestinationSelected: _go,
                  labelType: NavigationRailLabelType.all,
                  groupAlignment: 0,
                  destinations: [
                    for (final (icon, selected, label) in tabs)
                      NavigationRailDestination(
                        icon: Icon(icon),
                        selectedIcon: Icon(selected),
                        label: Text(label),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeLeft: true,
                child: content,
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      body: content,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _go,
        destinations: [
          for (final (icon, selected, label) in tabs)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selected),
              label: label,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _tab == 0,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _go(0);
    },
    child: _frame(
      context,
      VerticalFocusArea(
        key: _content,
        onLeave: () =>
            _menu.traversalDescendants.elementAtOrNull(_tab)?.requestFocus(),
        child: Column(
          children: [
            if (_offline)
              Material(
                color: Palette.raised,
                child: SafeArea(
                  bottom: false,
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.wifi_off),
                    title: Text(
                      context.tr(
                        'You are offline. Downloads still work.',
                        'Hors ligne. Les téléchargements restent disponibles.',
                      ),
                    ),
                    onTap: () => _go(3),
                  ),
                ),
              ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: _offline,
                child: IndexedStack(
                  index: _tab,
                  children: [
                    for (final (i, screen) in [
                      HomeScreen(onOpenLive: () => _go(2)),
                      const SearchScreen(),
                      const LiveScreen(),
                      const DownloadsScreen(),
                      const SettingsScreen(),
                    ].indexed)
                      _visited.contains(i)
                          ? TickerMode(enabled: i == _tab, child: screen)
                          : const SizedBox.shrink(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
