import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/phone/phone_number.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'sign_in_bloc.freezed.dart';

sealed class SignInEvent {
  const new();
}

/// The person typed a phone number and asked for a code.
final class SignInPhoneSubmitted extends SignInEvent {
  const new(this.input);

  final String input;
}

final class SignInCodeSubmitted extends SignInEvent {
  const new(this.code);

  final String code;
}

final class SignInCodeResendRequested extends SignInEvent {
  const new();
}

/// Back to the phone step, to use another number.
final class SignInNumberChangeRequested extends SignInEvent {
  const new();
}

/// Why a step can't go on. Each step shows its problem under its own field.
enum SignInProblem {
  /// Not a phone number the platform would take.
  invalidPhone,

  /// Not 6 digits.
  incompleteCode,

  /// The platform refused the code: wrong, expired or used.
  wrongCode,
}

@freezed
sealed class SignInState with _$SignInState {
  const factory phone({@Default(false) bool submitting, SignInProblem? problem, Failure? failure}) = SignInPhoneStep;

  /// [resent] once a new code has been asked for, so the screen can say it is on its way.
  const factory code({
    required PhoneNumber phone,
    @Default(false) bool submitting,
    @Default(false) bool resent,
    SignInProblem? problem,
    Failure? failure,
  }) = SignInCodeStep;

  const factory done(Session session) = SignInDone;
}

/// Sign-in by phone and one-time code (SPEC §3.1): phone step, then code step, then done. The page hands the session to
/// `AuthBloc` with `AuthSessionCreated`.
class SignInBloc extends Bloc<SignInEvent, SignInState> {
  new(this._repository) : super(const SignInState.phone()) {
    on<SignInPhoneSubmitted>(_onPhoneSubmitted);
    on<SignInCodeSubmitted>(_onCodeSubmitted);
    on<SignInCodeResendRequested>(_onCodeResendRequested);
    on<SignInNumberChangeRequested>((event, emit) => emit(const SignInState.phone()));
  }

  final AuthRepository _repository;

  static final _sixDigits = RegExp(r'^\d{6}$');

  Future<void> _onPhoneSubmitted(SignInPhoneSubmitted event, Emitter<SignInState> emit) async {
    if (state case SignInPhoneStep(submitting: true) || SignInCodeStep() || SignInDone()) {
      return;
    }

    final phone = PhoneNumber.tryParse(event.input);
    if (phone == null) {
      emit(const SignInState.phone(problem: SignInProblem.invalidPhone));
      return;
    }

    emit(const SignInState.phone(submitting: true));
    switch (await _repository.requestOtp(phone.e164)) {
      case Ok():
        emit(SignInState.code(phone: phone));
      case Err(:final failure):
        emit(SignInState.phone(failure: failure));
    }
  }

  Future<void> _onCodeSubmitted(SignInCodeSubmitted event, Emitter<SignInState> emit) async {
    final step = state;
    if (step is! SignInCodeStep || step.submitting) {
      return;
    }

    final code = event.code.trim();
    if (!_sixDigits.hasMatch(code)) {
      emit(step.copyWith(problem: SignInProblem.incompleteCode, failure: null));
      return;
    }

    emit(step.copyWith(submitting: true, problem: null, failure: null));
    switch (await _repository.verifyOtp(phone: step.phone.e164, code: code)) {
      case Ok(:final value):
        emit(SignInState.done(value));
      case Err(failure: RejectedFailure(:final fieldErrors)) when fieldErrors.containsKey('code'):
        emit(step.copyWith(submitting: false, problem: SignInProblem.wrongCode, failure: null));
      case Err(:final failure):
        emit(step.copyWith(submitting: false, problem: null, failure: failure));
    }
  }

  Future<void> _onCodeResendRequested(SignInCodeResendRequested event, Emitter<SignInState> emit) async {
    final step = state;
    if (step is! SignInCodeStep || step.submitting) {
      return;
    }

    emit(step.copyWith(submitting: true, resent: false, problem: null, failure: null));
    switch (await _repository.requestOtp(step.phone.e164)) {
      case Ok():
        emit(step.copyWith(submitting: false, resent: true, problem: null, failure: null));
      case Err(:final failure):
        emit(step.copyWith(submitting: false, resent: false, problem: null, failure: failure));
    }
  }
}
