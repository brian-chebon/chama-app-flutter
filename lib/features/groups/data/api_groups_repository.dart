import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/data/groups_dtos.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:dio/dio.dart';

/// [GroupsRepository] against `GET groups` and `GET groups/{group}` (platform SPEC §13).
final class ApiGroupsRepository implements GroupsRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<List<Membership>>> memberships() => guard(() async {
    final response = await _dio.get<Object?>('groups');
    return [
      for (final item in dataOf<List<dynamic>>(response)) MembershipDto.fromJson(_object(item, 'groups')).toDomain(),
    ];
  });

  @override
  Future<Result<GroupSummary>> summary(String groupId) => guard(() async {
    final response = await _dio.get<Object?>('groups/${Uri.encodeComponent(groupId)}');
    return GroupSummaryDto.fromJson(dataOf<Map<String, dynamic>>(response)).toDomain();
  });

  static Map<String, dynamic> _object(Object? item, String path) =>
      item is Map<String, dynamic> ? item : throw FormatException('Expected objects in $path');
}
