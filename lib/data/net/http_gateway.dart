import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

enum SourceFailure { network, timeout, credentials, server, format, empty }

class SourceException implements Exception {
  const SourceException(this.failure, [this.detail = '']);

  final SourceFailure failure;
  final String detail;

  @override
  String toString() => 'SourceException(${failure.name}) ${redact(detail)}';
}

String redact(String value) => value
    .replaceAllMapped(
      RegExp(
        r'((?:username|password|token|api_key)=)[^&\s"]*',
        caseSensitive: false,
      ),
      (m) => '${m[1]}***',
    )
    .replaceAllMapped(
      RegExp(r'(/(?:live|movie|series|timeshift)/)[^/\s]+/[^/\s]+/'),
      (m) => '${m[1]}***/***/',
    )
    .replaceAllMapped(RegExp(r'(https?://)[^/\s@]+@'), (m) => '${m[1]}***@');

String _socket(SocketException e) => [
  'SocketException: ${e.message}',
  if (e.osError != null) '${e.osError!.message} (${e.osError!.errorCode})',
  if (e.address != null) e.address!.address,
].join(', ');

class HttpGateway {
  HttpGateway({this.userAgent = defaultUserAgent, http.Client? client})
    : _client = client ?? _create(userAgent);

  static const defaultUserAgent = 'DjoutikTV/1.0';

  final String userAgent;
  final http.Client _client;

  static http.Client _create(String userAgent) => IOClient(
    HttpClient()
      ..userAgent = userAgent
      ..connectionTimeout = const Duration(seconds: 15)
      ..maxConnectionsPerHost = 4,
  );

  Future<http.StreamedResponse> open(
    Uri uri, {
    Duration timeout = const Duration(seconds: 40),
    Map<String, String> headers = const {},
  }) async {
    try {
      return await _open(uri, timeout: timeout, headers: headers);
    } on SourceException catch (e) {
      if (e.failure != SourceFailure.network) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 600));
      return _open(uri, timeout: timeout, headers: headers);
    }
  }

  Future<http.StreamedResponse> _open(
    Uri uri, {
    required Duration timeout,
    required Map<String, String> headers,
  }) async {
    try {
      final response = await _client
          .send(
            http.Request('GET', uri)
              ..headers['User-Agent'] = userAgent
              ..headers.addAll(headers),
          )
          .timeout(timeout);
      if (response.statusCode == 200) return response;
      unawaited(response.stream.drain<void>().catchError((_) {}));
      final code = response.statusCode;
      throw SourceException(
        const {401, 403, 511, 512}.contains(code)
            ? SourceFailure.credentials
            : SourceFailure.server,
        'HTTP $code',
      );
    } on TimeoutException {
      throw const SourceException(SourceFailure.timeout);
    } on SocketException catch (e) {
      throw SourceException(SourceFailure.network, _socket(e));
    } on HttpException catch (e) {
      throw SourceException(
        SourceFailure.network,
        '${e.runtimeType}: ${e.message}',
      );
    } on HandshakeException catch (e) {
      throw SourceException(
        SourceFailure.network,
        '${e.runtimeType}: ${e.message}',
      );
    } on http.ClientException catch (e) {
      throw SourceException(
        SourceFailure.network,
        '${e.runtimeType}: ${e.message}',
      );
    }
  }

  Future<Uint8List> bytes(
    Uri uri, {
    Duration idle = const Duration(seconds: 45),
    Map<String, String> headers = const {},
  }) async {
    final response = await open(uri, headers: headers);
    final out = BytesBuilder(copy: false);
    try {
      await for (final chunk in response.stream.timeout(idle)) {
        out.add(chunk);
      }
    } on TimeoutException {
      throw const SourceException(SourceFailure.timeout);
    } on http.ClientException catch (e) {
      throw SourceException(
        SourceFailure.network,
        '${e.runtimeType}: ${e.message}',
      );
    } on SocketException catch (e) {
      throw SourceException(SourceFailure.network, _socket(e));
    }
    return out.takeBytes();
  }

  void close() => _client.close();
}
