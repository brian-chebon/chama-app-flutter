import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Fake extends FakeRepository {
  new({super.latency});
}

void main() {
  test('answers with the value, or not found for nothing', () async {
    final fake = _Fake(latency: Duration.zero);

    expect(await fake.respond(() => fake.found(42)), isA<Ok<int>>().having((ok) => ok.value, 'value', 42));
    expect(
      await fake.respond(() => fake.found<int>(null)),
      isA<Err<int>>().having((e) => e.failure, 'failure', isA<NotFoundFailure>()),
    );
  });

  test('fails every call with the failure it is given, until it is cleared', () async {
    final fake = _Fake(latency: Duration.zero)..failure = const NetworkFailure();

    expect(
      await fake.respond(() => const Ok(1)),
      isA<Err<int>>().having((e) => e.failure, 'failure', isA<NetworkFailure>()),
    );

    fake.failure = null;
    expect(await fake.respond(() => const Ok(1)), isA<Ok<int>>());
  });

  test('takes its latency, so the demo shows loading states', () async {
    final fake = _Fake(latency: const Duration(milliseconds: 50));
    final stopwatch = Stopwatch()..start();

    await fake.respond(() => const Ok(1));

    expect(stopwatch.elapsed, greaterThanOrEqualTo(const Duration(milliseconds: 50)));
  });
}
