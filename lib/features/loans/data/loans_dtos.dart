import 'package:chama_ledger/core/loans/loan_schedule.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';
import 'package:json_annotation/json_annotation.dart';

part 'loans_dtos.g.dart';

/// One item of `GET groups/{group}/loan-products`.
@JsonSerializable(createToJson: false)
class LoanProductDto {
  const new({
    required this.id,
    required this.name,
    required this.interestMethod,
    required this.rateBp,
    required this.termMonths,
    required this.savingsMultipleBp,
    required this.fee,
    required this.penaltyBp,
    required this.graceDays,
    required this.guarantorsRequired,
    required this.minMembershipMonths,
  });

  factory fromJson(Map<String, dynamic> json) => _$LoanProductDtoFromJson(json);

  final String id;
  final String name;
  final InterestMethod interestMethod;
  final int rateBp;
  final int termMonths;
  final int savingsMultipleBp;
  final FeeDto fee;
  final int penaltyBp;
  final int graceDays;
  final int guarantorsRequired;
  final int minMembershipMonths;

  LoanProduct toDomain() => LoanProduct(
    id: id,
    name: name,
    interestMethod: interestMethod,
    rateBp: rateBp,
    termMonths: termMonths,
    savingsMultipleBp: savingsMultipleBp,
    penaltyBp: penaltyBp,
    graceDays: graceDays,
    guarantorsRequired: guarantorsRequired,
    minMembershipMonths: minMembershipMonths,
    feeAmount: fee.amount,
    feeRateBp: fee.rateBp,
  );
}

@JsonSerializable(createToJson: false)
class FeeDto {
  const new({this.amount, this.rateBp});

  factory fromJson(Map<String, dynamic> json) => _$FeeDtoFromJson(json);

  final Money? amount;
  final int? rateBp;
}

/// The `data` of `POST groups/{group}/loan-products/{product}/quote`.
@JsonSerializable(createToJson: false)
class LoanQuoteDto {
  const new({
    required this.principal,
    required this.fee,
    required this.netDisbursement,
    required this.freeSavings,
    required this.owedOnOtherLoans,
    required this.limit,
    required this.eligible,
    required this.problems,
    required this.schedule,
  });

  factory fromJson(Map<String, dynamic> json) => _$LoanQuoteDtoFromJson(json);

  final Money principal;
  final Money fee;
  final Money netDisbursement;
  final Money freeSavings;
  final Money owedOnOtherLoans;
  final Money limit;
  final bool eligible;
  final List<String> problems;
  final QuoteScheduleDto schedule;

  LoanQuote toDomain(LoanProduct product) => LoanQuote(
    principal: principal,
    fee: fee,
    net: netDisbursement,
    freeSavings: freeSavings,
    owedOnOtherLoans: owedOnOtherLoans,
    limit: limit,
    eligible: eligible,
    problems: problems,
    schedule: LoanSchedule(
      method: product.interestMethod,
      principal: principal,
      rateBp: product.rateBp,
      installment: schedule.installment,
      rows: [
        for (final r in schedule.rows)
          ScheduleRow(
            number: r.n,
            principal: Money.ofMinor(r.principalMinor),
            interest: Money.ofMinor(r.interestMinor),
            balanceAfter: Money.ofMinor(r.balanceMinor),
          ),
      ],
    ),
  );
}

@JsonSerializable(createToJson: false)
class QuoteScheduleDto {
  const new({required this.rows, this.installment});

  factory fromJson(Map<String, dynamic> json) => _$QuoteScheduleDtoFromJson(json);

  final Money? installment;
  final List<QuoteRowDto> rows;
}

/// A row as the shared test vectors spell it (platform SPEC §7).
@JsonSerializable(createToJson: false)
class QuoteRowDto {
  const new({required this.n, required this.principalMinor, required this.interestMinor, required this.balanceMinor});

  factory fromJson(Map<String, dynamic> json) => _$QuoteRowDtoFromJson(json);

  final int n;
  final int principalMinor;
  final int interestMinor;
  final int balanceMinor;
}

/// `{id, member_no, name}`, as loans name people.
@JsonSerializable(createToJson: false)
class LoanPersonDto {
  const new({required this.id, required this.memberNo, required this.name});

  factory fromJson(Map<String, dynamic> json) => _$LoanPersonDtoFromJson(json);

  final String id;
  final String memberNo;
  final String name;

  GroupMember toDomain() => GroupMember(id: id, memberNo: memberNo, name: name);
}

/// One loan, from the list (without the schedule) or the detail view (`GET groups/{group}/loans/{loan}`).
@JsonSerializable(createToJson: false)
class LoanDto {
  const new({
    required this.id,
    required this.status,
    required this.product,
    required this.member,
    required this.principal,
    required this.fee,
    required this.netDisbursement,
    required this.interestMethod,
    required this.rateBp,
    required this.termMonths,
    required this.penaltyBp,
    required this.graceDays,
    required this.guarantors,
    this.purpose,
    this.outstanding,
    this.installments,
    this.repayments,
    this.approval,
    this.disbursedOn,
  });

  factory fromJson(Map<String, dynamic> json) => _$LoanDtoFromJson(json);

  final String id;
  final String status;
  final LoanProductRefDto product;
  final LoanPersonDto member;
  final Money principal;
  final Money fee;
  final Money netDisbursement;
  final InterestMethod interestMethod;
  final int rateBp;
  final int termMonths;
  final int penaltyBp;
  final int graceDays;
  final String? purpose;
  final List<LoanGuarantorDto> guarantors;
  final Money? outstanding;
  final List<LoanInstallmentDto>? installments;
  final List<LoanRepaymentDto>? repayments;
  final LoanApprovalDto? approval;
  final DateTime? disbursedOn;

  Loan toDomain() => Loan(
    id: id,
    status: LoanStatus.fromJson(status),
    productName: product.name,
    memberId: member.id,
    memberNo: member.memberNo,
    memberName: member.name,
    principal: principal,
    fee: fee,
    net: netDisbursement,
    interestMethod: interestMethod,
    rateBp: rateBp,
    termMonths: termMonths,
    penaltyBp: penaltyBp,
    graceDays: graceDays,
    purpose: purpose,
    guarantors: [
      for (final g in guarantors)
        LoanGuarantor(
          memberId: g.member.id,
          memberNo: g.member.memberNo,
          name: g.member.name,
          amount: g.amount,
          status: GuaranteeStatus.values.byName(g.status),
        ),
    ],
    outstanding: outstanding,
    installments: [
      for (final i in installments ?? const <LoanInstallmentDto>[])
        LoanInstallment(
          number: i.number,
          dueOn: i.dueOn,
          principal: i.principal,
          interest: i.interest,
          penalty: i.penalty,
          owed: i.owed,
          paidOn: i.paidOn,
        ),
    ],
    repayments: [
      for (final r in repayments ?? const <LoanRepaymentDto>[])
        LoanRepayment(
          id: r.id,
          amount: r.amount,
          penalty: r.penalty,
          interest: r.interest,
          principal: r.principal,
          receivedOn: r.receivedOn,
        ),
    ],
    approval: switch (approval) {
      final a? => LoanApproval(
        status: a.status,
        makerId: a.maker.id,
        makerName: a.maker.name,
        reason: a.reason,
        checkerName: a.checker?.name,
        decisionNote: a.decisionNote,
      ),
      null => null,
    },
    disbursedOn: disbursedOn,
  );
}

@JsonSerializable(createToJson: false)
class LoanProductRefDto {
  const new({required this.id, required this.name});

  factory fromJson(Map<String, dynamic> json) => _$LoanProductRefDtoFromJson(json);

  final String id;
  final String name;
}

@JsonSerializable(createToJson: false)
class LoanGuarantorDto {
  const new({required this.member, required this.amount, required this.status});

  factory fromJson(Map<String, dynamic> json) => _$LoanGuarantorDtoFromJson(json);

  final LoanPersonDto member;
  final Money amount;
  final String status;
}

@JsonSerializable(createToJson: false)
class LoanInstallmentDto {
  const new({
    required this.number,
    required this.dueOn,
    required this.principal,
    required this.interest,
    required this.penalty,
    required this.owed,
    this.paidOn,
  });

  factory fromJson(Map<String, dynamic> json) => _$LoanInstallmentDtoFromJson(json);

  final int number;
  final DateTime dueOn;
  final Money principal;
  final Money interest;
  final Money penalty;
  final Money owed;
  final DateTime? paidOn;
}

@JsonSerializable(createToJson: false)
class LoanRepaymentDto {
  const new({
    required this.id,
    required this.amount,
    required this.penalty,
    required this.interest,
    required this.principal,
    required this.receivedOn,
  });

  factory fromJson(Map<String, dynamic> json) => _$LoanRepaymentDtoFromJson(json);

  final String id;
  final Money amount;
  final Money penalty;
  final Money interest;
  final Money principal;
  final DateTime receivedOn;
}

@JsonSerializable(createToJson: false)
class LoanApprovalDto {
  const new({required this.status, required this.maker, required this.reason, this.checker, this.decisionNote});

  factory fromJson(Map<String, dynamic> json) => _$LoanApprovalDtoFromJson(json);

  final String status;
  final ApprovalPersonDto maker;
  final ApprovalPersonDto? checker;
  final String reason;
  final String? decisionNote;
}

@JsonSerializable(createToJson: false)
class ApprovalPersonDto {
  const new({required this.id, required this.name});

  factory fromJson(Map<String, dynamic> json) => _$ApprovalPersonDtoFromJson(json);

  final String id;
  final String name;
}
