/// The server's answer for one mutation in a push batch.
sealed class MutationResult {
  const MutationResult(this.id);

  /// The mutation's ID.
  final String id;

  /// Parses one item of the push response.
  factory MutationResult.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    if (id is! String) {
      throw const FormatException('Push result without an id');
    }

    return switch (json['status']) {
      'applied' => Applied(id),
      'duplicate' => Duplicate(id),
      'rejected' => Rejected(
        id,
        code: json['code'] is String ? json['code']! as String : 'rejected',
        message: json['message'] is String ? json['message']! as String : 'Rejected by the server.',
      ),
      final other => throw FormatException('Unknown push status', other),
    };
  }
}

/// The server applied the mutation now.
final class Applied extends MutationResult {
  /// Creates the result.
  const Applied(super.id);
}

/// The server had already applied a mutation with this idempotency key, so it did nothing.
final class Duplicate extends MutationResult {
  /// Creates the result.
  const Duplicate(super.id);
}

/// The server refused the mutation. Retrying won't help; the user needs to see [message].
final class Rejected extends MutationResult {
  /// Creates the result.
  const Rejected(super.id, {required this.code, required this.message});

  /// A stable code for the app to react to, such as `member_inactive`.
  final String code;

  /// A message to show the user.
  final String message;

  /// Whether the code means the app itself is wrong, not the user's data, so it is worth logging as a bug:
  /// `idempotency_conflict` (a key reused for a different change) or `unknown_type`.
  bool get isAppBug => code == 'idempotency_conflict' || code == 'unknown_type';
}

/// The server's answer to a push batch.
final class PushResponse {
  /// Creates the response.
  const PushResponse(this.results);

  /// Parses `{"results": [...]}`.
  factory PushResponse.fromJson(Map<String, Object?> json) {
    final results = json['results'];
    if (results is! List) {
      throw const FormatException('Push response without results');
    }

    return PushResponse([
      for (final item in results)
        if (item is Map<String, Object?>) MutationResult.fromJson(item) else throw const FormatException('Bad result'),
    ]);
  }

  /// One result per mutation the server processed.
  final List<MutationResult> results;
}
