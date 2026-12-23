import 'sync_cipher.dart';
import 'sync_remote.dart';
import 'sync_store.dart';

class SyncOutcome {
  final touched = <String>{};
  final moved = <String, String>{};
}

class SyncEngine {
  SyncEngine(
    this.store,
    this.remote,
    this.cipher, {
    required String source,
    required bool shared,
  }) : scope = SyncScope(cipher.space, source, shared: shared);

  final SyncStore store;
  final SyncRemote remote;
  final SyncCipher cipher;
  final SyncScope scope;

  Future<SyncOutcome> run({required bool mayMerge}) async {
    final outcome = SyncOutcome();
    await _pull(outcome);
    if (mayMerge) outcome.moved.addAll(store.mergeSameNames(scope.source));
    if (await _push()) await _pull(outcome);
    return outcome;
  }

  Future<void> _pull(SyncOutcome outcome) async {
    var after = store.cursor(scope);
    while (true) {
      final page = await remote.pull(cipher.space, after);
      if (page.isEmpty) return;
      after = page.last.seq;
      final changes = await cipher.open(page);
      outcome.touched.addAll(store.apply(scope, changes, after));
      if (page.length < SyncRemote.pageSize) return;
    }
  }

  Future<bool> _push() async {
    var conflict = false;
    while (true) {
      final changes = store.changes(scope);
      if (changes.isEmpty) return conflict;
      final accepted = await remote.push(
        cipher.space,
        await cipher.seal(changes),
      );
      final lost = {
        for (final c in changes)
          if (!accepted.contains(cipher.idOf(c.key))) c.key,
      };
      store.sent(changes, lost: lost);
      conflict = conflict || lost.isNotEmpty;
    }
  }
}
