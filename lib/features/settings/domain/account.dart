import 'package:chama_ledger/core/result.dart';

/// Which channels each kind of message may use (platform `me/notification-preferences`): kind → channel → on. Only
/// the channels the person can be reached by are listed; the in-app inbox is always on, so it isn't.
typedef NotificationChoices = Map<String, Map<String, bool>>;

/// A phone signed in to the account with the app (platform `devices`).
final class SignedInDevice {
  const new({
    required this.id,
    required this.name,
    required this.current,
    required this.pushEnabled,
    this.platform,
    this.lastUsedAt,
  });

  final int id;
  final String name;
  final String? platform;

  /// This phone.
  final bool current;
  final bool pushEnabled;
  final DateTime? lastUsedAt;
}

/// The signed-in person's own settings on the platform (SPEC §3.12).
abstract interface class AccountRepository {
  Future<Result<NotificationChoices>> notificationChoices();

  /// Saves [choices] and answers what the platform now holds.
  Future<Result<NotificationChoices>> saveNotificationChoices(NotificationChoices choices);

  Future<Result<List<SignedInDevice>>> devices();

  /// Signs [device] out: its token stops working at once.
  Future<Result<void>> signOut(SignedInDevice device);

  /// Saves `en` or `sw` as the person's language on the platform (`PUT me/locale`), so texts, emails and the
  /// platform's messages to the app use it.
  Future<Result<void>> saveLanguage(String languageCode);

  /// Closes the account (platform `DELETE me`), confirmed with a sign-in [code] just texted to the person's phone. The
  /// platform anonymises a member and refuses while they owe on a loan or hold an office, saying why.
  Future<Result<void>> closeAccount(String code);
}
