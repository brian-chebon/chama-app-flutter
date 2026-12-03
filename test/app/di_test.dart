import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/flavor.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/features/auth/data/fake_auth_repository.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_ledger/features/auth/data/secure_session_store.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/groups/data/fake_groups_repository.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/statement/data/fake_statement_repository.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(getIt.reset);

  test('registers the flavor config, so repositories can be chosen from it', () {
    final config = FlavorConfig.parse(Flavor.demo, const {});

    configureDependencies(config);

    expect(getIt<FlavorConfig>(), same(config));
  });

  test('the demo gets the fake repositories over data that ends today', () {
    configureDependencies(FlavorConfig.parse(Flavor.demo, const {}), today: DateTime(2026, 12, 3, 9, 30));

    expect(getIt<DemoData>().today, DateTime(2026, 12, 3));
    expect(getIt<AuthRepository>(), isA<FakeAuthRepository>());
    expect(getIt<GroupsRepository>(), isA<FakeGroupsRepository>());
    expect(getIt<StatementRepository>(), isA<FakeStatementRepository>());
    expect(getIt<SessionStore>(), isA<InMemorySessionStore>());
  });

  test('dev and prod get no fakes, and keep the session in secure storage', () {
    configureDependencies(FlavorConfig.parse(Flavor.dev, const {'API_BASE_URL': 'http://10.0.2.2'}));

    expect(getIt.isRegistered<DemoData>(), isFalse);
    expect(getIt.isRegistered<GroupsRepository>(), isFalse);
    expect(getIt<SessionStore>(), isA<SecureSessionStore>());
  });
}
