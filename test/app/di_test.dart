import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/flavor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(getIt.reset);

  test('registers the flavor config, so repositories can be chosen from it', () {
    final config = FlavorConfig.parse(Flavor.demo, const {});

    configureDependencies(config);

    expect(getIt<FlavorConfig>(), same(config));
  });
}
