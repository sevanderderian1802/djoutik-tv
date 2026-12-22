import 'dart:async';

import '../domain/models.dart';
import 'library.dart';
import 'net/http_gateway.dart';

class MetadataCollector {
  MetadataCollector({
    required this.source,
    required this.library,
    required this.fetch,
    required this.mayRun,
    required this.unmetered,
    required this.onProgress,
    this.pause = const Duration(milliseconds: 220),
    this.idle = const Duration(seconds: 5),
    this.dailyLimit = 5000,
  });

  final String source;
  final Library library;
  final Future<TitleMetadata> Function(CatalogItem) fetch;
  final bool Function() mayRun;
  final Future<bool> Function() unmetered;
  final void Function() onProgress;
  final Duration pause;
  final Duration idle;
  final int dailyLimit;

  static const _parallel = 2;
  static const _batch = 10;

  final _failed = <String>{};
  final _focus = <CatalogItem>[];
  bool _stopped = false;

  void focus(CatalogItem item) {
    if (item.kind != MediaKind.movie) return;
    _focus.insertAll(0, library.missingMetadata(source, near: item, limit: 40));
  }

  void stop() => _stopped = true;

  String get _day {
    final now = DateTime.now();
    return 'collected:$source:${now.year}-${now.month}-${now.day}';
  }

  Future<void> run() async {
    var spent =
        int.tryParse(library.cached(_day, const Duration(days: 2)) ?? '') ?? 0;
    var sinceReport = 0;
    var delay = const Duration(seconds: 10);
    while (!_stopped) {
      if (!mayRun()) {
        await Future<void>.delayed(idle);
        continue;
      }
      final open = await unmetered() && spent < dailyLimit;
      if (_stopped) break;
      final queue = _next(engagedOnly: !open);
      if (queue.isEmpty) {
        if (sinceReport > 0) onProgress();
        sinceReport = 0;
        if (open && _focus.isEmpty) return;
        await Future<void>.delayed(idle * 6);
        continue;
      }
      final found = <(CatalogItem, TitleMetadata)>[];
      var failures = 0;
      Future<void> lane(int offset) async {
        for (var i = offset; i < queue.length; i += _parallel) {
          if (_stopped || !mayRun()) return;
          try {
            found.add((queue[i], await fetch(queue[i])));
          } on SourceException {
            failures++;
            _failed.add(queue[i].key);
          }
          await Future<void>.delayed(pause);
        }
      }

      await Future.wait([for (var i = 0; i < _parallel; i++) lane(i)]);
      if (_stopped) break;
      if (found.isNotEmpty) {
        library
          ..saveMetadata(found)
          ..cache(_day, '${spent += found.length}');
        sinceReport += found.length;
        delay = const Duration(seconds: 10);
      }
      if (failures > found.length) {
        await Future<void>.delayed(delay);
        if (delay < const Duration(minutes: 10)) delay *= 2;
      }
      if (sinceReport >= 150) {
        sinceReport = 0;
        onProgress();
      }
    }
  }

  List<CatalogItem> _next({required bool engagedOnly}) {
    bool wanted(CatalogItem i) => !_failed.contains(i.key);
    if (!engagedOnly) {
      _focus.removeWhere(
        (i) => !wanted(i) || (library.metadata(i)?.complete ?? false),
      );
      if (_focus.isNotEmpty) return _focus.take(_batch).toList();
    }
    return library
        .missingMetadata(
          source,
          engagedOnly: engagedOnly,
          limit: _batch + _failed.length,
        )
        .where(wanted)
        .take(_batch)
        .toList();
  }
}
