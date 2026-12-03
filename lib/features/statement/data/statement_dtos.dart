import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:json_annotation/json_annotation.dart';

part 'statement_dtos.g.dart';

/// The `data` of `GET groups/{group}/members/{member}/statement`.
@JsonSerializable(createToJson: false)
class StatementDto {
  const new({required this.member, required this.from, required this.to, required this.accounts});

  factory fromJson(Map<String, dynamic> json) => _$StatementDtoFromJson(json);

  final StatementMemberDto member;
  final DateTime from;
  final DateTime to;
  final List<StatementAccountDto> accounts;

  Statement toDomain() => Statement(
    memberId: member.id,
    memberNo: member.memberNo,
    memberName: member.name,
    from: from,
    to: to,
    accounts: [for (final account in accounts) account.toDomain()],
  );
}

@JsonSerializable(createToJson: false)
class StatementMemberDto {
  const new({required this.id, required this.memberNo, required this.name});

  factory fromJson(Map<String, dynamic> json) => _$StatementMemberDtoFromJson(json);

  final String id;
  final String memberNo;
  final String name;
}

@JsonSerializable(createToJson: false)
class StatementAccountDto {
  const new({
    required this.code,
    required this.name,
    required this.opening,
    required this.closing,
    required this.lines,
  });

  factory fromJson(Map<String, dynamic> json) => _$StatementAccountDtoFromJson(json);

  final String code;
  final String name;
  final Money opening;
  final Money closing;
  final List<StatementLineDto> lines;

  StatementAccount toDomain() => StatementAccount(
    code: code,
    name: name,
    opening: opening,
    closing: closing,
    lines: [for (final line in lines) line.toDomain()],
  );
}

@JsonSerializable(createToJson: false)
class StatementLineDto {
  const new({
    required this.date,
    required this.entryId,
    required this.type,
    required this.description,
    required this.amount,
    required this.balance,
  });

  factory fromJson(Map<String, dynamic> json) => _$StatementLineDtoFromJson(json);

  final DateTime date;
  final String entryId;
  final String type;
  final String description;
  final Money amount;
  final Money balance;

  StatementLine toDomain() => StatementLine(
    date: date,
    entryId: entryId,
    type: entryTypeFromJson(type),
    description: description,
    amount: amount,
    balance: balance,
  );
}

/// The platform's snake_case entry type (`fine_charged`, `mgr_payout`), or [EntryType.other] for one this version
/// doesn't know.
EntryType entryTypeFromJson(String value) {
  final camel = value.replaceAllMapped(RegExp('_([a-z])'), (match) => match[1]!.toUpperCase());
  return EntryType.values.asNameMap()[camel] ?? EntryType.other;
}
