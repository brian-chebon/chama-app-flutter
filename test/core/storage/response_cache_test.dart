import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/storage/app_database.dart';
import 'package:chama_ledger/core/storage/response_cache.dart';
import 'package:chama_ledger/features/auth/data/cache_clearing_session_store.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/groups/data/api_groups_repository.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/statement/data/api_statement_repository.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

// The read cache (SPEC §4): home and statements open offline with their last good answer, and nobody else's.
void main() {
  late FakeHttpAdapter http;
  late Dio dio;
  late MemoryResponseCache cache;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    http = FakeHttpAdapter();
    dio = Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http;
    cache = MemoryResponseCache();
  });

  test('home opens with the last good answer when there is no signal', () async {
    final groups = ApiGroupsRepository(dio, cache: cache);
    http.replyFixture(200, 'groups.show');
    final online = await groups.summary('g1');

    http.fail(DioExceptionType.connectionError);
    final offline = await groups.summary('g1');

    expect(offline, isA<Ok<GroupSummary>>());
    expect((offline as Ok<GroupSummary>).value, (online as Ok<GroupSummary>).value);
  });

  test('says there is no signal when nothing was saved, and never hides other failures', () async {
    final groups = ApiGroupsRepository(dio, cache: cache);

    http.fail(DioExceptionType.connectionError);
    expect(
      await groups.summary('g1'),
      isA<Err<GroupSummary>>().having((e) => e.failure, 'failure', isA<NetworkFailure>()),
    );

    http.replyFixture(200, 'groups.show');
    await groups.summary('g1');
    http.replyFixture(404, 'errors.not-found');
    expect(
      await groups.summary('g1'),
      isA<Err<GroupSummary>>().having((e) => e.failure, 'failure', isA<NotFoundFailure>()),
    );
  });

  test('keeps each statement range apart', () async {
    final statements = ApiStatementRepository(dio, cache: cache);
    http.replyFixture(200, 'members.statement');
    await statements.memberStatement(groupId: 'g1', memberId: 'm1', from: DateTime(2026));

    http.fail(DioExceptionType.connectionTimeout);
    expect(await statements.memberStatement(groupId: 'g1', memberId: 'm1', from: DateTime(2026)), isA<Ok<Object>>());
    http.fail(DioExceptionType.connectionTimeout);
    expect(await statements.memberStatement(groupId: 'g1', memberId: 'm1', from: DateTime(2025)), isA<Err<Object>>());
  });

  test('is wiped with the session, so the next person never sees it', () async {
    final sessions = CacheClearingSessionStore(InMemorySessionStore(), () => cache);
    await cache.write('groups/g1', {'x': 1});
    await sessions.write(
      Session(
        token: 't',
        expiresAt: DateTime.utc(2027),
        user: const User(id: 1, name: 'Neema Mfano', locale: 'en', phone: '+254700000001'),
      ),
    );

    await sessions.clear();

    expect(await sessions.read(), isNull);
    expect(cache.entries, isEmpty);
  });

  test('survives in drift, as JSON text, until cleared', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final drift = DriftResponseCache(() => db, now: () => DateTime.utc(2026, 12, 5));

    await drift.write('groups', [
      {'id': 'g1'},
    ]);
    await drift.write('groups', [
      {'id': 'g2'},
    ]);

    expect(await drift.read('groups'), [
      {'id': 'g2'},
    ]);
    await drift.clear();
    expect(await drift.read('groups'), isNull);
  });
}
