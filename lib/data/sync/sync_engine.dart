import 'sync_cipher.dart';
import 'sync_remote.dart';
import 'sync_store.dart';

class SyncOutcome {
  final touched = <String>{};
  final moved = <String, String>{};
}

class SyncEngine {
  const SyncEngine(this.store, this.remote, this.cipher);

  final SyncStore store;
  final SyncRemote remote;
  final SyncCipher cipher;

  Future<SyncOutcome> run({required bool mayMerge}) async {
    final outcome = SyncOutcome();
    await _pull(outcome);
    if (mayMerge) outcome.moved.addAll(store.mergeSameNames());
    if (await _push()) await _pull(outcome);
    return outcome;
  }

  Future<void> _pull(SyncOutcome outcome) async {
    var after = store.cursor(cipher.space);
    while (true) {
      final page = await remote.pull(cipher.space, after);
      if (page.isEmpty) return;
      after = page.last.seq;
      final changes = await cipher.open(page);
      outcome.touched.addAll(store.apply(cipher.space, changes, after));
      if (page.length < SyncRemote.pageSize) return;
    }
  }

  Future<bool> _push() async {
    var conflict = false;
    while (true) {
      final changes = store.changes();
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
