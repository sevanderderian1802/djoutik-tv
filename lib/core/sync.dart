import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sync/sync_cipher.dart';
import '../data/sync/sync_engine.dart';
import '../data/sync/sync_remote.dart';
import '../data/sync/sync_store.dart';
import '../domain/models.dart';
import 'state.dart';

final syncRemoteProvider = Provider<SyncRemote?>((ref) {
  if (!SupabaseRemote.configured) return null;
  final remote = SupabaseRemote();
  ref.onDispose(remote.close);
  return remote;
});

class SyncState {
  const SyncState({this.busy = false, this.last, this.failed = false});

  final bool busy;
  final DateTime? last;
  final bool failed;
}

class SyncController extends Notifier<SyncState> with WidgetsBindingObserver {
  static const _sourceKey = 'sync_source';
  static const _refreshEvery = Duration(seconds: 60);
  static const _retryEvery = Duration(minutes: 2);

  Future<void>? _running;
  Timer? _timer;
  DateTime? _tried;
  final _ciphers = <String, SyncCipher>{};

  @override
  SyncState build() {
    WidgetsBinding.instance.addObserver(this);
    ref
      ..onDispose(() {
        WidgetsBinding.instance.removeObserver(this);
        _timer?.cancel();
      })
      ..listen(sourcesProvider, (_, _) => unawaited(sync()));
    _startTimer();
    unawaited(Future.microtask(sync));
    return const SyncState(busy: true);
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _tick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _startTimer();
        unawaited(sync());
      case AppLifecycleState.hidden:
        _timer?.cancel();
        unawaited(sync());
      case _:
        break;
    }
  }

  void _tick() {
    final since = _tried == null
        ? _retryEvery
        : DateTime.now().difference(_tried!);
    if (since >= (state.failed ? _retryEvery : _refreshEvery) ||
        (!state.failed && _hasChanges)) {
      unawaited(sync());
    }
  }

  bool get _hasChanges {
    final store = ref.read(libraryProvider).sync;
    final main = _main();
    return ref
        .read(sourcesProvider)
        .all
        .any(
          (s) => store.hasChanges(
            SyncScope('', SyncCipher.sourceKey(s), shared: s.id == main?.id),
          ),
        );
  }

  PlaylistSource? _main() {
    final preferences = ref.read(bootProvider).preferences;
    final all = ref.read(sourcesProvider);
    final chosen =
        all.all
            .where((s) => s.id == preferences.getString(_sourceKey))
            .firstOrNull ??
        all.active;
    if (chosen != null) {
      unawaited(preferences.setString(_sourceKey, chosen.id));
    }
    return chosen;
  }

  Future<void> sync() =>
      _running ??= _sync().whenComplete(() => _running = null);

  Future<void> _sync() async {
    final remote = ref.read(syncRemoteProvider);
    final main = _main();
    if (remote == null || main == null) {
      state = const SyncState();
      return;
    }
    _tried = DateTime.now();
    state = SyncState(busy: true, last: state.last, failed: state.failed);
    final sources = [
      main,
      for (final s in ref.read(sourcesProvider).all)
        if (s.id != main.id) s,
    ];
    final outcome = SyncOutcome();
    var failed = false;
    for (final source in sources) {
      final identity = SyncCipher.identity(source);
      if (identity == null) continue;
      try {
        final result = await SyncEngine(
          ref.read(libraryProvider).sync,
          remote,
          _ciphers[identity] ??= await SyncCipher.derive(identity),
          source: SyncCipher.sourceKey(source),
          shared: source.id == main.id,
        ).run(mayMerge: !Playback.active);
        outcome.touched.addAll(result.touched);
        outcome.moved.addAll(result.moved);
      } on SyncUnavailable catch (e) {
        debugPrint('$e');
        failed = true;
      }
    }
    _refresh(outcome);
    state = SyncState(
      last: failed ? state.last : DateTime.now(),
      failed: failed,
    );
  }

  void _refresh(SyncOutcome outcome) {
    if (outcome.touched.contains('shared_settings')) {
      ref.read(settingsProvider.notifier).adoptShared();
    }
    if (!Playback.active) _keepProfile();
    if (outcome.touched.isNotEmpty || outcome.moved.isNotEmpty) {
      ref.read(revisionProvider.notifier).bump();
    }
  }

  void _keepProfile() {
    final current = ref.read(profileProvider);
    if (current == null) return;
    final library = ref.read(libraryProvider);
    final all = library.profiles();
    String name(Profile p) => p.name.trim().toLowerCase();
    final match =
        all.where((p) => p.id == current.id).firstOrNull ??
        all
            .where(
              (p) => p.source == current.source && name(p) == name(current),
            )
            .firstOrNull;
    if (match != null && match.id != current.id) {
      library.sync.moveProfile(current.id, match.id);
    }
    if (match == null ||
        match.id != current.id ||
        match.name != current.name ||
        match.color != current.color ||
        match.source != current.source) {
      ref.read(profileProvider.notifier).choose(match);
    }
  }
}

final syncProvider = NotifierProvider<SyncController, SyncState>(
  SyncController.new,
);
