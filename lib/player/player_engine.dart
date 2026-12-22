import 'package:flutter/widgets.dart';

class MediaTrack {
  const MediaTrack({required this.id, this.title, this.language, this.codec});

  final String id;
  final String? title;
  final String? language;
  final String? codec;
}

class PlayerSnapshot {
  const PlayerSnapshot({
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.playing = false,
    this.buffering = true,
    this.completed = false,
    this.speed = 1,
    this.audio = const [],
    this.subtitles = const [],
    this.audioId,
    this.subtitleId,
    this.width,
    this.height,
    this.error,
  });

  final Duration position;
  final Duration duration;
  final Duration buffered;
  final bool playing;
  final bool buffering;
  final bool completed;
  final double speed;
  final List<MediaTrack> audio;
  final List<MediaTrack> subtitles;
  final String? audioId;
  final String? subtitleId;
  final int? width;
  final int? height;
  final String? error;
}

class PlayerOptions {
  const PlayerOptions({
    required this.userAgent,
    this.hardwareDecoding = true,
    this.bufferSeconds = 0,
  });

  final String userAgent;
  final bool hardwareDecoding;
  final int bufferSeconds;
}

abstract interface class PlayerEngine {
  ValueNotifier<PlayerSnapshot> get state;

  Future<void> open(String url, {Duration start, bool live});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> setAudio(String id);
  Future<void> setSubtitle(String? id);
  Future<Map<String, String>> statistics();
  Widget view({required bool fill, required double subtitleScale});
  Future<void> dispose();
}
