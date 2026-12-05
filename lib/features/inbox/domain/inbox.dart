import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'inbox.freezed.dart';

/// One message from the platform (SPEC §3.10, platform SPEC §11), in the language it was sent in.
@freezed
abstract class InboxMessage with _$InboxMessage {
  const factory({
    required String id,
    required String type,
    required String title,
    required String body,

    /// Where the app opens it, inside [groupId]'s group: `/`, `/fines`, `/meetings`, `/loans` or `/pay`.
    required String path,
    required DateTime createdAt,
    String? groupId,
    String? groupName,
    DateTime? readAt,
  }) = _InboxMessage;
}

/// The person's inbox, across every group (platform `GET me/notifications`).
abstract interface class InboxRepository {
  /// The newest messages, with how many are unread in all.
  Future<Result<({List<InboxMessage> messages, int unread})>> messages();

  /// Marks [ids] read, or every message when null; answers how many are still unread.
  Future<Result<int>> markRead([List<String>? ids]);
}
