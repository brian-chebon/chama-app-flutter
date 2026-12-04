import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/loans/data/loans_dtos.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';
import 'package:dio/dio.dart';

/// [LoansRepository] over API v1 (platform SPEC §7, §13).
final class ApiLoansRepository implements LoansRepository {
  new(this._dio);

  final Dio _dio;
  final _products = <String, LoanProduct>{};

  @override
  Future<Result<List<LoanProduct>>> products(String groupId) => guard(() async {
    final response = await _dio.get<Object?>('${_group(groupId)}/loan-products');
    final products = [
      for (final p in dataOf<List<Object?>>(response)) LoanProductDto.fromJson(p! as Map<String, dynamic>).toDomain(),
    ];
    _products.addAll({for (final p in products) p.id: p});
    return products;
  });

  @override
  Future<Result<LoanQuote>> quote(String groupId, {required String productId, required Money principal}) =>
      guard(() async {
        final response = await _dio.post<Object?>(
          '${_group(groupId)}/loan-products/${Uri.encodeComponent(productId)}/quote',
          data: {'principal_minor': principal.minor},
        );
        final product = _products[productId] ?? (throw StateError('Load the products before quoting'));
        return LoanQuoteDto.fromJson(dataOf<Map<String, dynamic>>(response)).toDomain(product);
      });

  @override
  Future<Result<List<Loan>>> loans(String groupId) => guard(() async {
    final response = await _dio.get<Object?>('${_group(groupId)}/loans', queryParameters: {'per_page': 100});
    return [for (final l in dataOf<List<Object?>>(response)) LoanDto.fromJson(l! as Map<String, dynamic>).toDomain()];
  });

  @override
  Future<Result<Loan>> loan(String groupId, String loanId) => _one(() => _dio.get<Object?>(_loan(groupId, loanId)));

  @override
  Future<Result<List<GroupMember>>> members(String groupId) => guard(() async {
    final response = await _dio.get<Object?>(
      '${_group(groupId)}/members',
      queryParameters: {'status': 'active', 'per_page': 100},
    );
    return [
      for (final m in dataOf<List<Object?>>(response)) LoanPersonDto.fromJson(m! as Map<String, dynamic>).toDomain(),
    ];
  });

  @override
  Future<Result<Loan>> apply(
    String groupId, {
    required String productId,
    required Money principal,
    required List<Pledge> guarantors,
    String? purpose,
  }) => _one(
    () => _dio.post<Object?>(
      '${_group(groupId)}/loans',
      data: {
        'product_id': productId,
        'principal_minor': principal.minor,
        'purpose': ?purpose,
        'guarantors': [
          for (final g in guarantors) {'member_id': g.memberId, 'amount_minor': g.amount.minor},
        ],
      },
    ),
  );

  @override
  Future<Result<Loan>> guarantee(String groupId, String loanId, {required bool accept}) =>
      _one(() => _dio.post<Object?>('${_loan(groupId, loanId)}/guarantee', data: {'approve': accept}));

  @override
  Future<Result<Loan>> submit(String groupId, String loanId) =>
      _one(() => _dio.post<Object?>('${_loan(groupId, loanId)}/submit'));

  @override
  Future<Result<Loan>> cancel(String groupId, String loanId) =>
      _one(() => _dio.post<Object?>('${_loan(groupId, loanId)}/cancel'));

  @override
  Future<Result<Loan>> recommend(String groupId, String loanId, {required String reason}) =>
      _one(() => _dio.post<Object?>('${_loan(groupId, loanId)}/recommend', data: {'reason': reason}));

  @override
  Future<Result<Loan>> decide(String groupId, String loanId, {required bool approve, String? note}) =>
      _one(() => _dio.post<Object?>('${_loan(groupId, loanId)}/decision', data: {'approve': approve, 'note': ?note}));

  Future<Result<Loan>> _one(Future<Response<Object?>> Function() request) =>
      guard(() async => LoanDto.fromJson(dataOf<Map<String, dynamic>>(await request())).toDomain());

  static String _group(String groupId) => 'groups/${Uri.encodeComponent(groupId)}';

  static String _loan(String groupId, String loanId) => '${_group(groupId)}/loans/${Uri.encodeComponent(loanId)}';
}
