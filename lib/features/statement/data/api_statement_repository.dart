import 'package:chama_ledger/core/network/cached_read.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/storage/response_cache.dart';
import 'package:chama_ledger/features/statement/data/statement_dtos.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:dio/dio.dart';

/// [StatementRepository] against `GET groups/{group}/members/{member}/statement` (platform SPEC §13).
///
/// With a cache, each date range keeps its last good answer for reading offline.
final class ApiStatementRepository implements StatementRepository {
  new(this._dio, {this._cache});

  final Dio _dio;
  final ResponseCache? _cache;

  @override
  Future<Result<Statement>> memberStatement({
    required String groupId,
    required String memberId,
    DateTime? from,
    DateTime? to,
  }) => cachedRead(
    cache: _cache,
    key: 'statement/$groupId/$memberId/${_day(from)}/${_day(to)}',
    fetch: () => _dio.get<Object?>(
      'groups/${Uri.encodeComponent(groupId)}/members/${Uri.encodeComponent(memberId)}/statement',
      // Calendar days, as the platform reads them in the group's timezone.
      queryParameters: {'from': ?_day(from), 'to': ?_day(to)},
    ),
    parse: (data) => data is Map<String, dynamic>
        ? StatementDto.fromJson(data).toDomain()
        : throw const FormatException('Expected a statement object'),
  );

  static String? _day(DateTime? date) => date == null
      ? null
      : '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';
}
