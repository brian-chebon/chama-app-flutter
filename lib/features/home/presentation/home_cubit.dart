import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/local_clock.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'home_cubit.freezed.dart';

@freezed
sealed class HomeState with _$HomeState {
  const factory loading() = HomeLoading;

  /// [recent]: the newest statement lines, newest first. [refreshFailure]: the last pull-to-refresh failed, so the
  /// screen keeps these numbers and says why they may be out of date.
  const factory loaded({required GroupSummary summary, required List<AccountLine> recent, Failure? refreshFailure}) =
      HomeLoaded;

  const factory failed(Failure failure) = HomeFailed;
}

/// The home screen (SPEC §3.2) for one membership: balances, where each contribution stands, the group's totals for
/// officials, and recent activity from the member's statement.
class HomeCubit extends Cubit<HomeState> {
  new({
    required this._groups,
    required this._statements,
    required this._clock,
    this.recentDays = 90,
    this.recentCount = 5,
  }) : super(const HomeState.loading());

  final GroupsRepository _groups;
  final StatementRepository _statements;
  final LocalClock _clock;

  /// How far back recent activity looks, and how many lines it shows.
  final int recentDays;
  final int recentCount;

  Membership? _membership;

  /// Shows [membership]'s home. When the person switches group while a load is still running, the older answer is
  /// dropped, so one group's numbers never show under another's name.
  Future<void> load(Membership membership) async {
    _membership = membership;
    emit(const HomeState.loading());

    final result = await _fetch(membership);
    if (membership != _membership) {
      return;
    }

    emit(switch (result) {
      Ok(value: (final summary, final recent)) => HomeState.loaded(summary: summary, recent: recent),
      Err(:final failure) => HomeState.failed(failure),
    });
  }

  /// Pull-to-refresh: fetches again, keeping the numbers on screen while it does. If it fails, they stay, with the
  /// reason in [HomeLoaded.refreshFailure].
  Future<void> refresh() async {
    final membership = _membership;
    if (membership == null) {
      return;
    }

    switch (state) {
      case HomeLoaded(refreshFailure: _?) && final loaded:
        // Cleared first, so a second failure in a row is a new state and is reported again.
        emit(loaded.copyWith(refreshFailure: null));
      case HomeLoaded():
        break;
      case HomeLoading() || HomeFailed():
        await load(membership);
        return;
    }

    final result = await _fetch(membership);
    if (membership != _membership || state is! HomeLoaded) {
      return;
    }

    emit(switch (result) {
      Ok(value: (final summary, final recent)) => HomeState.loaded(summary: summary, recent: recent),
      Err(:final failure) => (state as HomeLoaded).copyWith(refreshFailure: failure),
    });
  }

  Future<Result<(GroupSummary, List<AccountLine>)>> _fetch(Membership membership) async {
    final today = _clock.today();
    final (summary, statement) = await (
      _groups.summary(membership.group.id),
      _statements.memberStatement(
        groupId: membership.group.id,
        memberId: membership.id,
        from: DateTime(today.year, today.month, today.day - recentDays),
        to: today,
      ),
    ).wait;

    return switch ((summary, statement)) {
      (Ok(value: final summary), Ok(value: final statement)) => Ok((summary, statement.latestLines(recentCount))),
      (Err(:final failure), _) || (_, Err(:final failure)) => Err(failure),
    };
  }
}
