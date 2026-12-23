import 'dart:io';

import 'package:djoutik_tv/data/library.dart';
import 'package:djoutik_tv/data/sync/sync_cipher.dart';
import 'package:djoutik_tv/data/sync/sync_engine.dart';
import 'package:djoutik_tv/data/sync/sync_remote.dart';
import 'package:djoutik_tv/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('two devices meet through the real cloud', () async {
    final cipher = await SyncCipher.derive(
      'test ${DateTime.now().microsecondsSinceEpoch}',
    );
    final remote = SupabaseRemote();
    final dir = Directory.systemTemp.createTempSync('djoutik_cloud');
    try {
      final phone = Library('${dir.path}/phone.db');
      final mac = Library('${dir.path}/mac.db');
      const film = CatalogItem(
        sourceId: 's',
        kind: MediaKind.movie,
        id: '1',
        title: 'Heat',
        cleanTitle: 'Heat',
        groupId: 'heat|1995',
      );
      phone
        ..saveProfile(
          const Profile(id: 'p1', name: 'Test', color: 1, source: 'a'),
        )
        ..setMyList('p1', film, true);
      await SyncEngine(
        phone.sync,
        remote,
        cipher,
        source: 'a',
        shared: true,
      ).run(mayMerge: true);
      await SyncEngine(
        mac.sync,
        remote,
        cipher,
        source: 'a',
        shared: true,
      ).run(mayMerge: true);
      expect(mac.profiles().single.name, 'Test');
      expect(mac.inMyList('p1', film), isTrue);
      mac.setMyList('p1', film, false);
      await SyncEngine(
        mac.sync,
        remote,
        cipher,
        source: 'a',
        shared: true,
      ).run(mayMerge: true);
      await SyncEngine(
        phone.sync,
        remote,
        cipher,
        source: 'a',
        shared: true,
      ).run(mayMerge: true);
      expect(phone.inMyList('p1', film), isFalse);
    } finally {
      await remote.forget(cipher.space);
      remote.close();
      dir.deleteSync(recursive: true);
    }
  }, skip: !SupabaseRemote.configured);
}
