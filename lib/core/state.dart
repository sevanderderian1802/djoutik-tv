import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/catalog_importer.dart';
import '../data/library.dart';
import '../data/net/http_gateway.dart';
import '../data/sync/sync_cipher.dart';
import '../data/tmdb/tmdb_api.dart';
import '../data/xtream/xtream_api.dart';
import '../domain/models.dart';
import 'settings.dart';

abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class DeviceSecretStore implements SecretStore {
  const DeviceSecretStore();

  static const _storage = FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}

class Boot {
  const Boot({
    required this.library,
    required this.databasePath,
    required this.preferences,
    required this.secrets,
    required this.sources,
  });

  final Library library;
  final String databasePath;
  final SharedPreferences preferences;
  final SecretStore secrets;
  final List<PlaylistSource> sources;

  static const sourcesKey = 'playlist_sources';

  static Future<Boot> load({
    required String databasePath,
    required SecretStore secrets,
  }) async {
    final raw = await secrets.read(sourcesKey);
    final library = Library(databasePath);
    final preferences = await SharedPreferences.getInstance();
    final sources = [
      if (raw != null)
        for (final j in jsonDecode(raw) as List)
          PlaylistSource.fromJson(j as Map<String, dynamic>),
    ];
    const adopted = 'profiles_have_sources';
    if (preferences.getBool(adopted) != true) {
      PlaylistSource? named(String key) =>
          sources.where((s) => s.id == preferences.getString(key)).firstOrNull;
      final only =
          named('sync_source') ?? named('active_source') ?? sources.firstOrNull;
      if (only != null) library.sync.ownAll(SyncCipher.sourceKey(only));
      await preferences.setBool(adopted, true);
    }
    return Boot(
      library: library,
      databasePath: databasePath,
      preferences: preferences,
      secrets: secrets,
      sources: sources,
    );
  }
}

final bootProvider = Provider<Boot>((ref) => throw UnimplementedError());
final libraryProvider = Provider((ref) => ref.watch(bootProvider).library);

class SettingsController extends Notifier<Settings> {
  @override
  Settings build() {
    final saved = Settings.decode(
      ref.watch(bootProvider).preferences.getString('settings'),
    );
    _share(const Settings(), saved);
    return saved;
  }

  void _share(Settings before, Settings after) {
    final store = ref.read(libraryProvider).sync;
    final known = store.settings();
    final old = before.shared;
    for (final MapEntry(key: name, :value) in after.shared.entries) {
      if (value != old[name] && value != known[name]) {
        store.saveSetting(name, value);
      }
    }
  }

  void adoptShared() {
    final shared = ref.read(libraryProvider).sync.settings();
    _save(state.withShared(shared));
  }

  void update(Settings Function(Settings) change) {
    final before = state;
    _save(change(before));
    _share(before, state);
  }

  void _save(Settings settings) {
    state = settings;
    unawaited(
      ref.read(bootProvider).preferences.setString('settings', state.encode()),
    );
  }
}

final settingsProvider = NotifierProvider<SettingsController, Settings>(
  SettingsController.new,
);

class SourcesState {
  const SourcesState(this.all, this.activeId);

  final List<PlaylistSource> all;
  final String? activeId;

  PlaylistSource? get active =>
      all.where((s) => s.id == activeId).firstOrNull ?? all.firstOrNull;

  PlaylistSource? withKey(String? key) => key == null
      ? null
      : all.where((s) => SyncCipher.sourceKey(s) == key).firstOrNull;
}

class SourcesController extends Notifier<SourcesState> {
  @override
  SourcesState build() {
    final boot = ref.watch(bootProvider);
    return SourcesState(
      boot.sources,
      boot.preferences.getString('active_source'),
    );
  }

  Future<void> _store(List<PlaylistSource> all, String? active) async {
    final boot = ref.read(bootProvider);
    await boot.secrets.write(
      Boot.sourcesKey,
      jsonEncode([for (final s in all) s.toJson()]),
    );
    if (active != null) {
      await boot.preferences.setString('active_source', active);
    }
    state = SourcesState(all, active);
  }

  Future<void> save(PlaylistSource source) async {
    final known = state.all.where((s) => s.id == source.id).firstOrNull;
    await _store([
      for (final s in state.all) s.id == source.id ? source : s,
      if (known == null) source,
    ], state.activeId ?? source.id);
    if (known == null) return;
    final (old, next) = (
      SyncCipher.sourceKey(known),
      SyncCipher.sourceKey(source),
    );
    if (old == next) return;
    ref.read(libraryProvider).sync.renameSource(old, next);
    ref.read(profileProvider.notifier).reload();
  }

  Future<void> remove(String id) async {
    final rest = state.all.where((s) => s.id != id).toList();
    await _store(
      rest,
      state.activeId == id ? rest.firstOrNull?.id : state.activeId,
    );
    ref.read(libraryProvider).removeSource(id);
    ref.read(revisionProvider.notifier).bump();
  }
}

final sourcesProvider = NotifierProvider<SourcesController, SourcesState>(
  SourcesController.new,
);
final sourceProvider = Provider<PlaylistSource?>(
  (ref) => ref
      .watch(sourcesProvider)
      .withKey(ref.watch(profileProvider.select((p) => p?.source))),
);

class Revision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final revisionProvider = NotifierProvider<Revision, int>(Revision.new);
final catalogRevisionProvider = NotifierProvider<Revision, int>(Revision.new);

class ProfileController extends Notifier<Profile?> {
  @override
  Profile? build() => null;

  void choose(Profile? profile) => state = profile;

  void assign(Profile profile, String source) {
    final next = ref.read(libraryProvider).giveSource(profile, source);
    if (state?.id == profile.id) state = next;
    ref.read(revisionProvider.notifier).bump();
  }

  void reload() {
    final id = state?.id;
    ref.read(revisionProvider.notifier).bump();
    if (id == null) return;
    state = ref
        .read(libraryProvider)
        .profiles()
        .where((p) => p.id == id)
        .firstOrNull;
  }
}

final profileProvider = NotifierProvider<ProfileController, Profile?>(
  ProfileController.new,
);
final profilesProvider = Provider<List<Profile>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(libraryProvider).profiles();
});

class RefreshState {
  const RefreshState({this.stage, this.error, this.guideLoading = false});

  final ImportStage? stage;
  final SourceException? error;
  final bool guideLoading;

  bool get busy => stage != null && stage != ImportStage.done;
}

class RefreshController extends Notifier<RefreshState> {
  Future<void>? _running;
  String? _refreshing;

  @override
  RefreshState build() => const RefreshState();

  CatalogImporter get _importer => CatalogImporter(
    databasePath: ref.read(bootProvider).databasePath,
    userAgent: ref.read(settingsProvider).userAgent,
  );

  Future<void> refreshIfStale() async {
    final source = ref.read(sourceProvider);
    if (source == null) return;
    final settings = ref.read(settingsProvider);
    final sync = ref.read(libraryProvider).syncState(source.id);
    final now = DateTime.now();
    final stale =
        sync.refreshed == null ||
        (settings.refreshDays > 0 &&
            now.difference(sync.refreshed!).inHours >=
                settings.refreshDays * 24);
    if (stale) {
      await refresh();
    } else if (settings.guideEnabled &&
        (sync.guide == null || now.difference(sync.guide!).inHours >= 12)) {
      await refreshGuide(source);
    }
  }

  Future<void> refresh([PlaylistSource? candidate]) async {
    final source = candidate ?? ref.read(sourceProvider);
    if (source == null) return;
    while (_running != null) {
      final same = _refreshing == source.id && candidate == null;
      await _running;
      if (same) return;
    }
    _refreshing = source.id;
    await (_running = _refresh(source).whenComplete(() => _running = null));
  }

  Future<void> _refresh(PlaylistSource source) async {
    state = const RefreshState(stage: ImportStage.connecting);
    try {
      await _importer.refresh(
        source,
        onStage: (s) => state = RefreshState(stage: s),
      );
      state = const RefreshState(stage: ImportStage.done);
      ref.read(catalogRevisionProvider.notifier).bump();
      if (ref.read(settingsProvider).guideEnabled) {
        unawaited(refreshGuide(source));
      }
    } on SourceException catch (e) {
      state = RefreshState(error: e);
    } on Object {
      state = const RefreshState(error: SourceException(SourceFailure.format));
    }
  }

  Future<void> refreshGuide(PlaylistSource source) async {
    state = RefreshState(stage: state.stage, guideLoading: true);
    try {
      await _importer.refreshGuide(
        source,
        epgUrl: ref.read(libraryProvider).syncState(source.id).epgUrl,
      );
      ref.read(guideRevisionProvider.notifier).bump();
    } on Object {
      return;
    } finally {
      state = RefreshState(stage: state.stage, error: state.error);
    }
  }
}

final guideRevisionProvider = NotifierProvider<Revision, int>(Revision.new);
final refreshProvider = NotifierProvider<RefreshController, RefreshState>(
  RefreshController.new,
);

final gatewayProvider = Provider<HttpGateway>((ref) {
  final gateway = HttpGateway(
    userAgent: ref.watch(settingsProvider.select((s) => s.userAgent)),
  );
  ref.onDispose(gateway.close);
  return gateway;
});

final xtreamProvider = Provider<XtreamApi?>((ref) {
  final source = ref.watch(sourceProvider);
  return source == null ? null : XtreamApi(source, ref.watch(gatewayProvider));
});

class SystemLanguage extends Notifier<String> {
  @override
  String build() => 'en';

  void set(String code) => state = code;
}

final systemLanguageProvider = NotifierProvider<SystemLanguage, String>(
  SystemLanguage.new,
);
final languageProvider = Provider<String>((ref) {
  final chosen = ref.watch(settingsProvider.select((s) => s.language));
  final code = chosen.isEmpty ? ref.watch(systemLanguageProvider) : chosen;
  return code == 'fr' ? 'fr' : 'en';
});

final tmdbProvider = Provider<TmdbApi>(
  (ref) => TmdbApi(
    key: ref.watch(settingsProvider.select((s) => s.tmdbKey)),
    language: ref.watch(languageProvider) == 'fr' ? 'fr-FR' : 'en-US',
    http: ref.watch(gatewayProvider),
    library: ref.watch(libraryProvider),
  ),
);

abstract final class Playback {
  static bool active = false;
}
