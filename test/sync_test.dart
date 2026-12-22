import 'dart:io';

import 'package:djoutik_tv/core/settings.dart';
import 'package:djoutik_tv/data/library.dart';
import 'package:djoutik_tv/data/sync/sync_cipher.dart';
import 'package:djoutik_tv/data/sync/sync_engine.dart';
import 'package:djoutik_tv/data/sync/sync_remote.dart';
import 'package:djoutik_tv/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'support/downgrade.dart';

class MemoryRemote implements SyncRemote {
  final spaces = <String, Map<String, SyncRecord>>{};
  int seq = 0;
  void Function()? beforePush;

  @override
  Future<List<SyncRecord>> pull(String space, int after) async {
    final rows = [...?spaces[space]?.values]
      ..sort((a, b) => a.seq.compareTo(b.seq));
    return rows.where((r) => r.seq > after).take(SyncRemote.pageSize).toList();
  }

  @override
  Future<Set<String>> push(String space, List<SyncRecord> records) async {
    final hook = beforePush;
    beforePush = null;
    hook?.call();
    final rows = spaces[space] ??= {};
    return {
      for (final r in records)
        if ((rows[r.id]?.updated ?? -1) < r.updated)
          (rows[r.id] = SyncRecord(r.id, r.data, r.updated, ++seq)).id,
    };
  }
}

CatalogItem film(String id, [MediaKind kind = MediaKind.movie]) => CatalogItem(
  sourceId: 's',
  kind: kind,
  id: id,
  title: id,
  cleanTitle: id,
  groupId: id,
);

void main() {
  const login = PlaylistSource(
    id: 'a',
    name: 'x',
    type: SourceType.xtream,
    host: 'http://one.test',
    username: 'someone',
    password: 'private-word',
  );
  late SyncCipher cipher;
  late MemoryRemote remote;
  late Directory dir;
  late Library phone;
  late Library mac;

  setUpAll(() async {
    cipher = await SyncCipher.derive(SyncCipher.identity(login)!);
  });
  setUp(() {
    remote = MemoryRemote();
    dir = Directory.systemTemp.createTempSync('djoutik_sync');
    phone = Library('${dir.path}/phone.db');
    mac = Library('${dir.path}/mac.db');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<SyncOutcome> sync(Library l, {bool mayMerge = true}) =>
      SyncEngine(l.sync, remote, cipher).run(mayMerge: mayMerge);

  void watch(Library l, String profile, String id, int seconds) =>
      l.saveProgress(
        profile,
        film(id),
        position: Duration(seconds: seconds),
        duration: const Duration(hours: 2),
      );

  test('the same login gives the same space on any server address', () async {
    final again = await SyncCipher.derive(
      SyncCipher.identity(
        const PlaylistSource(
          id: 'b',
          name: 'y',
          type: SourceType.xtream,
          host: 'https://two.test',
          username: 'someone ',
          password: 'private-word',
        ),
      )!,
    );
    expect(again.space, cipher.space);
    expect(cipher.space, matches(RegExp(r'^[0-9a-f]{64}$')));
  });

  test('nothing readable reaches the server', () async {
    phone.saveProfile(const Profile(id: 'p1', name: 'Sevan', color: 1));
    phone.setMyList('p1', film('heat|1995'), true);
    await sync(phone);
    final stored = remote.spaces.entries
        .expand(
          (e) => [
            e.key,
            ...e.value.values.expand((r) => [r.id, r.data]),
          ],
        )
        .join(' ');
    expect(remote.spaces.values.single, hasLength(2));
    for (final word in ['Sevan', 'heat', 'my_list', 'someone', 'private']) {
      expect(stored, isNot(contains(word)));
    }
    final other = await SyncCipher.derive('someone else');
    expect(await other.open(remote.spaces.values.single.values.toList()), []);
  });

  test('two devices with their own Sevan become one', () async {
    phone.saveProfile(const Profile(id: 'p1', name: 'Sevan', color: 1));
    mac.saveProfile(const Profile(id: 'p2', name: 'sevan ', color: 2));
    phone.setMyList('p1', film('heat'), true);
    phone.setFeedback('p1', film('dune'), 2);
    mac.setFavorite('p2', 'tf1', true);
    watch(phone, 'p1', 'dune', 600);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    watch(mac, 'p2', 'dune', 900);
    await sync(phone);
    final outcome = await sync(mac);
    await sync(phone);
    expect(outcome.moved, {'p2': 'p1'});
    for (final l in [phone, mac]) {
      expect(l.profiles().single.id, 'p1');
      expect(l.inMyList('p1', film('heat')), isTrue);
      expect(l.feedback('p1', film('dune')), 2);
      expect(l.isFavorite('p1', 'tf1'), isTrue);
      expect(l.progressFor('p1', film('dune')).single.positionMs, 900000);
    }
  });

  test('changes and removals travel both ways', () async {
    phone.saveProfile(const Profile(id: 'p1', name: 'Sevan', color: 1));
    phone.setMyList('p1', film('heat'), true);
    watch(phone, 'p1', 'dune', 600);
    await sync(phone);
    await sync(mac);
    expect(mac.progressFor('p1', film('dune')).single.positionMs, 600000);
    mac.setMyList('p1', film('heat'), false);
    watch(mac, 'p1', 'dune', 1200);
    await sync(mac);
    await sync(phone);
    expect(phone.inMyList('p1', film('heat')), isFalse);
    expect(phone.progressFor('p1', film('dune')).single.positionMs, 1200000);
    expect((await sync(phone)).touched, isEmpty);
    expect((await sync(mac)).touched, isEmpty);
    phone.deleteProfile('p1');
    await sync(phone);
    await sync(mac);
    expect(mac.profiles(), isEmpty);
    expect(mac.progressFor('p1', film('dune')), isEmpty);
  });

  test('a push that loses a race takes the other value', () async {
    phone.saveProfile(const Profile(id: 'p1', name: 'Sevan', color: 1));
    await sync(phone);
    await sync(mac);
    watch(phone, 'p1', 'dune', 600);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    watch(mac, 'p1', 'dune', 900);
    final late = await cipher.seal(mac.sync.changes());
    remote.beforePush = () => remote.push(cipher.space, late);
    await sync(phone);
    expect(phone.progressFor('p1', film('dune')).single.positionMs, 900000);
    await sync(mac);
    expect(mac.progressFor('p1', film('dune')).single.positionMs, 900000);
  });

  test('long histories arrive complete', () async {
    phone.saveProfile(const Profile(id: 'p1', name: 'Sevan', color: 1));
    for (var i = 0; i < 1300; i++) {
      phone.setMyList('p1', film('film $i'), true);
    }
    await sync(phone);
    await sync(mac);
    expect(mac.inMyList('p1', film('film 0')), isTrue);
    expect(mac.inMyList('p1', film('film 1299')), isTrue);
    expect(mac.sync.hasChanges, isFalse);
  });

  test('a new login sends everything to its own space', () async {
    phone.saveProfile(const Profile(id: 'p1', name: 'Sevan', color: 1));
    await sync(phone);
    final next = await SyncCipher.derive('new password');
    await SyncEngine(phone.sync, remote, next).run(mayMerge: true);
    await SyncEngine(mac.sync, remote, next).run(mayMerge: true);
    expect(mac.profiles().single.name, 'Sevan');
  });

  test('data saved before sync existed is sent too', () async {
    final path = '${dir.path}/old.db';
    Library(path)
      ..saveProfile(const Profile(id: 'p1', name: 'Sevan', color: 1))
      ..setMyList('p1', film('heat'), true);
    final raw = sqlite3.open(path);
    removeSyncSchema(raw);
    raw
      ..userVersion = 2
      ..close();
    final old = Library(path);
    expect(old.profiles().single.name, 'Sevan');
    await sync(old);
    await sync(mac);
    expect(mac.inMyList('p1', film('heat')), isTrue);
  });

  test('shared settings leave device settings alone', () {
    const phone = Settings(audioLanguage: 'fr', subtitleSize: 1.4);
    final mac = const Settings(bufferSeconds: 30).withShared(phone.shared);
    expect(mac.audioLanguage, 'fr');
    expect(mac.bufferSeconds, 30);
    expect(mac.subtitleSize, 1);
  });
}
