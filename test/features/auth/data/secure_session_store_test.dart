import 'package:chama_ledger/features/auth/data/secure_session_store.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final session = Session(
    token: 'demo-token',
    expiresAt: DateTime.utc(2027, 1, 2, 6),
    user: const User(id: 1, name: 'Neema Mfano', locale: 'sw', email: 'neema.mfano@example.com'),
  );

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('has no session at first', () async {
    expect(await SecureSessionStore().read(), isNull);
  });

  test('keeps a session between launches', () async {
    await SecureSessionStore().write(session);

    expect(await SecureSessionStore().read(), session);
  });

  test('forgets it on clear', () async {
    final store = SecureSessionStore();
    await store.write(session);

    await store.clear();

    expect(await store.read(), isNull);
  });

  test("treats a value it can't read as signed out, and removes it", () async {
    FlutterSecureStorage.setMockInitialValues({'session': '{"token": 7}'});
    final store = SecureSessionStore();

    expect(await store.read(), isNull);
    expect(await const FlutterSecureStorage().read(key: 'session'), isNull);
  });
}
