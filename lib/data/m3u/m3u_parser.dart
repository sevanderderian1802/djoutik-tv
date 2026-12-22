import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../domain/models.dart';
import '../../domain/titles.dart';

class M3uCatalog {
  const M3uCatalog({
    required this.items,
    required this.categories,
    required this.episodes,
    this.epgUrl,
  });

  final List<CatalogItem> items;
  final List<Category> categories;
  final Map<String, List<Episode>> episodes;
  final String? epgUrl;
}

final _attribute = RegExp(r'([a-zA-Z0-9_-]+)="([^"]*)"');
final _movieExt = RegExp(
  r'\.(mp4|mkv|avi|mov|m4v|wmv|flv|webm|mpg|mpeg)$',
  caseSensitive: false,
);

String _id(String value) =>
    sha1.convert(utf8.encode(value)).toString().substring(0, 16);

int _titleComma(String line) {
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final c = line.codeUnitAt(i);
    if (c == 0x22) quoted = !quoted;
    if (c == 0x2c && !quoted) return i;
  }
  return -1;
}

class _SeriesDraft {
  _SeriesDraft(this.item);

  final CatalogItem item;
  final Map<String, Episode> episodes = {};
}

M3uCatalog parseM3u(String sourceId, String text) {
  final items = <CatalogItem>[];
  final categories = <String, Category>{};
  final series = <String, _SeriesDraft>{};
  String? epgUrl;
  Map<String, String>? attrs;
  var name = '';
  var group = '';

  String categoryFor(MediaKind kind) {
    final label = group.isEmpty ? 'Other' : group;
    final key = '${kind.name}:$label';
    return categories
        .putIfAbsent(
          key,
          () => Category(
            id: _id(key),
            kind: kind,
            name: label,
            sortOrder: categories.length,
          ),
        )
        .id;
  }

  for (final rawLine in const LineSplitter().convert(text)) {
    final line = rawLine.replaceFirst('\uFEFF', '').trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTM3U')) {
      final header = {
        for (final m in _attribute.allMatches(line))
          m[1]!.toLowerCase(): m[2]!,
      };
      final url = header['x-tvg-url'] ?? header['url-tvg'];
      if (url != null && url.isNotEmpty) epgUrl = url.split(',').first.trim();
      continue;
    }
    if (line.startsWith('#EXTINF')) {
      final comma = _titleComma(line);
      final head = comma < 0 ? line : line.substring(0, comma);
      attrs = {
        for (final m in _attribute.allMatches(head))
          m[1]!.toLowerCase(): m[2]!.trim(),
      };
      name = comma < 0 ? '' : line.substring(comma + 1).trim();
      if (name.isEmpty) name = attrs['tvg-name'] ?? '';
      group = attrs['group-title'] ?? '';
      continue;
    }
    if (line.startsWith('#EXTGRP:')) {
      if (group.isEmpty) group = line.substring(8).trim();
      continue;
    }
    if (line.startsWith('#') || attrs == null) continue;

    final uri = Uri.tryParse(line);
    final path = uri?.path ?? line;
    if (name.isEmpty) {
      name = uri?.pathSegments.lastOrNull ?? line;
    }
    final declared = (attrs['tvg-content-type'] ?? attrs['tvg-type'] ?? '')
        .toLowerCase();
    final marker = parseEpisode(name);
    final isFile = _movieExt.hasMatch(path);
    final isLive = declared == 'live' || path.contains('/live/');
    final isSeries =
        !isLive &&
        marker != null &&
        (declared.startsWith('serie') ||
            path.contains('/series/') ||
            isFile);
    final kind = isSeries
        ? MediaKind.series
        : !isLive &&
              (declared.startsWith('movie') ||
                  declared == 'vod' ||
                  path.contains('/movie/') ||
                  isFile)
        ? MediaKind.movie
        : MediaKind.channel;
    final isChannel = kind == MediaKind.channel;
    final parsed = parseTitle(
      isSeries ? marker.seriesTitle : name,
      channel: isChannel,
    );
    final groupId = groupIdFor(parsed, channel: isChannel);
    final logo = attrs['tvg-logo'];
    final image = logo != null && logo.startsWith('http') ? logo : null;
    final ext = _movieExt.firstMatch(path)?[1]?.toLowerCase();

    CatalogItem build(String id, {String? link}) => CatalogItem(
      sourceId: sourceId,
      kind: kind,
      id: id,
      title: isSeries ? marker.seriesTitle : name,
      cleanTitle: parsed.clean,
      groupId: groupId,
      categoryId: categoryFor(kind),
      image: image,
      year: parsed.year,
      tags: parsed.tags,
      language: parsed.language,
      extension: ext,
      link: link,
      epgChannelId: isChannel && (attrs!['tvg-id'] ?? '').isNotEmpty
          ? attrs['tvg-id']
          : null,
    );

    if (isSeries) {
      final version = '$groupId|${parsed.language ?? ''}|${parsed.tags.join()}';
      final id = _id(version);
      final draft = series.putIfAbsent(id, () => _SeriesDraft(build(id)));
      final after = name.replaceFirst(
        RegExp(r'^.*S\d{1,2}\s?E\d{1,4}\s*[-:.]?\s*', caseSensitive: false),
        '',
      );
      draft.episodes['${marker.season}:${marker.episode}'] = Episode(
        id: _id(line),
        season: marker.season,
        number: marker.episode,
        title: after == name ? '' : after.trim(),
        extension: ext,
        link: line,
        image: image,
      );
    } else {
      items.add(build(_id('$name|$line'), link: line));
    }
    attrs = null;
    name = '';
    group = '';
  }

  final episodes = <String, List<Episode>>{};
  series.forEach((id, draft) {
    items.add(draft.item);
    episodes[id] = draft.episodes.values.toList()
      ..sort(
        (a, b) => a.season != b.season
            ? a.season.compareTo(b.season)
            : a.number.compareTo(b.number),
      );
  });
  return M3uCatalog(
    items: items,
    categories: categories.values.toList(),
    episodes: episodes,
    epgUrl: epgUrl,
  );
}
