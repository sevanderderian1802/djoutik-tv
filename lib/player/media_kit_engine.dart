import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'player_engine.dart';

class MediaKitEngine implements PlayerEngine {
  MediaKitEngine(this.options)
    : _player = Player(
        configuration: PlayerConfiguration(
          bufferSize: options.bufferSeconds > 0
              ? options.bufferSeconds * 2 * 1024 * 1024
              : 64 * 1024 * 1024,
          title: 'Djoutik TV',
        ),
      ) {
    _video = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: options.hardwareDecoding,
      ),
    );
    final s = _player.stream;
    _subscriptions = [
      s.position.listen((_) => _emit()),
      s.duration.listen((_) => _emit()),
      s.buffer.listen((_) => _emit()),
      s.playing.listen((v) {
        if (v) _error = null;
        _emit();
      }),
      s.buffering.listen((_) => _emit()),
      s.completed.listen((_) => _emit()),
      s.rate.listen((_) => _emit()),
      s.tracks.listen((_) => _emit()),
      s.track.listen((_) => _emit()),
      s.width.listen((_) => _emit()),
      s.height.listen((_) => _emit()),
      s.error.listen((e) {
        if (_player.state.duration == Duration.zero &&
            _player.state.width == null) {
          _error = e;
          _emit();
        }
      }),
    ];
  }

  final PlayerOptions options;
  final Player _player;
  late final VideoController _video;
  late final List<StreamSubscription<void>> _subscriptions;
  String? _error;
  bool _disposed = false;

  @override
  final ValueNotifier<PlayerSnapshot> state = ValueNotifier(
    const PlayerSnapshot(),
  );

  static bool _real(String id) => id != 'auto' && id != 'no';

  void _emit() {
    if (_disposed) return;
    final s = _player.state;
    state.value = PlayerSnapshot(
      position: s.position,
      duration: s.duration,
      buffered: s.buffer,
      playing: s.playing,
      buffering: s.buffering,
      completed: s.completed,
      speed: s.rate,
      audio: [
        for (final t in s.tracks.audio)
          if (_real(t.id))
            MediaTrack(
              id: t.id,
              title: t.title,
              language: t.language,
              codec: t.codec,
            ),
      ],
      subtitles: [
        for (final t in s.tracks.subtitle)
          if (_real(t.id))
            MediaTrack(
              id: t.id,
              title: t.title,
              language: t.language,
              codec: t.codec,
            ),
      ],
      audioId: s.track.audio.id,
      subtitleId: s.track.subtitle.id == 'no' ? null : s.track.subtitle.id,
      width: s.width,
      height: s.height,
      error: _error,
    );
  }

  Future<void> _set(String name, String value) async {
    final native = _player.platform;
    if (native is NativePlayer) await native.setProperty(name, value);
  }

  @override
  Future<void> open(
    String url, {
    Duration start = Duration.zero,
    bool live = false,
  }) async {
    _error = null;
    if (options.bufferSeconds > 0) {
      await _set('cache-secs', '${options.bufferSeconds}');
      await _set('demuxer-readahead-secs', '${options.bufferSeconds}');
    }
    await _set('network-timeout', '20');
    await _set(
      'stream-lavf-o',
      live ? 'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5' : '',
    );
    await _player.open(
      Media(
        url,
        httpHeaders: url.startsWith('http')
            ? {'User-Agent': options.userAgent}
            : null,
        start: start > Duration.zero ? start : null,
      ),
    );
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setSpeed(double speed) => _player.setRate(speed);

  @override
  Future<void> setAudio(String id) async {
    final track = _player.state.tracks.audio
        .where((t) => t.id == id)
        .firstOrNull;
    if (track != null) await _player.setAudioTrack(track);
  }

  @override
  Future<void> setSubtitle(String? id) async {
    final track = id == null
        ? SubtitleTrack.no()
        : _player.state.tracks.subtitle.where((t) => t.id == id).firstOrNull;
    if (track != null) await _player.setSubtitleTrack(track);
  }

  @override
  Future<Map<String, String>> statistics() async {
    final native = _player.platform;
    if (native is! NativePlayer) return const {};
    final out = <String, String>{};
    for (final (label, property) in const [
      ('Video', 'video-codec'),
      ('Resolution', 'video-params/w'),
      ('Height', 'video-params/h'),
      ('Frame rate', 'estimated-vf-fps'),
      ('Video bitrate', 'video-bitrate'),
      ('Audio', 'audio-codec'),
      ('Decoder', 'hwdec-current'),
      ('Buffer', 'demuxer-cache-duration'),
      ('Dropped frames', 'frame-drop-count'),
    ]) {
      final value = await native.getProperty(property);
      if (value.isNotEmpty) out[label] = value;
    }
    return out;
  }

  @override
  Widget view({required bool fill, required double subtitleScale}) => Video(
    controller: _video,
    controls: NoVideoControls,
    fit: fill ? BoxFit.cover : BoxFit.contain,
    wakelock: true,
    pauseUponEnteringBackgroundMode: false,
    subtitleViewConfiguration: SubtitleViewConfiguration(
      style: TextStyle(
        fontSize: 34 * subtitleScale,
        height: 1.35,
        color: Colors.white,
        fontWeight: FontWeight.w600,
        shadows: const [
          Shadow(blurRadius: 6),
          Shadow(offset: Offset(1, 1), blurRadius: 2),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
    ),
  );

  @override
  Future<void> dispose() async {
    _disposed = true;
    for (final s in _subscriptions) {
      await s.cancel();
    }
    await _player.dispose();
    state.dispose();
  }
}
