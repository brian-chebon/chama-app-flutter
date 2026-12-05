import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/inbox/domain/inbox.dart';
import 'package:dio/dio.dart';

/// [InboxRepository] over `GET me/notifications` and `POST me/notifications/read`.
final class ApiInboxRepository implements InboxRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<({List<InboxMessage> messages, int unread})>> messages() => guard(() async {
    final response = await _dio.get<Object?>('me/notifications');
    final body = response.data;
    final meta = body is Map<String, dynamic> ? body['meta'] : null;
    return (
      messages: [for (final m in dataOf<List<Object?>>(response)) messageFromJson(m! as Map<String, dynamic>)],
      unread: meta is Map<String, dynamic> ? (meta['unread'] as int? ?? 0) : 0,
    );
  });

  @override
  Future<Result<int>> markRead([List<String>? ids]) => guard(() async {
    final response = await _dio.post<Object?>('me/notifications/read', data: {'ids': ?ids});
    return dataOf<Map<String, dynamic>>(response)['unread'] as int;
  });

  static InboxMessage messageFromJson(Map<String, dynamic> json) {
    final group = json['group'] as Map<String, dynamic>?;
    return InboxMessage(
      id: json['id'] as String,
      type: (json['type'] as String?) ?? '',
      title: json['title'] as String,
      body: json['body'] as String,
      path: (json['path'] as String?) ?? '/',
      createdAt: DateTime.parse(json['created_at'] as String),
      groupId: group?['id'] as String?,
      groupName: group?['name'] as String?,
      readAt: switch (json['read_at']) {
        final String at => DateTime.parse(at),
        _ => null,
      },
    );
  }
}

/// The demo's inbox: a fine, a meeting and a reminder, the first two unread.
final class FakeInboxRepository extends FakeRepository implements InboxRepository {
  new(this._demo, {super.latency});

  final DemoData _demo;
  final _read = <String>{};

  List<InboxMessage> get _all {
    final group = _demo.memberships.first.group;
    final today = _demo.today;
    InboxMessage message(String id, String type, String title, String body, String path, int daysAgo) => InboxMessage(
      id: id,
      type: type,
      title: title,
      body: body,
      path: path,
      createdAt: today.subtract(Duration(days: daysAgo)),
      groupId: group.id,
      groupName: group.name,
      readAt: daysAgo > 3 || _read.contains(id) ? today : null,
    );
    return [
      message('demo-n-3', 'fine_charged', 'Fine of KES 100.00', 'Late savings', '/fines', 0),
      message(
        'demo-n-2',
        'meeting_scheduled',
        'Meeting: Monthly meeting',
        'On the 6th at 14:00, Community hall.',
        '/meetings',
        1,
      ),
      message(
        'demo-n-1',
        'contribution_reminder',
        'Monthly savings is due on the 5th',
        'Pay KES 1,000.00 by M-Pesa in the app.',
        '/pay',
        5,
      ),
    ];
  }

  @override
  Future<Result<({List<InboxMessage> messages, int unread})>> messages() => respond(() {
    final all = _all;
    return Ok((messages: all, unread: all.where((m) => m.readAt == null).length));
  });

  @override
  Future<Result<int>> markRead([List<String>? ids]) => respond(() {
    _read.addAll(ids ?? _all.map((m) => m.id));
    return Ok(_all.where((m) => m.readAt == null).length);
  });
}
