import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/flavor.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/local_clock.dart';
import 'package:chama_ledger/core/network/session_expiry.dart';
import 'package:chama_ledger/core/realtime/pusher_realtime.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/storage/response_cache.dart';
import 'package:chama_ledger/core/sync/dio_sync_transport.dart';
import 'package:chama_ledger/features/ask/data/ask_repositories.dart';
import 'package:chama_ledger/features/ask/domain/ask.dart';
import 'package:chama_ledger/features/auth/data/api_auth_repository.dart';
import 'package:chama_ledger/features/auth/data/fake_auth_repository.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/documents/data/documents_repositories.dart';
import 'package:chama_ledger/features/documents/domain/documents.dart';
import 'package:chama_ledger/features/groups/data/api_groups_repository.dart';
import 'package:chama_ledger/features/groups/data/fake_groups_repository.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/meetings/data/minutes_summaries.dart';
import 'package:chama_ledger/features/meetings/domain/minutes_summary.dart';
import 'package:chama_ledger/features/monthly_notes/data/monthly_notes_repositories.dart';
import 'package:chama_ledger/features/monthly_notes/domain/monthly_notes.dart';
import 'package:chama_ledger/features/statement/data/api_statement_repository.dart';
import 'package:chama_ledger/features/statement/data/fake_statement_repository.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:dio/dio.dart';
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
    expect(getIt<LocalClock>().today(), DateTime(2026, 12, 3), reason: 'the app asks for the same days the demo holds');
    expect(getIt<AuthRepository>(), isA<FakeAuthRepository>());
    expect(getIt<GroupsRepository>(), isA<FakeGroupsRepository>());
    expect(getIt<StatementRepository>(), isA<FakeStatementRepository>());
    // No platform to listen to in the demo.
    expect(getIt<Realtime>(), isA<NoRealtime>());
    expect(getIt<MinutesSummaries>(), isA<FakeMinutesSummaries>());
    expect(getIt<DocumentsRepository>(), isA<FakeDocumentsRepository>());
    expect(getIt<AskRepository>(), isA<FakeAskRepository>());
    expect(getIt<MonthlyNotesRepository>(), isA<FakeMonthlyNotesRepository>());
    expect(getIt<SessionStore>(), isA<InMemorySessionStore>());
    // Registered for every flavor so the auth feature can always listen; nothing fires it in the demo.
    expect(getIt.isRegistered<SessionExpiry>(), isTrue);
  });

  test('dev and prod get no fakes, and keep the session in secure storage', () {
    configureDependencies(FlavorConfig.parse(Flavor.dev, const {'API_BASE_URL': 'http://10.0.2.2'}));

    expect(getIt.isRegistered<DemoData>(), isFalse);
    // Secure storage, wrapped so clearing the session also wipes the read cache.
    expect(getIt.isRegistered<SessionStore>(), isTrue);
    expect(getIt.isRegistered<ResponseCache>(), isTrue);
  });

  test('dev and prod get the real repositories on an API client for the flavor origin', () {
    configureDependencies(FlavorConfig.parse(Flavor.dev, const {'API_BASE_URL': 'http://10.0.2.2'}));

    expect(getIt<AuthRepository>(), isA<ApiAuthRepository>());
    expect(getIt<GroupsRepository>(), isA<ApiGroupsRepository>());
    expect(getIt<StatementRepository>(), isA<ApiStatementRepository>());
    expect(getIt<Realtime>(), isA<PusherRealtime>());
    expect(getIt<MinutesSummaries>(), isA<ApiMinutesSummaries>());
    expect(getIt<DocumentsRepository>(), isA<ApiDocumentsRepository>());
    expect(getIt<AskRepository>(), isA<ApiAskRepository>());
    expect(getIt<MonthlyNotesRepository>(), isA<ApiMonthlyNotesRepository>());
    expect(getIt<Dio>().options.baseUrl, 'http://10.0.2.2/api/v1/');
    expect(getIt.isRegistered<SessionExpiry>(), isTrue);
  });

  test('sync gets a store and a transport per group', () {
    configureDependencies(FlavorConfig.parse(Flavor.dev, const {'API_BASE_URL': 'http://10.0.2.2'}));

    // Resolving the store would open the database file, which a unit test has no folder for, so only check the
    // registration; drift_outbox_store_test covers the store itself.
    expect(getIt.isRegistered<OutboxStore>(), isTrue);
    expect(
      getIt<SyncTransport>(param1: 'group-a'),
      isA<DioSyncTransport>().having((t) => t.groupId, 'groupId', 'group-a'),
    );
  });
}
