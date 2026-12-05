import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/settings/domain/account.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Where closing the account has got to. [busy] while a request is out; [failure] is the last one's, if it failed.
sealed class CloseAccountState {
  const new({this.busy = false, this.failure});

  final bool busy;
  final Failure? failure;
}

/// What closing means, before any code is sent.
final class CloseAccountIntro extends CloseAccountState {
  const new({super.busy, super.failure});
}

/// A code is on its way to the person's phone.
final class CloseAccountCodeSent extends CloseAccountState {
  const new({super.busy, super.failure});
}

final class CloseAccountClosed extends CloseAccountState {
  const new();
}

/// Closing the account from the app (SPEC §3.12; the platform's SPEC §24): a fresh sign-in code to the person's own
/// phone confirms it, since members who joined by phone have no password to type.
class CloseAccountCubit extends Cubit<CloseAccountState> {
  new({required this._auth, required this._account, required this.phone}) : super(const CloseAccountIntro());

  final AuthRepository _auth;
  final AccountRepository _account;

  /// The signed-in person's number. The demo person has none; the demo sends no text either.
  final String? phone;

  Future<void> sendCode() async {
    if (state.busy || state is CloseAccountClosed) {
      return;
    }
    final codeSent = state is CloseAccountCodeSent;
    emit(codeSent ? const CloseAccountCodeSent(busy: true) : const CloseAccountIntro(busy: true));
    final result = await _auth.requestOtp(phone ?? '');
    if (isClosed) {
      return;
    }
    emit(switch (result) {
      Ok() => const CloseAccountCodeSent(),
      Err(:final failure) when codeSent => CloseAccountCodeSent(failure: failure),
      Err(:final failure) => CloseAccountIntro(failure: failure),
    });
  }

  /// Closes the account with the texted [code].
  Future<void> confirm(String code) async {
    if (state case CloseAccountCodeSent(busy: false)) {
      emit(const CloseAccountCodeSent(busy: true));
      final result = await _account.closeAccount(code.trim());
      if (isClosed) {
        return;
      }
      emit(switch (result) {
        Ok() => const CloseAccountClosed(),
        Err(:final failure) => CloseAccountCodeSent(failure: failure),
      });
    }
  }
}
