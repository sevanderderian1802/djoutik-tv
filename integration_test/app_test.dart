import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:djoutik_tv/core/state.dart';
import 'package:djoutik_tv/core/sync.dart';
import 'package:djoutik_tv/data/downloads/download_manager.dart';
import 'package:djoutik_tv/domain/models.dart';
import 'package:djoutik_tv/features/player_screen.dart';
import 'package:djoutik_tv/main.dart' as app;
import 'package:djoutik_tv/player/media_kit_engine.dart';
import 'package:djoutik_tv/player/player_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

const server = String.fromEnvironment('SERVER', defaultValue: '10.0.2.2:8899');

class MemorySecrets implements SecretStore {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? _values.remove(key) : _values[key] = value;
}

const profilesOnly = bool.fromEnvironment('PROFILES_ONLY');
late PlayerEngine engine;

PlayerSnapshot get playing => engine.state.value;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  testWidgets(
    'set up, find, watch, resume and download',
    (tester) async {
      final report = FlutterError.onError;
      FlutterError.onError = (details) {
        final where = details.informationCollector
            ?.call()
            .map((n) => n.toStringDeep(minLevel: DiagnosticLevel.info))
            .join('\n');
        debugPrint('LAYOUT ${details.exception}\n$where', wrapWidth: 400);
        report?.call(details);
      };
      addTearDown(() => FlutterError.onError = report);
      bool shown(Finder f) => f.evaluate().isNotEmpty;
      Future<void> until(
        String what,
        bool Function() ready, {
        int seconds = 25,
      }) async {
        final end = DateTime.now().add(Duration(seconds: seconds));
        while (!ready()) {
          if (DateTime.now().isAfter(end)) {
            fail(
              'Timed out: $what. Player open: ${shown(find.byType(PlayerScreen))}, '
              'playing: ${playing.playing}, at ${playing.position} of '
              '${playing.duration}, buffering: ${playing.buffering}, '
              'completed: ${playing.completed}, error: ${playing.error}',
            );
          }
          await tester.pump(const Duration(milliseconds: 100));
        }
        debugPrint('STEP ok: $what');
      }

      Future<void> reach(Finder f, String what) async {
        final patience = DateTime.now().add(const Duration(seconds: 4));
        final end = DateTime.now().add(const Duration(seconds: 25));
        while (!shown(f.hitTestable())) {
          if (DateTime.now().isAfter(end)) fail('Timed out: $what');
          if (DateTime.now().isAfter(patience)) {
            if (shown(f)) {
              await Scrollable.ensureVisible(
                f.evaluate().first,
                alignment: 0.5,
              );
            } else {
              final view =
                  tester.view.physicalSize / tester.view.devicePixelRatio;
              await tester.dragFrom(
                Offset(view.width * 0.6, view.height * 0.7),
                Offset(0, -view.height * 0.3),
              );
            }
          }
          await tester.pump(const Duration(milliseconds: 150));
        }
        debugPrint('STEP ok: $what');
      }

      Future<void> see(String text) => reach(find.text(text), 'see "$text"');
      Future<void> tap(Finder f, String what) async {
        await reach(f, what);
        await tester.tap(f.hitTestable().first);
        await tester.pump(const Duration(milliseconds: 400));
      }

      Future<void> tapText(String t) => tap(find.text(t), 'tap "$t"');
      Future<void> plays(String what) => until(
        '$what plays',
        () =>
            playing.duration > Duration.zero &&
            playing.playing &&
            playing.position > const Duration(milliseconds: 500),
      );
      Future<void> controls() async {
        for (var i = 0; i < 5; i++) {
          if (shown(find.byTooltip('Back').hitTestable())) return;
          await tester.tapAt(const Offset(200, 120));
          await tester.pump(const Duration(milliseconds: 600));
        }
      }

      Future<void> switchProfile() async {
        final avatar = find.byTooltip('Switch profile');
        for (var i = 0; i < 9 && !shown(avatar.hitTestable()); i++) {
          await tester.dragFrom(
            tester.getCenter(find.byType(CustomScrollView).hitTestable().first),
            const Offset(0, 300),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }
        await tap(avatar, 'switch profile');
      }

      Future<void> leave() async {
        await controls();
        await tap(find.byTooltip('Back'), 'leave player');
        await until('player closed', () => !shown(find.byType(PlayerScreen)));
        await tester.pump(const Duration(milliseconds: 600));
      }

      final dir = await getApplicationSupportDirectory();
      final path = '${dir.path}/integration.db';
      for (final suffix in ['', '-wal', '-shm']) {
        final f = File('$path$suffix');
        if (f.existsSync()) f.deleteSync();
      }
      final boot = await Boot.load(
        databasePath: path,
        secrets: MemorySecrets(),
      );
      final container = ProviderContainer(
        overrides: [
          bootProvider.overrideWithValue(boot),
          syncRemoteProvider.overrideWithValue(null),
          engineFactoryProvider.overrideWithValue(
            (options) => engine = MediaKitEngine(options),
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const app.DjoutikApp(),
        ),
      );

      await see('Add playlist');
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), server);
      await tester.enterText(fields.at(1), 'demo');
      await tester.enterText(fields.at(2), 's3cret');
      await tapText('Add playlist');
      await tapText('Add profile');
      await tester.enterText(find.byType(TextField), 'Test');
      await tapText('Save');
      await tapText('Test');
      await see('What do you like?');

      if (!profilesOnly) {
        await tapText('Search');
        await tester.enterText(find.byType(TextField), 'big buk buny');
        await until(
          'typo still finds the movie',
          () => shown(find.text('Big Buck Bunny').hitTestable()),
        );
        await tapText('Big Buck Bunny');
        await tapText('Play');
        await plays('movie');
        expect(playing.audio.length, 2);
        expect(playing.subtitles.length, 2);
        await controls();
        await tapText('Audio & subtitles');
        await tapText('French · Français');
        await until(
          'French audio selected',
          () => playing.audioId == playing.audio.last.id,
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pump(const Duration(milliseconds: 600));
        await engine.seek(const Duration(seconds: 60));
        await until(
          'seek to one minute',
          () =>
              playing.position > const Duration(seconds: 61) &&
              playing.position < const Duration(seconds: 80),
        );
        await leave();
        await see('Resume');
        await tapText('Resume');
        await until(
          'resumes near one minute',
          () =>
              playing.playing && playing.position > const Duration(seconds: 58),
        );
        await until(
          'French remembered',
          () => playing.audioId == playing.audio.last.id,
        );
        await leave();

        await tapText('Download');
        if (Platform.isAndroid) {
          debugPrint('STEP notification prompt may be showing');
        }
        await until(
          'download completes',
          () => container.read(downloadsProvider).any((d) => d.complete),
          seconds: 90,
        );
        final file = File(container.read(downloadsProvider).first.path);
        expect(file.lengthSync(), greaterThan(30000000));
        await tester.pageBack();
        await tester.pump(const Duration(milliseconds: 600));

        await tapText('Home');
        await see('Continue watching');
        for (var i = 0; i < 6; i++) {
          await tester.dragFrom(
            tester.getCenter(find.byType(CustomScrollView).hitTestable().first),
            const Offset(0, -300),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }
        for (var i = 0; i < 9; i++) {
          await tester.dragFrom(
            tester.getCenter(find.byType(CustomScrollView).hitTestable().first),
            const Offset(0, 300),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }
        await tapText('TV shows');
        await until('see poster', () => shown(find.text('Pioneer One')));
        await tester.tapAt(tester.getCenter(find.text('Pioneer One').first));
        await tester.pump(const Duration(milliseconds: 600));
        await tap(find.textContaining('Play S1 E1'), 'play first episode');
        await plays('episode 1');
        await engine.seek(playing.duration - const Duration(seconds: 4));
        await until(
          'countdown to next episode',
          () => shown(find.textContaining('Next episode in')),
        );
        await tapText('Play now');
        await until(
          'episode 2 opens',
          () => shown(find.textContaining('S1 E2')),
        );
        await until(
          'episode 2 plays',
          () =>
              playing.playing &&
              playing.position > const Duration(milliseconds: 500) &&
              playing.position < const Duration(seconds: 30),
        );
        await leave();
        await see('Cast');
        await see('James Rich');
        await tester.dragUntilVisible(
          find.text('Season 1').hitTestable(),
          find.byType(CustomScrollView).last,
          const Offset(0, -250),
        );
        await see('Season 1');
        await see('More Like This');
        await tester.pageBack();
        await tester.pump(const Duration(milliseconds: 600));

        await tapText('Live');
        await tap(find.byTooltip('Add favorite'), 'favorite a channel');
        await tapText('TF1');
        await until(
          'channel plays',
          () =>
              playing.playing && playing.position > const Duration(seconds: 1),
        );
        await leave();

        final downloads = container.read(downloadsProvider);
        expect(downloads.single.kind, MediaKind.movie);
        await tapText('Downloads');
        await tapText('Big Buck Bunny');
        await plays('downloaded file');
        await leave();
        await container
            .read(downloadsProvider.notifier)
            .remove(downloads.single.id);
        expect(file.existsSync(), isFalse);
        await tapText('Home');
      }

      await switchProfile();
      await tapText('Add profile');
      await see('None for now');
      await tester.enterText(find.byType(TextField).hitTestable(), 'Guest');
      await tapText('Save');
      await tapText('Guest');
      await see('Which source should Guest use?');
      await tapText('10.0.2.2');
      await see('What do you like?');
      expect(find.text('Continue watching'), findsNothing);

      await switchProfile();
      await tapText('Add profile');
      await tester.enterText(find.byType(TextField).hitTestable(), 'Other');
      await tapText('Save');
      await tapText('Other');
      await tapText('Add a source');
      await see('M3U link');
      final other = find.byType(TextField);
      await tester.enterText(other.at(0), server);
      await tester.enterText(other.at(1), 'demo2');
      await tester.enterText(other.at(2), 's3cret');
      await tapText('Add playlist');
      await see('What do you like?');
      Future<List<String>> films() async {
        final id = container.read(sourceProvider)!.id;
        return [
          for (final i
              in container.read(libraryProvider).titles(id, MediaKind.movie))
            i.cleanTitle,
        ];
      }

      expect(await films(), ['Second Source Film']);
      expect(container.read(sourcesProvider).all, hasLength(2));
      await switchProfile();
      await tapText('Test');
      if (!profilesOnly) await see('Continue watching');
      expect(await films(), contains('Big Buck Bunny'));
      expect(await films(), isNot(contains('Second Source Film')));
      await tester.pump(const Duration(seconds: 3));
      expect(
        (await FileDownloader().database.allRecords()).map((r) => r.status),
        isEmpty,
      );
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
