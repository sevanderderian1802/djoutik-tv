import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/state.dart';
import '../../domain/models.dart';
import '../library.dart';

String safeFileName(String value) {
  final cleaned = value
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[.\s]+'), '')
      .trim();
  if (cleaned.isEmpty) return 'video';
  return cleaned.length > 100 ? cleaned.substring(0, 100).trim() : cleaned;
}

String downloadId(CatalogItem item, {Episode? episode}) => episode == null
    ? item.key
    : '${item.key}:${episode.season}:${episode.number}';

Future<void> forgetFinishedDownloads() async {
  final database = FileDownloader().database;
  await database.deleteRecordsWithIds([
    for (final record in await database.allRecords())
      if (record.status.isFinalState) record.taskId,
  ]);
}

class DownloadManager extends Notifier<List<DownloadEntry>> {
  StreamSubscription<TaskUpdate>? _subscription;
  final _lastWrite = <String, DateTime>{};
  final _paused = <String, DownloadTask>{};
  final _heldForPlayback = <String>{};

  Library get _library => ref.read(libraryProvider);

  @override
  List<DownloadEntry> build() {
    ref.onDispose(() => _subscription?.cancel());
    return ref.watch(libraryProvider).downloads();
  }

  Future<void> start({required String title, required String done}) async {
    if (_subscription != null) return;
    final downloader = FileDownloader();
    _subscription = downloader.updates.listen(_onUpdate);
    await downloader.configure(
      globalConfig: [
        (Config.holdingQueue, (1, null, null)),
        (Config.requestTimeout, const Duration(seconds: 60)),
      ],
      androidConfig: [(Config.runInForeground, Config.always)],
    );
    downloader.configureNotification(
      running: TaskNotification(title, '{displayName} · {progress}'),
      complete: TaskNotification(done, '{displayName}'),
      progressBar: true,
    );
    await downloader.start();
    for (final entry in state) {
      if (entry.complete && !File(entry.path).existsSync()) {
        _library.updateDownload(entry.id, status: 'missing');
      }
    }
    _reload();
  }

  void _reload() => state = _library.downloads();

  DownloadEntry? entry(String id) => state.where((d) => d.id == id).firstOrNull;

  void _onUpdate(TaskUpdate update) {
    final id = update.task.metaData;
    final known = entry(id);
    if (known == null) return;
    switch (update) {
      case TaskStatusUpdate(:final status):
        if (status.isFinalState) {
          Timer(
            const Duration(seconds: 2),
            () => unawaited(forgetFinishedDownloads()),
          );
        }
        if (status == TaskStatus.canceled) return;
        final name = switch (status) {
          TaskStatus.complete => 'complete',
          TaskStatus.paused => 'paused',
          TaskStatus.failed || TaskStatus.notFound => 'failed',
          TaskStatus.running => 'running',
          _ => 'queued',
        };
        final file = File(known.path);
        final done = name == 'complete';
        _library.updateDownload(
          id,
          status: name,
          progress: done ? 1 : null,
          size: done && file.existsSync() ? file.lengthSync() : null,
        );
        _reload();
      case TaskProgressUpdate(:final progress):
        if (progress < 0) return;
        final now = DateTime.now();
        final last = _lastWrite[id];
        if (last != null && now.difference(last).inMilliseconds < 700) return;
        _lastWrite[id] = now;
        _library.updateDownload(
          id,
          progress: progress,
          size: update.expectedFileSize > 0 ? update.expectedFileSize : null,
        );
        _reload();
    }
  }

  Future<void> add(CatalogItem item, String url, {Episode? episode}) async {
    final id = downloadId(item, episode: episode);
    final existing = entry(id);
    if (existing != null) {
      if (!const {'failed', 'missing'}.contains(existing.status)) return;
      await remove(id);
    }
    await _askToNotify();
    final settings = ref.read(settingsProvider);
    final ext = episode?.extension ?? item.extension ?? 'mp4';
    String two(int v) => v.toString().padLeft(2, '0');
    final marker = episode == null
        ? null
        : 'S${two(episode.season)}E${two(episode.number)}';
    final year = item.year == null ? '' : ' (${item.year})';
    final base = safeFileName(
      marker == null
          ? '${item.cleanTitle}$year'
          : '${item.cleanTitle} $marker ${episode!.title}',
    );
    final folder = episode == null
        ? 'Djoutik TV'
        : 'Djoutik TV/${safeFileName(item.cleanTitle)}';
    final root = Platform.isAndroid
        ? await getExternalStorageDirectory() ??
              await getApplicationDocumentsDirectory()
        : Platform.isMacOS
        ? Directory('${Platform.environment['HOME']}/Movies')
        : await getApplicationDocumentsDirectory();
    final task = DownloadTask(
      url: url,
      filename: '$base.$ext',
      baseDirectory: BaseDirectory.root,
      directory: '${root.path}/$folder',
      headers: {'User-Agent': settings.userAgent},
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 3,
      requiresWiFi: settings.wifiOnlyDownloads,
      metaData: id,
      displayName: marker == null
          ? item.cleanTitle
          : '${item.cleanTitle} $marker',
    );
    _library.saveDownload(
      DownloadEntry(
        id: id,
        kind: item.kind,
        groupId: item.groupId,
        title: item.cleanTitle,
        subtitle: marker == null
            ? null
            : [
                marker,
                if (episode!.title.isNotEmpty) episode.title,
              ].join(' · '),
        season: episode?.season,
        episode: episode?.number,
        image: item.image,
        path: await task.filePath(),
        status: 'queued',
        progress: 0,
        created: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    _reload();
    if (!await FileDownloader().enqueue(task)) {
      _library.updateDownload(id, status: 'failed');
      _reload();
    }
  }

  Future<void> _askToNotify() async {
    final permissions = FileDownloader().permissions;
    const type = PermissionType.notifications;
    if (await permissions.status(type) != PermissionStatus.granted) {
      await permissions.request(type);
    }
  }

  Future<DownloadTask?> _task(String id) async {
    for (final t in await FileDownloader().allTasks()) {
      if (t is DownloadTask && t.metaData == id) return t;
    }
    return null;
  }

  Future<void> pause(String id) async {
    final task = await _task(id);
    if (task != null && await FileDownloader().pause(task)) {
      _paused[id] = task;
    }
  }

  Future<bool> resume(String id) async {
    final task = _paused.remove(id) ?? await _task(id);
    if (task != null && await FileDownloader().resume(task)) return true;
    _library.updateDownload(id, status: 'failed');
    _reload();
    return false;
  }

  Future<void> remove(String id) async {
    final task = _paused.remove(id) ?? await _task(id);
    if (task != null) await FileDownloader().cancel(task);
    final known = entry(id);
    if (known != null) {
      final file = File(known.path);
      if (file.existsSync()) await file.delete();
    }
    _library.deleteDownload(id);
    _reload();
  }

  Future<void> holdForPlayback() async {
    for (final d in state.where((d) => d.status == 'running').toList()) {
      await pause(d.id);
      if (_paused.containsKey(d.id)) _heldForPlayback.add(d.id);
    }
  }

  Future<void> releaseAfterPlayback() async {
    final held = _heldForPlayback.toList();
    _heldForPlayback.clear();
    for (final id in held) {
      if (_paused.containsKey(id)) await resume(id);
    }
  }

  Future<bool> exportCopy(DownloadEntry entry) async {
    final temporary = await getTemporaryDirectory();
    final name = entry.path.split('/').last;
    final copy = await File(entry.path).copy('${temporary.path}/$name');
    try {
      return await FileDownloader().moveFileToSharedStorage(
            copy.path,
            SharedStorage.video,
            directory: 'Djoutik TV',
          ) !=
          null;
    } finally {
      if (copy.existsSync()) await copy.delete();
    }
  }
}

final downloadsProvider =
    NotifierProvider<DownloadManager, List<DownloadEntry>>(DownloadManager.new);
