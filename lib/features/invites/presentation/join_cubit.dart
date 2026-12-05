import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/invites/domain/invites.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

sealed class JoinState {
  const new();
}

final class JoinLoading extends JoinState {
  const new();
}

/// The link's invite, waiting for an answer. [failure] is the last answer's, if it didn't go through.
final class JoinShowing extends JoinState {
  const new(this.invite, {this.answering = false, this.failure});

  final Invite invite;
  final bool answering;
  final Failure? failure;
}

/// No invite of this person's has the link's code: answered already, or sent to another phone number.
final class JoinNotFound extends JoinState {
  const new();
}

final class JoinFailed extends JoinState {
  const new(this.failure);

  final Failure failure;
}

/// The answer went through.
final class JoinAnswered extends JoinState {
  const new(this.invite, {required this.accepted});

  final Invite invite;
  final bool accepted;
}

/// One join link (SPEC §3.11): finds its invite among this person's, then accepts or declines it.
class JoinCubit extends Cubit<JoinState> {
  new(this._repository, this.inviteId) : super(const JoinLoading());

  final InvitesRepository _repository;
  final String inviteId;

  Future<void> load() async {
    emit(const JoinLoading());
    final result = await _repository.pending();
    if (isClosed) {
      return;
    }
    emit(switch (result) {
      Ok(:final value) => switch (value.where((i) => i.id == inviteId).firstOrNull) {
        final invite? => JoinShowing(invite),
        null => const JoinNotFound(),
      },
      Err(:final failure) => JoinFailed(failure),
    });
  }

  Future<void> accept() => _answer(accepted: true);

  Future<void> decline() => _answer(accepted: false);

  Future<void> _answer({required bool accepted}) async {
    if (state case JoinShowing(:final invite, answering: false)) {
      emit(JoinShowing(invite, answering: true));
      final result = await (accepted ? _repository.accept(invite.id) : _repository.decline(invite.id));
      if (isClosed) {
        return;
      }
      emit(switch (result) {
        Ok() => JoinAnswered(invite, accepted: accepted),
        // Answered meanwhile on another phone, or on the web.
        Err(failure: NotFoundFailure()) => const JoinNotFound(),
        Err(:final failure) => JoinShowing(invite, failure: failure),
      });
    }
  }
}
