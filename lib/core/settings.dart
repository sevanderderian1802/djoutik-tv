import 'dart:convert';

import '../data/net/http_gateway.dart';

enum AutoplayScope { off, season, series }

enum GuideMode { channels, grid, columns }

enum ExternalPlayer { none, vlc, system }

class Settings {
  const Settings({
    this.language = '',
    this.tmdbKey = '',
    this.userAgent = HttpGateway.defaultUserAgent,
    this.refreshDays = 1,
    this.guideEnabled = true,
    this.guideMode = GuideMode.channels,
    this.autoplay = AutoplayScope.series,
    this.audioLanguage = '',
    this.subtitleLanguage = '',
    this.subtitlesOn = false,
    this.subtitleSize = 1,
    this.bufferSeconds = 0,
    this.hardwareDecoding = true,
    this.externalPlayer = ExternalPlayer.none,
    this.wifiOnlyDownloads = true,
    this.fillScreen = false,
    this.mergeCategories = true,
  });

  final String language;
  final String tmdbKey;
  final String userAgent;
  final int refreshDays;
  final bool guideEnabled;
  final GuideMode guideMode;
  final AutoplayScope autoplay;
  final String audioLanguage;
  final String subtitleLanguage;
  final bool subtitlesOn;
  final double subtitleSize;
  final int bufferSeconds;
  final bool hardwareDecoding;
  final ExternalPlayer externalPlayer;
  final bool wifiOnlyDownloads;
  final bool fillScreen;
  final bool mergeCategories;

  Settings copyWith({
    String? language,
    String? tmdbKey,
    String? userAgent,
    int? refreshDays,
    bool? guideEnabled,
    GuideMode? guideMode,
    AutoplayScope? autoplay,
    String? audioLanguage,
    String? subtitleLanguage,
    bool? subtitlesOn,
    double? subtitleSize,
    int? bufferSeconds,
    bool? hardwareDecoding,
    ExternalPlayer? externalPlayer,
    bool? wifiOnlyDownloads,
    bool? fillScreen,
    bool? mergeCategories,
  }) => Settings(
    language: language ?? this.language,
    tmdbKey: tmdbKey ?? this.tmdbKey,
    userAgent: userAgent ?? this.userAgent,
    refreshDays: refreshDays ?? this.refreshDays,
    guideEnabled: guideEnabled ?? this.guideEnabled,
    guideMode: guideMode ?? this.guideMode,
    autoplay: autoplay ?? this.autoplay,
    audioLanguage: audioLanguage ?? this.audioLanguage,
    subtitleLanguage: subtitleLanguage ?? this.subtitleLanguage,
    subtitlesOn: subtitlesOn ?? this.subtitlesOn,
    subtitleSize: subtitleSize ?? this.subtitleSize,
    bufferSeconds: bufferSeconds ?? this.bufferSeconds,
    hardwareDecoding: hardwareDecoding ?? this.hardwareDecoding,
    externalPlayer: externalPlayer ?? this.externalPlayer,
    wifiOnlyDownloads: wifiOnlyDownloads ?? this.wifiOnlyDownloads,
    fillScreen: fillScreen ?? this.fillScreen,
    mergeCategories: mergeCategories ?? this.mergeCategories,
  );

  String encode() => jsonEncode({
    'language': language,
    'tmdbKey': tmdbKey,
    'userAgent': userAgent,
    'refreshDays': refreshDays,
    'guideEnabled': guideEnabled,
    'guideMode': guideMode.name,
    'autoplay': autoplay.name,
    'audioLanguage': audioLanguage,
    'subtitleLanguage': subtitleLanguage,
    'subtitlesOn': subtitlesOn,
    'subtitleSize': subtitleSize,
    'bufferSeconds': bufferSeconds,
    'hardwareDecoding': hardwareDecoding,
    'externalPlayer': externalPlayer.name,
    'wifiOnlyDownloads': wifiOnlyDownloads,
    'fillScreen': fillScreen,
    'mergeCategories': mergeCategories,
  });

  static const _shared = [
    'language',
    'tmdbKey',
    'refreshDays',
    'guideEnabled',
    'autoplay',
    'audioLanguage',
    'subtitleLanguage',
    'subtitlesOn',
  ];

  Map<String, String> get shared {
    final all = jsonDecode(encode()) as Map<String, dynamic>;
    return {for (final name in _shared) name: jsonEncode(all[name])};
  }

  Settings withShared(Map<String, String> values) {
    final all = jsonDecode(encode()) as Map<String, dynamic>;
    for (final name in _shared) {
      if (values[name] case final value?) all[name] = jsonDecode(value);
    }
    return decode(jsonEncode(all));
  }

  static Settings decode(String? raw) {
    const d = Settings();
    if (raw == null) return d;
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(raw) as Map<String, dynamic>;
    } on FormatException {
      return d;
    }
    T named<T extends Enum>(List<T> values, String key, T fallback) =>
        values.where((v) => v.name == j[key]).firstOrNull ?? fallback;
    return Settings(
      language: j['language'] as String? ?? d.language,
      tmdbKey: j['tmdbKey'] as String? ?? d.tmdbKey,
      userAgent: j['userAgent'] as String? ?? d.userAgent,
      refreshDays: j['refreshDays'] as int? ?? d.refreshDays,
      guideEnabled: j['guideEnabled'] as bool? ?? d.guideEnabled,
      guideMode: named(GuideMode.values, 'guideMode', d.guideMode),
      autoplay: named(AutoplayScope.values, 'autoplay', d.autoplay),
      audioLanguage: j['audioLanguage'] as String? ?? d.audioLanguage,
      subtitleLanguage: j['subtitleLanguage'] as String? ?? d.subtitleLanguage,
      subtitlesOn: j['subtitlesOn'] as bool? ?? d.subtitlesOn,
      subtitleSize: (j['subtitleSize'] as num?)?.toDouble() ?? d.subtitleSize,
      bufferSeconds: j['bufferSeconds'] as int? ?? d.bufferSeconds,
      hardwareDecoding: j['hardwareDecoding'] as bool? ?? d.hardwareDecoding,
      externalPlayer: named(
        ExternalPlayer.values,
        'externalPlayer',
        d.externalPlayer,
      ),
      wifiOnlyDownloads: j['wifiOnlyDownloads'] as bool? ?? d.wifiOnlyDownloads,
      fillScreen: j['fillScreen'] as bool? ?? d.fillScreen,
      mergeCategories: j['mergeCategories'] as bool? ?? d.mergeCategories,
    );
  }
}
