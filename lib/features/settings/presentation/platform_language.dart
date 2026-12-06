import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/settings/domain/account.dart';
import 'package:chama_ledger/features/settings/domain/display.dart';

/// Keeps the platform's saved language (`users.locale`) the same as the app's, so texts, emails and the platform's
/// refusals reach the person in the language they read the app in (platform SPEC §16).
///
/// The app's language is the one picked in settings, or the phone's when none was picked (Kiswahili if the phone is
/// set to it, English otherwise). [follow] runs on sign-in and on every change; it sends only a difference, once.
final class PlatformLanguage {
  new(this._account, {required this._phoneLanguage});

  final AccountRepository _account;
  final String Function() _phoneLanguage;

  /// The last language sent and accepted, so a rebuild doesn't send it again.
  String? _sent;

  /// The language the app shows: the one picked, or the phone's.
  String effective(DisplayPreferences display) => display.languageCode ?? (_phoneLanguage() == 'sw' ? 'sw' : 'en');

  /// Tells the platform when [user]'s saved language differs from the app's. A failure (no signal) is forgotten: the
  /// next sign-in or change tries again.
  Future<void> follow(User user, DisplayPreferences display) async {
    final wanted = effective(display);
    if (wanted == (_sent ?? user.locale)) {
      return;
    }
    _sent = wanted;
    if (await _account.saveLanguage(wanted) case Err()) {
      _sent = null;
    }
  }

  /// A different person may sign in next.
  void forget() => _sent = null;
}
