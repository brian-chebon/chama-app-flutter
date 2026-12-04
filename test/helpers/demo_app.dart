import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/flavor.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/features/auth/data/app_lock_fakes.dart';
import 'package:chama_ledger/features/auth/domain/app_lock.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/statement/data/pdf_statement_sharer.dart';
import 'package:chama_ledger/features/statement/domain/statement_pdf_document.dart';

/// Registers the demo's dependencies, with history ending on 2026-12-03, and signs in as the demo user unless
/// [signedIn] is false. Pair it with `tearDown(getIt.reset)`.
///
/// [phone] stands in for the phone's fingerprint or PIN check: by default a phone without one, so the app lock is
/// never offered. (The real local_auth call never answers inside a widget test.) [appLock] turns the lock on.
///
/// Sharing a statement goes to a `FakeStatementSharer`, for the same reason: `getIt<StatementSharer>()` records it.
Future<void> setUpDemo({bool signedIn = true, DeviceAuthenticator? phone, bool appLock = false}) async {
  configureDependencies(FlavorConfig.parse(Flavor.demo, const {}), today: DateTime(2026, 12, 3));
  await getIt.unregister<DeviceAuthenticator>();
  await getIt.unregister<StatementSharer>();
  getIt
    ..registerSingleton<DeviceAuthenticator>(phone ?? FakeDeviceAuthenticator(available: false))
    ..registerSingleton<StatementSharer>(FakeStatementSharer());
  await getIt<AppLockSettings>().setEnabled(enabled: appLock);
  if (signedIn) {
    final session = Session(
      token: 'demo-token',
      expiresAt: DateTime.now().add(const Duration(days: 30)),
      user: getIt<DemoData>().user,
    );
    await getIt<SessionStore>().write(session);
  }
}
