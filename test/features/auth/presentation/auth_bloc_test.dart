import 'package:bloc_test/bloc_test.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/features/auth/data/fake_auth_repository.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
  final now = DateTime(2026, 12, 3, 10);
  final session = Session(token: 'demo-token', expiresAt: DateTime(2027, 1, 2), user: demo.user);
  final expired = session.copyWith(expiresAt: now);
  late FakeAuthRepository repository;
  late InMemorySessionStore store;

  setUp(() {
    repository = FakeAuthRepository(demo, latency: Duration.zero);
    store = InMemorySessionStore();
  });

  AuthBloc build() => AuthBloc(repository: repository, store: store, now: () => now);

  test('starts unknown, until the saved session is read', () {
    expect(build().state, const AuthState.unknown());
  });

  blocTest<AuthBloc, AuthState>(
    'is signed out at launch with no saved session',
    build: build,
    act: (bloc) => bloc.add(const AuthStarted()),
    expect: () => [const AuthState.signedOut()],
  );

  blocTest<AuthBloc, AuthState>(
    'is signed in at launch with a saved session',
    setUp: () => store = InMemorySessionStore(session),
    build: build,
    act: (bloc) => bloc.add(const AuthStarted()),
    expect: () => [AuthState.signedIn(session)],
  );

  blocTest<AuthBloc, AuthState>(
    'forgets a saved session that has expired, and says so',
    setUp: () => store = InMemorySessionStore(expired),
    build: build,
    act: (bloc) => bloc.add(const AuthStarted()),
    expect: () => [const AuthState.signedOut(expired: true)],
    verify: (_) async => expect(await store.read(), isNull),
  );

  blocTest<AuthBloc, AuthState>(
    'saves a new session',
    build: build,
    act: (bloc) => bloc.add(AuthSessionCreated(session)),
    expect: () => [AuthState.signedIn(session)],
    verify: (_) async => expect(await store.read(), session),
  );

  blocTest<AuthBloc, AuthState>(
    'signs out and forgets the session',
    setUp: () => store = InMemorySessionStore(session),
    build: build,
    seed: () => AuthState.signedIn(session),
    act: (bloc) => bloc.add(const AuthSignOutRequested()),
    expect: () => [const AuthState.signedOut()],
    verify: (_) async => expect(await store.read(), isNull),
  );

  blocTest<AuthBloc, AuthState>(
    'signs out with no signal too',
    setUp: () => store = InMemorySessionStore(session),
    build: () {
      repository.failure = const NetworkFailure();
      return build();
    },
    seed: () => AuthState.signedIn(session),
    act: (bloc) => bloc.add(const AuthSignOutRequested()),
    expect: () => [const AuthState.signedOut()],
    verify: (_) async => expect(await store.read(), isNull),
  );

  blocTest<AuthBloc, AuthState>(
    'ends the session when the platform refuses the token',
    setUp: () => store = InMemorySessionStore(session),
    build: build,
    seed: () => AuthState.signedIn(session),
    act: (bloc) => bloc.add(const AuthSessionExpired()),
    expect: () => [const AuthState.signedOut(expired: true)],
    verify: (_) async => expect(await store.read(), isNull),
  );

  blocTest<AuthBloc, AuthState>(
    'ignores a refused token when nobody is signed in',
    build: build,
    seed: () => const AuthState.signedOut(),
    act: (bloc) => bloc.add(const AuthSessionExpired()),
    expect: () => <AuthState>[],
  );
}
