import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/storage/response_cache.dart';
import 'package:dio/dio.dart';

/// A read that keeps its last good answer in [cache] under [key], and gives that answer back when there is no
/// signal ([NetworkFailure]). Any other failure (refused, not found, a server error) is reported as it is: those mean
/// the saved answer may no longer hold.
///
/// [fetch] returns the response's `data`; [parse] turns `data` into the value, for the fresh answer and the saved one
/// alike, so both go through the same checks.
Future<Result<T>> cachedRead<T>({
  required ResponseCache? cache,
  required String key,
  required Future<Response<Object?>> Function() fetch,
  required T Function(Object? data) parse,
}) async {
  Object? data;
  final fresh = await guard(() async {
    final response = await fetch();
    final body = response.data;
    data = body is Map<String, dynamic> ? body['data'] : null;
    return parse(data);
  });

  switch (fresh) {
    case Ok():
      await cache?.write(key, data);
      return fresh;
    case Err(failure: NetworkFailure()) when cache != null:
      final saved = await cache.read(key);
      if (saved == null) {
        return fresh;
      }
      try {
        return Ok(parse(saved));
      } on Exception {
        return fresh;
      }
    case Err():
      return fresh;
  }
}
