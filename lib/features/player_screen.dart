import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/adaptive.dart';
import '../core/platform.dart';
import '../core/settings.dart';
import '../core/state.dart';
import '../core/tv.dart';
import '../core/ui.dart';
import '../data/library.dart';
import '../domain/models.dart';
import '../player/media_kit_engine.dart';
import '../player/player_engine.dart';
import 'actions.dart';
import 'episode_image.dart';

class PlayRequest {
  const PlayRequest({
    required this.item,
    required this.url,
    required this.title,
    this.subtitle,
    this.episode,
    this.episodes = const [],
    this.channels = const [],
    this.start = Duration.zero,
    this.isLive = false,
    this.isLocal = false,
    this.isReplay = false,
  });

  final CatalogItem item;
  final String url;
  final String title;
  final String? subtitle;
  final Episode? episode;
  final List<Episode> episodes;
  final List<CatalogItem> channels;
  final Duration start;
  final bool isLive;
  final bool isLocal;
  final bool isReplay;
}

typedef EngineFactory = PlayerEngine Function(PlayerOptions options);

final engineFactoryProvider = Provider<EngineFactory>(
  (ref) => MediaKitEngine.new,
);

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({required this.request, super.key});

  final PlayRequest request;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen>
    with WidgetsBindingObserver {
  final _screen = FocusNode();
  final _play = FocusNode();
  late PlayRequest _request = widget.request;
  late final PlayerEngine _engine;
  late final Library _library;
  late final String _profileId;
  Timer? _hide;
  Timer? _save;
  Timer? _retry;
  Timer? _countdown;
  bool _controls = true;
  bool _locked = false;
  bool _fill = false;
  bool? _wide;
  bool _tracksApplied = false;
  bool _pip = false;
  bool _statistics = false;
  bool _ending = false;
  int _retries = 0;
  int? _nextIn;
  double? _dragging;
  int _seekFlash = 0;
  Timer? _seekFlashTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final settings = ref.read(settingsProvider);
    _library = ref.read(libraryProvider);
    _profileId = ref.read(profileProvider)!.id;
    _engine = ref.read(engineFactoryProvider)(
      PlayerOptions(
        userAgent: settings.userAgent,
        hardwareDecoding: settings.hardwareDecoding,
        bufferSeconds: settings.bufferSeconds,
      ),
    );
    _engine.state.addListener(_onState);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    PlatformBridge.onPictureInPicture = (value) {
      if (!mounted) return;
      setState(() => _pip = value);
      if (!value &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
        _saveProgress();
        unawaited(_engine.pause());
      }
    };
    unawaited(PlatformBridge.setPlaying(true));
    Playback.active = true;
    _save = Timer.periodic(const Duration(seconds: 10), (_) => _saveProgress());
    unawaited(_open());
    _scheduleHide();
    _focusControls();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wide = context.wide;
    if (wide == _wide) return;
    _wide = wide;
    _fill = !wide && ref.read(settingsProvider).fillScreen;
    SystemChrome.setPreferredOrientations(
      wide
          ? const []
          : const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ],
    );
  }

  Future<void> _open() async {
    final request = _request;
    _tracksApplied = _ending = true;
    await _engine.open(request.url, start: request.start, live: request.isLive);
    if (!mounted || _request != request) return;
    _tracksApplied = _ending = false;
    _onState();
    await _engine.play();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !_pip) {
      _saveProgress();
      unawaited(_engine.pause());
    }
  }

  void _onState() {
    if (!mounted) return;
    final s = _engine.state.value;
    if (!_tracksApplied && s.audio.isNotEmpty) {
      _tracksApplied = true;
      _applyPreferredTracks(s);
    }
    if (s.playing && !s.buffering && s.position > Duration.zero) _retries = 0;
    if (s.error != null && _retry == null) _scheduleRetry();
    if (_request.isLive && s.completed && _retry == null) _scheduleRetry();
    if (!_request.isLive && s.completed && !_ending) {
      final near =
          s.duration > Duration.zero &&
          s.duration - s.position < const Duration(seconds: 30);
      if (near) {
        _ending = true;
        _saveProgress(finished: true);
        _onFinished();
      }
    }
    setState(() {});
  }

  void _scheduleRetry() {
    if (_retries >= 4) return;
    _retries++;
    final position = _engine.state.value.position;
    _retry = Timer(Duration(seconds: _retries * 2), () {
      _retry = null;
      if (!mounted) return;
      if (!_request.isLive && position > Duration.zero) {
        _request = _copy(start: position);
      }
      unawaited(_open());
    });
  }

  PlayRequest _copy({required Duration start}) => PlayRequest(
    item: _request.item,
    url: _request.url,
    title: _request.title,
    subtitle: _request.subtitle,
    episode: _request.episode,
    episodes: _request.episodes,
    channels: _request.channels,
    start: start,
    isLive: _request.isLive,
    isLocal: _request.isLocal,
    isReplay: _request.isReplay,
  );

  void _applyPreferredTracks(PlayerSnapshot s) {
    final settings = ref.read(settingsProvider);
    MediaTrack? match(List<MediaTrack> tracks, String wanted) => tracks
        .where(
          (t) =>
              t.language != null &&
              canonicalLanguage(t.language!) == canonicalLanguage(wanted),
        )
        .firstOrNull;
    if (settings.audioLanguage.isNotEmpty) {
      final track = match(s.audio, settings.audioLanguage);
      if (track != null) unawaited(_engine.setAudio(track.id));
    }
    if (settings.subtitlesOn) {
      final track = settings.subtitleLanguage.isEmpty
          ? s.subtitles.firstOrNull
          : match(s.subtitles, settings.subtitleLanguage);
      unawaited(_engine.setSubtitle(track?.id));
    } else {
      unawaited(_engine.setSubtitle(null));
    }
  }

  void _saveProgress({bool? finished}) {
    if (_request.isLive || _request.isReplay) return;
    if (_ending && finished != true) return;
    final s = _engine.state.value;
    if (s.duration <= Duration.zero) return;
    if (finished != true && s.position < const Duration(seconds: 5)) return;
    _library.saveProgress(
      _profileId,
      _request.item,
      season: _request.episode?.season,
      episode: _request.episode?.number,
      position: s.position,
      duration: s.duration,
      finished: finished,
    );
  }

  Episode? _neighbour(int step) {
    final current = _request.episode;
    if (current == null) return null;
    final i = _request.episodes.indexWhere(
      (e) => e.season == current.season && e.number == current.number,
    );
    final target = i + step;
    return i < 0 || target < 0 || target >= _request.episodes.length
        ? null
        : _request.episodes[target];
  }

  void _onFinished() {
    final next = _neighbour(1);
    final scope = ref.read(settingsProvider).autoplay;
    final allowed =
        next != null &&
        (scope == AutoplayScope.series ||
            (scope == AutoplayScope.season &&
                next.season == _request.episode!.season));
    if (!allowed) {
      Navigator.of(context).maybePop();
      return;
    }
    _nextIn = 8;
    _countdown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _nextIn = _nextIn! - 1);
      if (_nextIn! <= 0) {
        t.cancel();
        _playEpisode(next);
      }
    });
  }

  void _switchTo(PlayRequest request) {
    _countdown?.cancel();
    _retry?.cancel();
    _retry = null;
    _retries = 0;
    setState(() {
      _nextIn = null;
      _request = request;
    });
    unawaited(_open());
    _show();
  }

  void _playEpisode(Episode e) {
    _saveProgress();
    _switchTo(
      episodeRequest(context, ref, _request.item, e, _request.episodes),
    );
  }

  void _playChannel(CatalogItem channel) {
    final version = preferredVersion(ref, channel);
    _switchTo(
      PlayRequest(
        item: version,
        url: ref.read(xtreamProvider)!.liveUrl(version),
        title: channel.cleanTitle,
        channels: _request.channels,
        isLive: true,
      ),
    );
  }

  void _zap(int step) {
    final list = _request.channels;
    if (list.isEmpty) return;
    final i = list.indexWhere((c) => c.groupId == _request.item.groupId);
    _playChannel(list[(i + step) % list.length]);
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted && _engine.state.value.playing && _dragging == null) {
        setState(() => _controls = false);
        _focusControls();
      }
    });
  }

  void _show() {
    setState(() => _controls = true);
    _focusControls();
    _scheduleHide();
  }

  void _toggle() {
    if (_controls) {
      setState(() => _controls = false);
    } else {
      _show();
    }
  }

  void _togglePlay() {
    final playing = _engine.state.value.playing;
    unawaited(playing ? _engine.pause() : _engine.play());
    unawaited(PlatformBridge.setPlaying(!playing));
    _show();
  }

  void _jump(int seconds) {
    if (_request.isLive) return;
    final s = _engine.state.value;
    var target = s.position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (s.duration > Duration.zero && target > s.duration) {
      target = s.duration - const Duration(seconds: 1);
    }
    unawaited(_engine.seek(target));
    _seekFlashTimer?.cancel();
    setState(
      () => _seekFlash = _seekFlash.sign == seconds.sign
          ? _seekFlash + seconds
          : seconds,
    );
    _seekFlashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _seekFlash = 0);
    });
  }

  KeyEventResult _onRemote(KeyEvent event) {
    final key = event.logicalKey;
    if (_nextIn != null ||
        (_engine.state.value.error != null && _retries >= 4)) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.mediaFastForward) {
      _jump(30);
    } else if (key == LogicalKeyboardKey.mediaRewind) {
      _jump(-30);
    } else if (key == LogicalKeyboardKey.mediaPlayPause ||
        key == LogicalKeyboardKey.mediaPlay ||
        key == LogicalKeyboardKey.mediaPause) {
      _togglePlay();
    } else if (key == LogicalKeyboardKey.channelUp) {
      _zap(1);
    } else if (key == LogicalKeyboardKey.channelDown) {
      _zap(-1);
    } else if (_controls) {
      _scheduleHide();
      return KeyEventResult.ignored;
    } else if (key == LogicalKeyboardKey.arrowRight && !_request.isLive) {
      _jump(event is KeyRepeatEvent ? 30 : 10);
    } else if (key == LogicalKeyboardKey.arrowLeft && !_request.isLive) {
      _jump(event is KeyRepeatEvent ? -30 : -10);
    } else if (key == LogicalKeyboardKey.arrowUp && _request.isLive) {
      _zap(1);
    } else if (key == LogicalKeyboardKey.arrowDown && _request.isLive) {
      _zap(-1);
    } else if (isSelectKey(key) ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      _show();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _focusControls() {
    if (!PlatformBridge.isTv) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (_controls && _nextIn == null) {
        if (_screen.hasPrimaryFocus || !_screen.hasFocus) _play.requestFocus();
      } else if (!_controls) {
        _screen.requestFocus();
      }
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (PlatformBridge.isTv) return _onRemote(event);
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.mediaPlayPause) {
      _togglePlay();
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _jump(10);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _jump(-10);
    } else if (PlatformBridge.supportsFullScreen &&
        key == LogicalKeyboardKey.keyF &&
        event is KeyDownEvent) {
      PlatformBridge.toggleFullScreen();
    } else if (PlatformBridge.supportsFullScreen &&
        key == LogicalKeyboardKey.escape &&
        event is KeyDownEvent) {
      unawaited(_escape());
    } else if (key == LogicalKeyboardKey.channelUp ||
        (_request.isLive && key == LogicalKeyboardKey.arrowUp)) {
      _zap(1);
    } else if (key == LogicalKeyboardKey.channelDown ||
        (_request.isLive && key == LogicalKeyboardKey.arrowDown)) {
      _zap(-1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Future<void> _escape() async {
    if (await PlatformBridge.leaveFullScreen()) return;
    if (mounted) await Navigator.of(context).maybePop();
  }

  void _onHover(PointerHoverEvent event) {
    if (event.delta == Offset.zero) return;
    _controls ? _scheduleHide() : _show();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveProgress();
    for (final t in [_hide, _save, _retry, _countdown, _seekFlashTimer]) {
      t?.cancel();
    }
    PlatformBridge.onPictureInPicture = null;
    unawaited(PlatformBridge.setPlaying(false));
    Playback.active = false;
    _engine.state.removeListener(_onState);
    unawaited(_engine.dispose());
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const []);
    _screen.dispose();
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _engine.state.value;
    final scale = ref.watch(settingsProvider.select((v) => v.subtitleSize));
    final video = _engine.view(fill: _fill, subtitleScale: scale);
    if (_pip) return ColoredBox(color: Colors.black, child: video);
    final failed = s.error != null && _retries >= 4 && _retry == null;
    final fold = context.tabletopFold;
    final height = MediaQuery.sizeOf(context).height;
    return PopScope(
      canPop:
          !(PlatformBridge.isTv && _controls && s.playing && _nextIn == null),
      onPopInvokedWithResult: (popped, _) {
        if (popped) {
          _saveProgress();
        } else {
          setState(() => _controls = false);
          _focusControls();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _screen,
          autofocus: true,
          onKeyEvent: _onKey,
          child: MouseRegion(
            cursor: _controls ? MouseCursor.defer : SystemMouseCursors.none,
            onHover: _onHover,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  right: 0,
                  bottom: fold == null ? 0 : height - fold.top,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      video,
                      _Gestures(
                        onTap: _toggle,
                        onDoubleTapLeft: _locked ? null : () => _jump(-10),
                        onDoubleTapRight: _locked ? null : () => _jump(10),
                        onZap: _locked || !_request.isLive ? null : _zap,
                        onPinch: _locked
                            ? null
                            : (out) => setState(() => _fill = out),
                      ),
                      if (_seekFlash != 0)
                        Align(
                          alignment: Alignment(_seekFlash > 0 ? 0.6 : -0.6, 0),
                          child: Text(
                            '${_seekFlash > 0 ? '+' : '−'}${_seekFlash.abs()} s',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              shadows: [Shadow(blurRadius: 8)],
                            ),
                          ),
                        ),
                      if (s.buffering && !failed && _nextIn == null)
                        const Center(child: CircularProgressIndicator()),
                      if (failed) _failure(),
                      if (_statistics) _StatisticsPanel(engine: _engine),
                      if (_nextIn != null) _nextCard(),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  top: fold?.bottom ?? 0,
                  right: 0,
                  bottom: 0,
                  child: ExcludeFocus(
                    excluding: !_controls && fold == null,
                    child: IgnorePointer(
                      ignoring: !_controls && fold == null,
                      child: AnimatedOpacity(
                        opacity:
                            (_controls || fold != null) &&
                                _nextIn == null &&
                                !failed
                            ? 1
                            : 0,
                        duration: const Duration(milliseconds: 180),
                        child: _locked
                            ? _lockedOverlay()
                            : _overlay(s, tabletop: fold != null),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _failure() => ColoredBox(
    color: Colors.black87,
    child: EmptyState(
      icon: Icons.signal_wifi_bad,
      title: context.tr('This cannot be played', 'Lecture impossible'),
      body: context.tr(
        'Your provider did not send a working stream. Another version may work.',
        'Votre fournisseur n’a pas envoyé de flux valide. Une autre version peut fonctionner.',
      ),
      action: Wrap(
        spacing: 12,
        children: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('Back', 'Retour')),
          ),
          FilledButton(
            onPressed: () {
              setState(() => _retries = 0);
              unawaited(_open());
            },
            child: Text(context.tr('Try again', 'Réessayer')),
          ),
        ],
      ),
    ),
  );

  Widget _nextCard() {
    final next = _neighbour(1)!;
    return ColoredBox(
      color: Colors.black87,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr(
                'Next episode in $_nextIn',
                'Épisode suivant dans $_nextIn',
              ),
              style: const TextStyle(color: Palette.muted),
            ),
            const SizedBox(height: 8),
            if (MediaQuery.sizeOf(context).height >= 340 * context.textGrowth)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    width: 224,
                    height: 126,
                    child: EpisodeImage(
                      series: _request.item,
                      season: next.season,
                      number: next.number,
                      image: next.image,
                    ),
                  ),
                ),
              ),
            Text(
              '${episodeLabel(context, next.season, next.number)}  ${next.title}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(context.tr('Stop here', 'Arrêter ici')),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  autofocus: PlatformBridge.isTv,
                  onPressed: () => _playEpisode(next),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(context.tr('Play now', 'Lire maintenant')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _lockedOverlay() => Align(
    alignment: Alignment.bottomCenter,
    child: SafeArea(
      child: TextButton.icon(
        onPressed: () => setState(() => _locked = false),
        icon: const Icon(Icons.lock),
        label: Text(context.tr('Unlock controls', 'Déverrouiller')),
      ),
    ),
  );

  Widget _overlay(PlayerSnapshot s, {bool tabletop = false}) {
    final live = _request.isLive;
    final now = live
        ? _library.nowPlaying(_request.item.sourceId, _request.item)
        : null;
    final total = s.duration.inMilliseconds.toDouble();
    final position = _dragging ?? s.position.inMilliseconds.toDouble();
    final next = _neighbour(1);
    return GestureDetector(
      onTap: tabletop ? null : _toggle,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tabletop ? Palette.ink : null,
          gradient: tabletop
              ? null
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xCC000000),
                    Color(0x33000000),
                    Color(0x33000000),
                    Color(0xDD000000),
                  ],
                  stops: [0, 0.3, 0.6, 1],
                ),
        ),
        child: SafeArea(
          top: !tabletop,
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: context.tr('Back', 'Retour'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _request.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (_request.subtitle != null || now != null)
                          Text(
                            _request.subtitle ??
                                '${now!.title} · ${clock(now.start)}–${clock(now.stop)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Palette.muted),
                          ),
                      ],
                    ),
                  ),
                  if (PlatformBridge.supportsPictureInPicture)
                    IconButton(
                      tooltip: context.tr('Small window', 'Petite fenêtre'),
                      onPressed: PlatformBridge.enterPictureInPicture,
                      icon: const Icon(Icons.picture_in_picture_alt),
                    ),
                  IconButton(
                    tooltip: _fill
                        ? context.tr('Show whole image', 'Image entière')
                        : context.tr('Fill the screen', 'Remplir l’écran'),
                    onPressed: () {
                      setState(() => _fill = !_fill);
                      if (_wide == true) return;
                      ref
                          .read(settingsProvider.notifier)
                          .update((v) => v.copyWith(fillScreen: _fill));
                    },
                    icon: Icon(
                      _fill
                          ? Icons.fit_screen
                          : PlatformBridge.supportsFullScreen
                          ? Icons.aspect_ratio
                          : Icons.crop_free,
                    ),
                  ),
                  if (PlatformBridge.supportsFullScreen)
                    IconButton(
                      tooltip: context.tr('Full screen (F)', 'Plein écran (F)'),
                      onPressed: PlatformBridge.toggleFullScreen,
                      icon: const Icon(Icons.fullscreen),
                    ),
                ],
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (live && _request.channels.length > 1)
                    _big(
                      Icons.skip_previous_rounded,
                      context.tr('Previous channel', 'Chaîne précédente'),
                      () => _zap(-1),
                    ),
                  if (!live)
                    _big(
                      Icons.replay_10_rounded,
                      context.tr('Back 10 seconds', 'Reculer de 10 secondes'),
                      () => _jump(-10),
                    ),
                  const SizedBox(width: 36),
                  _big(
                    s.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    s.playing
                        ? context.tr('Pause', 'Pause')
                        : context.tr('Play', 'Lecture'),
                    _togglePlay,
                    size: 60,
                    focusNode: _play,
                  ),
                  const SizedBox(width: 36),
                  if (!live)
                    _big(
                      Icons.forward_10_rounded,
                      context.tr(
                        'Forward 10 seconds',
                        'Avancer de 10 secondes',
                      ),
                      () => _jump(10),
                    ),
                  if (live && _request.channels.length > 1)
                    _big(
                      Icons.skip_next_rounded,
                      context.tr('Next channel', 'Chaîne suivante'),
                      () => _zap(1),
                    ),
                ],
              ),
              const Spacer(),
              if (live)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Badge2(context.tr('LIVE', 'DIRECT'), color: Palette.live),
                      const SizedBox(width: 12),
                      if (now != null)
                        Expanded(
                          child: LinearProgressIndicator(
                            value: now.progressAt(DateTime.now()),
                          ),
                        ),
                    ],
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Text(
                        formatDuration(
                          Duration(milliseconds: position.round()),
                        ),
                      ),
                      Expanded(
                        child: ExcludeFocus(
                          excluding: PlatformBridge.isTv,
                          child: Slider(
                            value: position.clamp(0, total <= 0 ? 1 : total),
                            max: total <= 0 ? 1 : total,
                            secondaryTrackValue: s.buffered.inMilliseconds
                                .toDouble()
                                .clamp(0, total <= 0 ? 1 : total),
                            onChanged: total <= 0
                                ? null
                                : (v) => setState(() => _dragging = v),
                            onChangeEnd: (v) {
                              unawaited(
                                _engine.seek(Duration(milliseconds: v.round())),
                              );
                              setState(() => _dragging = null);
                              _scheduleHide();
                            },
                          ),
                        ),
                      ),
                      Text(
                        '-${formatDuration(Duration(milliseconds: (total - position).clamp(0, double.infinity).round()))}',
                      ),
                    ],
                  ),
                ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 4,
                children: [
                  _action(
                    Icons.subtitles_outlined,
                    context.tr('Audio & subtitles', 'Audio et sous-titres'),
                    _openTracks,
                  ),
                  if (!live)
                    _action(
                      Icons.speed,
                      s.speed == 1
                          ? context.tr('Speed', 'Vitesse')
                          : '${s.speed}×',
                      _openSpeed,
                    ),
                  if (_request.episodes.length > 1)
                    _action(
                      Icons.video_library_outlined,
                      context.tr('Episodes', 'Épisodes'),
                      _openEpisodes,
                    ),
                  if (next != null)
                    _action(
                      Icons.skip_next_rounded,
                      context.tr('Next episode', 'Épisode suivant'),
                      () => _playEpisode(next),
                    ),
                  if (_request.channels.isNotEmpty)
                    _action(
                      Icons.list_rounded,
                      context.tr('Channels', 'Chaînes'),
                      _openChannels,
                    ),
                  if (!PlatformBridge.isTv)
                    _action(
                      Icons.lock_open,
                      context.tr('Lock', 'Verrouiller'),
                      () => setState(() => _locked = true),
                    ),
                  _action(
                    Icons.query_stats,
                    context.tr('Statistics', 'Statistiques'),
                    () => setState(() => _statistics = !_statistics),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _big(
    IconData icon,
    String label,
    VoidCallback onTap, {
    double size = 42,
    FocusNode? focusNode,
  }) => IconButton(
    focusNode: focusNode,
    tooltip: label,
    iconSize: size,
    onPressed: onTap,
    icon: Icon(icon),
  );

  Widget _action(IconData icon, String label, VoidCallback onTap) =>
      TextButton.icon(
        onPressed: onTap,
        style: TextButton.styleFrom(foregroundColor: Palette.text),
        icon: Icon(icon, size: 20),
        label: Text(label),
      );

  Future<void> _sheet(Widget Function(BuildContext) builder) async {
    _hide?.cancel();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: 720,
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      builder: (c) => SafeArea(child: builder(c)),
    );
    if (mounted) _scheduleHide();
  }

  String _trackName(MediaTrack t, int index) {
    final language = t.language == null || t.language == 'und'
        ? null
        : context.languageName(t.language!);
    final parts = [
      ?language,
      if (t.title != null && t.title != language) t.title!,
    ];
    return parts.isEmpty
        ? context.tr('Track ${index + 1}', 'Piste ${index + 1}')
        : parts.join(' · ');
  }

  void _openTracks() => _sheet(
    (context) => ValueListenableBuilder(
      valueListenable: _engine.state,
      builder: (context, s, _) {
        final settings = ref.read(settingsProvider.notifier);
        Widget option(String label, bool selected, VoidCallback onTap) =>
            ListTile(
              dense: true,
              leading: Icon(
                Icons.check,
                color: selected ? Palette.text : Colors.transparent,
              ),
              title: Text(label),
              selected: selected,
              selectedColor: Palette.text,
              onTap: onTap,
            );
        Widget heading(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(text, style: Theme.of(context).textTheme.titleMedium),
        );
        final selectedAudio = s.audioId == 'auto'
            ? s.audio.firstOrNull?.id
            : s.audioId;
        return SingleChildScrollView(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading(context.tr('Audio', 'Audio')),
                    for (final (i, t) in s.audio.indexed)
                      option(_trackName(t, i), t.id == selectedAudio, () {
                        unawaited(_engine.setAudio(t.id));
                        if (t.language != null) {
                          settings.update(
                            (v) => v.copyWith(
                              audioLanguage: canonicalLanguage(t.language!),
                            ),
                          );
                        }
                      }),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading(context.tr('Subtitles', 'Sous-titres')),
                    option(
                      context.tr('Off', 'Désactivés'),
                      s.subtitleId == null,
                      () {
                        unawaited(_engine.setSubtitle(null));
                        settings.update((v) => v.copyWith(subtitlesOn: false));
                      },
                    ),
                    for (final (i, t) in s.subtitles.indexed)
                      option(_trackName(t, i), t.id == s.subtitleId, () {
                        unawaited(_engine.setSubtitle(t.id));
                        settings.update(
                          (v) => v.copyWith(
                            subtitlesOn: true,
                            subtitleLanguage: t.language == null
                                ? null
                                : canonicalLanguage(t.language!),
                          ),
                        );
                      }),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          for (final (label, value) in [
                            (context.tr('Small', 'Petit'), 0.75),
                            (context.tr('Normal', 'Normal'), 1.0),
                            (context.tr('Large', 'Grand'), 1.4),
                          ])
                            Consumer(
                              builder: (context, ref, _) => ChoiceChip(
                                label: Text(label),
                                selected:
                                    ref.watch(settingsProvider).subtitleSize ==
                                    value,
                                onSelected: (_) => settings.update(
                                  (v) => v.copyWith(subtitleSize: value),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  void _openSpeed() => _sheet(
    (context) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Wrap(
        spacing: 8,
        children: [
          for (final v in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
            ChoiceChip(
              label: Text('$v×'),
              selected: _engine.state.value.speed == v,
              onSelected: (_) {
                unawaited(_engine.setSpeed(v));
                Navigator.pop(context);
              },
            ),
        ],
      ),
    ),
  );

  void _openEpisodes() => _sheet(
    (context) => ListView(
      shrinkWrap: true,
      children: [
        for (final e in _request.episodes)
          ListTile(
            selected: identical(e, _request.episode),
            title: Text(
              '${episodeLabel(context, e.season, e.number)}  ${e.title}',
            ),
            onTap: () {
              Navigator.pop(context);
              _playEpisode(e);
            },
          ),
      ],
    ),
  );

  void _openChannels() => _sheet(
    (context) => ListView.builder(
      shrinkWrap: true,
      itemCount: _request.channels.length,
      itemBuilder: (context, i) {
        final c = _request.channels[i];
        final now = _library.nowPlaying(c.sourceId, c);
        return ListTile(
          leading: ChannelLogo(c, size: 38),
          title: Text(c.cleanTitle),
          subtitle: now == null ? null : Text(now.title, maxLines: 1),
          selected: c.groupId == _request.item.groupId,
          onTap: () {
            Navigator.pop(context);
            _playChannel(c);
          },
        );
      },
    ),
  );
}

class _Gestures extends StatelessWidget {
  const _Gestures({
    required this.onTap,
    this.onDoubleTapLeft,
    this.onDoubleTapRight,
    this.onZap,
    this.onPinch,
  });

  final VoidCallback onTap;
  final VoidCallback? onDoubleTapLeft;
  final VoidCallback? onDoubleTapRight;
  final void Function(int step)? onZap;
  final void Function(bool out)? onPinch;

  @override
  Widget build(BuildContext context) {
    TapDownDetails? last;
    var scale = 1.0;
    var travel = 0.0;
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onDoubleTapDown: (d) => last = d,
        onDoubleTap: onDoubleTapLeft == null
            ? null
            : () => (last?.localPosition.dx ?? 0) < box.maxWidth / 2
                  ? onDoubleTapLeft!()
                  : onDoubleTapRight!(),
        onScaleStart: (_) {
          scale = 1;
          travel = 0;
        },
        onScaleUpdate: (d) {
          scale = d.scale;
          if (d.pointerCount == 1) travel += d.focalPointDelta.dy;
        },
        onScaleEnd: (_) {
          if (scale > 1.15) onPinch?.call(true);
          if (scale < 0.87) onPinch?.call(false);
          if (scale == 1 && travel.abs() > 80) onZap?.call(travel < 0 ? 1 : -1);
        },
      ),
    );
  }
}

class _StatisticsPanel extends StatefulWidget {
  const _StatisticsPanel({required this.engine});

  final PlayerEngine engine;

  @override
  State<_StatisticsPanel> createState() => _StatisticsPanelState();
}

class _StatisticsPanelState extends State<_StatisticsPanel> {
  Map<String, String> _values = const {};
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _read());
    unawaited(_read());
  }

  Future<void> _read() async {
    final values = await widget.engine.statistics();
    if (mounted) setState(() => _values = values);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: IgnorePointer(
      child: Container(
        margin: const EdgeInsets.fromLTRB(24, 72, 24, 0),
        padding: const EdgeInsets.all(12),
        color: Colors.black54,
        child: Text(
          _values.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
          style: const TextStyle(fontSize: 12, height: 1.5),
        ),
      ),
    ),
  );
}
