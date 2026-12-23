import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import '../../domain/models.dart';
import 'sync_store.dart';

class SyncRecord {
  const SyncRecord(this.id, this.data, this.updated, [this.seq = 0]);

  final String id;
  final String data;
  final int updated;
  final int seq;
}

class SyncCipher {
  const SyncCipher._(this.space, this._names, this._key);

  final String space;
  final Uint8List _names;
  final Uint8List _key;

  static String? identity(PlaylistSource s) {
    if (s.username.isNotEmpty && s.password.isNotEmpty) {
      return jsonEncode(['login', s.username.trim(), s.password.trim()]);
    }
    final url = s.m3uUrl.trim().replaceFirst(RegExp('^https?://'), '');
    return url.isEmpty ? null : jsonEncode(['link', url]);
  }

  static String sourceKey(PlaylistSource s) => hash.sha256
      .convert(utf8.encode('djoutik-tv source v1 ${identity(s) ?? s.id}'))
      .toString()
      .substring(0, 32);

  static Future<SyncCipher> derive(String identity) => Isolate.run(() async {
    final secret =
        await const DartArgon2id(
          parallelism: 1,
          memory: 19456,
          iterations: 2,
          hashLength: 96,
        ).deriveKey(
          secretKey: SecretKey(utf8.encode(identity)),
          nonce: hash.sha256
              .convert(utf8.encode('djoutik-tv sync v1 $identity'))
              .bytes
              .sublist(0, 16),
        );
    final bytes = Uint8List.fromList(await secret.extractBytes());
    return SyncCipher._(
      [
        for (final b in bytes.sublist(0, 32))
          b.toRadixString(16).padLeft(2, '0'),
      ].join(),
      bytes.sublist(32, 64),
      bytes.sublist(64, 96),
    );
  });

  String idOf(String key) => hash.Hmac(
    hash.sha256,
    _names,
  ).convert(utf8.encode(key)).toString().substring(0, 40);

  static final _aes = DartAesGcm.with256bits();

  Future<List<SyncRecord>> seal(List<SyncChange> changes) => Isolate.run(
    () async => [
      for (final c in changes)
        SyncRecord(
          idOf(c.key),
          base64Encode(
            (await _aes.encrypt(
              utf8.encode(jsonEncode([c.key, c.value, c.updated])),
              secretKey: SecretKey(_key),
              aad: utf8.encode(idOf(c.key)),
            )).concatenation(),
          ),
          c.updated,
        ),
    ],
  );

  Future<List<SyncChange>> open(List<SyncRecord> records) =>
      Isolate.run(() async => [for (final r in records) ?await _open(r)]);

  Future<SyncChange?> _open(SyncRecord r) async {
    try {
      final box = SecretBox.fromConcatenation(
        base64Decode(r.data),
        nonceLength: 12,
        macLength: 16,
      );
      final clear = await _aes.decrypt(
        box,
        secretKey: SecretKey(_key),
        aad: utf8.encode(r.id),
      );
      return switch (jsonDecode(utf8.decode(clear))) {
        [final String key, final List<Object?>? value, final int updated]
            when updated == r.updated =>
          SyncChange(key, value, updated),
        _ => null,
      };
    } on SecretBoxAuthenticationError {
      return null;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }
}
