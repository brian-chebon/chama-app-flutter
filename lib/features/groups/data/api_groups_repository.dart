import 'package:chama_ledger/core/network/cached_read.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/storage/response_cache.dart';
import 'package:chama_ledger/features/groups/data/groups_dtos.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:dio/dio.dart';

/// [GroupsRepository] against `GET groups` and `GET groups/{group}` (platform SPEC §13). With a cache, both keep
/// their last good answer and give it back when there is no signal, so home opens offline.
final class ApiGroupsRepository implements GroupsRepository {
  new(this._dio, {this._cache});

  final Dio _dio;
  final ResponseCache? _cache;

  @override
  Future<Result<List<Membership>>> memberships() => cachedRead(
    cache: _cache,
    key: 'groups',
    fetch: () => _dio.get<Object?>('groups'),
    parse: (data) => [
      for (final item in _list(data, 'groups')) MembershipDto.fromJson(_object(item, 'groups')).toDomain(),
    ],
  );

  @override
  Future<Result<GroupSummary>> summary(String groupId) => cachedRead(
    cache: _cache,
    key: 'groups/$groupId',
    fetch: () => _dio.get<Object?>('groups/${Uri.encodeComponent(groupId)}'),
    parse: (data) => GroupSummaryDto.fromJson(_object(data, 'groups/{group}')).toDomain(),
  );

  static List<Object?> _list(Object? data, String path) =>
      data is List<Object?> ? data : throw FormatException('Expected a list from $path');

  static Map<String, dynamic> _object(Object? item, String path) =>
      item is Map<String, dynamic> ? item : throw FormatException('Expected objects in $path');
}
