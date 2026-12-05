import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'auth_bloc.freezed.dart';

sealed class AuthEvent {
  const new();
}

/// The app has started: read the saved session.
final class AuthStarted extends AuthEvent {
  const new();
}

/// The sign-in flow has a new session.
final class AuthSessionCreated extends AuthEvent {
  const new(this.session);

  final Session session;
}

final class AuthSignOutRequested extends AuthEvent {
  const new();
}

/// The platform refused the token (a 401), so the session is over (SPEC §5).
final class AuthSessionExpired extends AuthEvent {
  const new();
}

/// The person closed their account; the platform has already revoked every token, so there is no one to tell.
final class AuthAccountClosed extends AuthEvent {
  const new();
}

@freezed
sealed class AuthState with _$AuthState {
  /// Before the saved session has been read, for a moment at launch.
  const factory unknown() = AuthUnknown;

  /// [expired] when the session ended without the person signing out, so sign-in can say why.
  const factory signedOut({@Default(false) bool expired}) = AuthSignedOut;

  const factory signedIn(Session session) = AuthSignedIn;
}

/// Who is signed in, for the whole app. Only this bloc writes the [SessionStore], so the router and the screens never
/// disagree with what is stored.
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  new({required this._repository, required this._store, DateTime Function()? now})
    : _now = now ?? DateTime.now,
      super(const AuthState.unknown()) {
    on<AuthStarted>(_onStarted);
    on<AuthSessionCreated>(_onSessionCreated);
    on<AuthSignOutRequested>(_onSignOutRequested);
    on<AuthSessionExpired>(_onSessionExpired);
    on<AuthAccountClosed>(_onAccountClosed);
  }

  final AuthRepository _repository;
  final SessionStore _store;
  final DateTime Function() _now;

  Future<void> _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    final session = await _store.read();
    if (session == null) {
      emit(const AuthState.signedOut());
    } else if (!session.expiresAt.isAfter(_now())) {
      await _store.clear();
      emit(const AuthState.signedOut(expired: true));
    } else {
      emit(AuthState.signedIn(session));
    }
  }

  Future<void> _onSessionCreated(AuthSessionCreated event, Emitter<AuthState> emit) async {
    await _store.write(event.session);
    emit(AuthState.signedIn(event.session));
  }

  /// Revokes the token first (it is needed for the call), then forgets the session whatever the answer, so a phone
  /// with no signal still signs out. The token then expires on the platform by itself.
  // TODO(brian): once the outbox exists, warn before signing out with writes still queued (CLAUDE.md rule 2).
  Future<void> _onSignOutRequested(AuthSignOutRequested event, Emitter<AuthState> emit) async {
    await _repository.signOut();
    await _store.clear();
    emit(const AuthState.signedOut());
  }

  Future<void> _onSessionExpired(AuthSessionExpired event, Emitter<AuthState> emit) async {
    if (state is! AuthSignedIn) {
      return;
    }

    await _store.clear();
    emit(const AuthState.signedOut(expired: true));
  }

  Future<void> _onAccountClosed(AuthAccountClosed event, Emitter<AuthState> emit) async {
    await _store.clear();
    emit(const AuthState.signedOut());
  }
}
