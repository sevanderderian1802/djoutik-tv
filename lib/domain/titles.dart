class ParsedTitle {
  const ParsedTitle({
    required this.clean,
    required this.normalized,
    this.year,
    this.tags = const [],
    this.language,
  });

  final String clean;
  final String normalized;
  final int? year;
  final List<String> tags;
  final String? language;
}

class EpisodeMarker {
  const EpisodeMarker(this.seriesTitle, this.season, this.episode);

  final String seriesTitle;
  final int season;
  final int episode;
}

const _tagNames =
    r'DOLBY VISION|DOLBY ATMOS|FULL HD|HDR10\+|HDR10|HDR|SDR|HEVC|H\.?265|H\.?264|X265|X264|IMAX|FHD|UHD|QHD|4K|8K|2160P|1080P|720P|480P|RAW|BKP|LOW|HD|SD|DV|VOSTFR|TRUEFRENCH|MULTI|VFF|VFQ|VOF|VF|VO';

final _tag = RegExp(
  '(?<![\\w])(?:$_tagNames)(?![\\w])\\+*',
  caseSensitive: false,
);
final _bracket = RegExp(r'\(([^)]*)\)|\[([^\]]*)\]');
final _pipePrefix = RegExp(r'^\s*[|┃]\s*([^|┃]{1,12}?)\s*[|┃]\s*');
final _dashPrefix = RegExp(r'^\s*([A-Z]{2,3})\s*(?:[|┃:]|-\s|\s-)\s*');
final _pipeSuffix = RegExp(r'\s*[|┃]\s*([A-Z]{2,3})\s*[|┃]?\s*$');
final _dashSuffix = RegExp(r'\s+-\s*([A-Z]{2})\s*$');
final _yearSuffix = RegExp(r'^(.*\S)\s*[-–,]?\s+((?:19|20)\d{2})\s*$');
final _year = RegExp(r'^(?:19|20)\d{2}$');
final _symbols = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
final _decor = RegExp(
  r'[\u2580-\u25FF\u2600-\u27BF\uFE0F]|[\u1D2C-\u1D6A\u02B0-\u02B8]',
);
final _spaces = RegExp(r'\s+');
final _emptyBrackets = RegExp(r'\(\s*\)|\[\s*\]');
final _edges = RegExp(r'^[\s\-–_|:.,]+|[\s\-–_|:,]+$');

const _languages = {
  'FR',
  'EN',
  'US',
  'UK',
  'GB',
  'DE',
  'ES',
  'IT',
  'PT',
  'BR',
  'NL',
  'BE',
  'CH',
  'CA',
  'QC',
  'AR',
  'TR',
  'RU',
  'PL',
  'RO',
  'GR',
  'AM',
  'IN',
  'IR',
  'AL',
  'SE',
  'NO',
  'DK',
  'FI',
  'HU',
  'CZ',
  'BG',
  'UA',
  'JP',
  'KR',
  'CN',
  'LAT',
  'AF',
  'MA',
  'DZ',
  'TN',
  'EX',
  'YU',
  'RS',
  'HR',
  'PK',
  'VOD',
  'ENG',
  'FRA',
  'ESP',
  'GER',
  'ITA',
};

ParsedTitle parseTitle(String raw, {bool channel = false}) {
  final original = raw.trim();
  var text = original.replaceAll(_decor, ' ');
  String? language;
  int? year;
  final tags = <String>[];

  void addTags(String value) {
    for (final m in _tag.allMatches(value)) {
      final tag = _canonicalTag(m[0]!);
      if (!tags.contains(tag)) tags.add(tag);
    }
  }

  void tryStrip(RegExp pattern, {bool prefix = false}) {
    final m = pattern.firstMatch(text);
    if (m == null) return;
    final code = m[1]!.trim().toUpperCase();
    final rest = prefix ? text.substring(m.end) : text.substring(0, m.start);
    if (rest.replaceAll(_symbols, '').isEmpty) return;
    final isTag = _tag.hasMatch(code);
    final lead = code.split(RegExp(r'[\s-]')).first;
    if (_languages.contains(lead)) {
      language ??= lead == 'VOD' ? null : lead;
    } else if (!isTag && !identical(pattern, _pipePrefix)) {
      return;
    }
    addTags(code);
    text = rest;
  }

  tryStrip(_pipePrefix, prefix: true);
  tryStrip(_dashPrefix, prefix: true);
  tryStrip(_pipeSuffix);
  tryStrip(_dashSuffix);

  text = text.replaceAllMapped(_bracket, (m) {
    final inner = (m[1] ?? m[2] ?? '').trim();
    if (_year.hasMatch(inner)) {
      year ??= int.parse(inner);
      return ' ';
    }
    final upper = inner.toUpperCase();
    if (_languages.contains(upper)) {
      language ??= upper;
      return ' ';
    }
    final before = tags.length;
    addTags(inner);
    if (tags.length > before || _tag.hasMatch(inner)) return ' ';
    return channel || inner.isEmpty ? ' ' : m[0]!;
  });

  final untagged = text.replaceAll(_tag, ' ');
  if (untagged.replaceAll(_symbols, '').isNotEmpty) {
    addTags(text);
    text = untagged;
  }

  text = _tidy(text);
  if (!channel) {
    final m = _yearSuffix.firstMatch(text);
    if (m != null && m[1]!.replaceAll(_symbols, '').isNotEmpty) {
      year ??= int.parse(m[2]!);
      if (year == int.parse(m[2]!)) text = _tidy(m[1]!);
    }
  }
  if (text.replaceAll(_symbols, '').isEmpty) {
    text = _tidy(original);
    if (text.isEmpty) text = original;
  }
  return ParsedTitle(
    clean: text,
    normalized: normalizeText(text),
    year: year,
    tags: tags,
    language: language,
  );
}

String _tidy(String value) => value
    .replaceAll(_emptyBrackets, ' ')
    .replaceAll(_spaces, ' ')
    .replaceAll(_edges, '')
    .trim();

String _canonicalTag(String value) {
  final v = value.toUpperCase().replaceAll(RegExp(r'\++$'), '');
  return switch (v) {
    'UHD' || '2160P' => '4K',
    'FHD' || 'FULL HD' || '1080P' => 'Full HD',
    '720P' => 'HD',
    '480P' => 'SD',
    'H265' || 'H.265' || 'X265' => 'HEVC',
    'H264' || 'H.264' || 'X264' => 'H264',
    'DV' || 'DOLBY VISION' => 'Dolby Vision',
    'DOLBY ATMOS' => 'Dolby Atmos',
    'HDR10' => value.endsWith('+') ? 'HDR10+' : 'HDR10',
    'VFF' || 'TRUEFRENCH' || 'VOF' => 'VF',
    _ => v,
  };
}

final _seasonEpisode = RegExp(
  r'^(.*?)[\s_.\-]*(?:S\s?(\d{1,2})[\s_.\-]*E[P]?\s?(\d{1,4})|(\d{1,2})x(\d{2,3}))\b',
  caseSensitive: false,
);

EpisodeMarker? parseEpisode(String raw) {
  final m = _seasonEpisode.firstMatch(raw);
  if (m == null) return null;
  final title = m[1]!.trim();
  if (title.isEmpty) return null;
  return EpisodeMarker(
    title,
    int.parse(m[2] ?? m[4]!),
    int.parse(m[3] ?? m[5]!),
  );
}

const _accents = {
  'a': 'àáâãäåāăą',
  'c': 'çćčĉċ',
  'd': 'ďđð',
  'e': 'èéêëēėęěĕ',
  'g': 'ğģĝġ',
  'h': 'ĥħ',
  'i': 'ìíîïīįıĩ',
  'j': 'ĵ',
  'k': 'ķ',
  'l': 'łļľĺ',
  'n': 'ñńņň',
  'o': 'òóôõöøōőŏ',
  'r': 'ŕřŗ',
  's': 'śšşșŝ',
  't': 'ťţțŧ',
  'u': 'ùúûüūůűųũŭ',
  'w': 'ŵ',
  'y': 'ýÿŷ',
  'z': 'žźż',
};

final Map<int, int> _fold = {
  for (final e in _accents.entries)
    for (final rune in e.value.runes) rune: e.key.codeUnitAt(0),
};

final _elision = RegExp(
  r"(?<![\p{L}\p{N}])(l|d|j|m|t|s|n|c|qu|jusqu|lorsqu|puisqu)['’`](?=\p{L})",
  unicode: true,
);
final _apostrophe = RegExp("['’`]");

String normalizeText(String input) {
  final lower = input
      .toLowerCase()
      .replaceAll('œ', 'oe')
      .replaceAll('æ', 'ae')
      .replaceAll('ß', 'ss')
      .replaceAll('&', ' and ')
      .replaceAll(RegExp('[\u0300-\u036f]'), '')
      .replaceAllMapped(_elision, (m) => '${m[1]} ')
      .replaceAll(_apostrophe, '');
  final folded = String.fromCharCodes(lower.runes.map((r) => _fold[r] ?? r));
  return folded.replaceAll(_symbols, ' ').trim();
}

String groupIdFor(ParsedTitle title, {int? tmdbId, bool channel = false}) {
  if (tmdbId != null && tmdbId > 0) return 'tmdb-$tmdbId';
  final base = title.normalized.isEmpty
      ? title.clean.toLowerCase()
      : title.normalized;
  if (channel) return '$base|${title.language ?? ''}';
  return '$base|${title.year ?? ''}';
}
