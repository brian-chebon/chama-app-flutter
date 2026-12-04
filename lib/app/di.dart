import 'package:chama_ledger/app/flavor.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/features/auth/data/app_lock_fakes.dart';
import 'package:chama_ledger/features/auth/data/fake_auth_repository.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_ledger/features/auth/data/local_auth_device_authenticator.dart';
import 'package:chama_ledger/features/auth/data/secure_app_lock_settings.dart';
import 'package:chama_ledger/features/auth/data/secure_session_store.dart';
import 'package:chama_ledger/features/auth/domain/app_lock.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/groups/data/fake_groups_repository.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/statement/data/fake_statement_repository.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:get_it/get_it.dart';

/// The app's service locator.
///
/// Route builders read it to create a page's bloc; the widgets below only talk to that bloc (CLAUDE.md layering).
final GetIt getIt = GetIt.instance;

/// Registers what the app needs for [config]: the fake repositories over [DemoData] for the demo, and for dev and prod
/// the real ones (they arrive with the network layer). [today] is the demo history's last day; tests fix it.
void configureDependencies(FlavorConfig config, {DateTime? today}) {
  getIt
    ..registerSingleton<FlavorConfig>(config)
    // The phone's real fingerprint or PIN check in every flavor; on the web it reports itself unavailable.
    ..registerLazySingleton<DeviceAuthenticator>(LocalAuthDeviceAuthenticator.new);

  if (config.usesFakeData) {
    final demo = DemoData.seeded(today: today ?? DateTime.now());
    getIt
      ..registerSingleton<DemoData>(demo)
      ..registerLazySingleton<AuthRepository>(() => FakeAuthRepository(demo))
      ..registerLazySingleton<GroupsRepository>(() => FakeGroupsRepository(demo))
      ..registerLazySingleton<StatementRepository>(() => FakeStatementRepository(demo))
      ..registerLazySingleton<SessionStore>(InMemorySessionStore.new)
      ..registerLazySingleton<AppLockSettings>(InMemoryAppLockSettings.new);
  } else {
    getIt
      ..registerLazySingleton<SessionStore>(SecureSessionStore.new)
      ..registerLazySingleton<AppLockSettings>(SecureAppLockSettings.new);
  }
}
