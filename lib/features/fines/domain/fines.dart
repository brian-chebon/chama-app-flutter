import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'fines.freezed.dart';

enum FineStatus {
  outstanding,
  paid,
  waived;

  static FineStatus fromJson(String value) => switch (value) {
    'paid' => paid,
    'waived' => waived,
    _ => outstanding,
  };
}

/// A fine (platform SPEC §6): what for, how much, and how much is paid.
@freezed
abstract class Fine with _$Fine {
  const factory({
    required String id,
    required String memberId,
    required String memberNo,
    required String memberName,
    required String reason,
    required Money amount,
    required Money paid,
    required Money remaining,
    required FineStatus status,
    required DateTime chargedOn,
    String? ruleName,
  }) = _Fine;
}

enum FineRuleType {
  lateContribution,
  absence,
  lateArrival,
  custom;

  static FineRuleType fromJson(String value) => switch (value) {
    'late_contribution' => lateContribution,
    'absence' => absence,
    'late_arrival' => lateArrival,
    _ => custom,
  };
}

/// One of the group's fine rules, which every member may read.
@freezed
abstract class FineRule with _$FineRule {
  const factory({
    required String id,
    required String name,
    required FineRuleType type,
    required int graceDays,
    required bool active,
    Money? amount,
    int? rateBp,
    String? scheduleName,
  }) = _FineRule;
}

/// Fines and the rules behind them (app SPEC §3: fines on home and their own screen). Charging and waiving stay on
/// the web, with the officials; paying is an M-Pesa prompt (`PaymentsRepository`).
abstract interface class FinesRepository {
  /// This person's fines, or everyone's for an official, newest first.
  Future<Result<List<Fine>>> fines(String groupId);

  Future<Result<List<FineRule>>> rules(String groupId);
}
