import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chama_ledger/core/network/network_status.dart';
import 'package:dio/dio.dart';

/// An [HttpClientAdapter] that answers from a queue and records every request, so tests never touch the network.
final class FakeHttpAdapter implements HttpClientAdapter {
  /// Every request that reached the adapter, in order. `data` is the body as passed to dio, before encoding.
  final List<RequestOptions> requests = [];

  final List<ResponseBody Function(RequestOptions options)> _answers = [];

  /// Queues a JSON response.
  void reply(int status, [Object? body, Map<String, List<String>> headers = const {}]) =>
      _answers.add((_) => jsonBody(status, body, headers: headers));

  /// Queues a problem+json response, as the platform sends errors.
  void replyProblem(int status, Map<String, Object?> problem, [Map<String, List<String>> headers = const {}]) =>
      _answers.add((_) => jsonBody(status, problem, contentType: 'application/problem+json', headers: headers));

  /// Queues a platform fixture from test/fixtures/api/ as the body.
  void replyFixture(int status, String name) => reply(status, fixture(name));

  /// Queues a file download: [bytes] as they are, with their content type.
  void replyBytes(int status, List<int> bytes, {String contentType = 'application/octet-stream'}) => _answers.add(
    (_) => ResponseBody.fromBytes(
      bytes,
      status,
      headers: {
        Headers.contentTypeHeader: [contentType],
      },
    ),
  );

  /// Queues a failure on the way (no connection, a timeout).
  void fail(DioExceptionType type) =>
      _answers.add((options) => throw DioException(requestOptions: options, type: type));

  static ResponseBody jsonBody(
    int status,
    Object? body, {
    String contentType = 'application/json',
    Map<String, List<String>> headers = const {},
  }) => ResponseBody.fromString(
    body == null ? '' : jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [contentType],
      ...headers,
    },
  );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (_answers.isEmpty) {
      throw StateError('No answer queued for ${options.method} ${options.path}');
    }
    return _answers.removeAt(0)(options);
  }

  @override
  void close({bool force = false}) {}
}

/// A platform example response, copied into test/fixtures/api/ (see its README).
Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/api/$name.json').readAsStringSync()) as Map<String, dynamic>;

/// A [NetworkStatus] a test switches by hand.
final class FakeNetworkStatus implements NetworkStatus {
  bool online = true;

  @override
  Future<bool> get isOnline async => online;

  @override
  Stream<bool> get changes => const Stream.empty();
}
