import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/statement/data/statement_dtos.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:dio/dio.dart';

/// [StatementRepository] against `GET groups/{group}/members/{member}/statement` (platform SPEC §13).
final class ApiStatementRepository implements StatementRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<Statement>> memberStatement({
    required String groupId,
    required String memberId,
    DateTime? from,
    DateTime? to,
  }) => guard(() async {
    final response = await _dio.get<Object?>(
      'groups/${Uri.encodeComponent(groupId)}/members/${Uri.encodeComponent(memberId)}/statement',
      // Calendar days, as the platform reads them in the group's timezone.
      queryParameters: {'from': ?_day(from), 'to': ?_day(to)},
    );
    return StatementDto.fromJson(dataOf<Map<String, dynamic>>(response)).toDomain();
  });

  static String? _day(DateTime? date) => date == null
      ? null
      : '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';
}
