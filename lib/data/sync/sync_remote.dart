import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'sync_cipher.dart';

class SyncUnavailable implements Exception {
  const SyncUnavailable(this.reason);

  final String reason;

  @override
  String toString() => 'SyncUnavailable($reason)';
}

abstract interface class SyncRemote {
  static const pageSize = 500;

  Future<List<SyncRecord>> pull(String space, int after);
  Future<Set<String>> push(String space, List<SyncRecord> records);
}

class SupabaseRemote implements SyncRemote {
  SupabaseRemote({http.Client? client}) : _client = client ?? http.Client();

  static const _host = String.fromEnvironment('SUPABASE_HOST');
  static const _publishableKey = String.fromEnvironment('SUPABASE_KEY');
  static const configured = _host != '' && _publishableKey != '';

  final http.Client _client;

  Future<Object?> _call(String name, Map<String, Object?> body) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.https(_host, '/rest/v1/rpc/$name'),
            headers: const {
              'apikey': _publishableKey,
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 25));
    } on Exception catch (e) {
      throw SyncUnavailable('${e.runtimeType}');
    }
    if (response.statusCode ~/ 100 != 2) {
      throw SyncUnavailable('HTTP ${response.statusCode}');
    }
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const SyncUnavailable('format');
    }
  }

  @override
  Future<List<SyncRecord>> pull(String space, int after) async => [
    for (final r
        in await _call('sync_pull', {'p_space': space, 'p_after': after})
            as List)
      SyncRecord(
        r['id'] as String,
        r['data'] as String,
        r['updated'] as int,
        r['seq'] as int,
      ),
  ];

  @override
  Future<Set<String>> push(String space, List<SyncRecord> records) async => {
    for (final id
        in await _call('sync_push', {
              'p_space': space,
              'p_records': [
                for (final r in records)
                  {'id': r.id, 'data': r.data, 'updated': r.updated},
              ],
            })
            as List)
      id as String,
  };

  Future<void> forget(String space) => _call('sync_forget', {'p_space': space});

  void close() => _client.close();
}
