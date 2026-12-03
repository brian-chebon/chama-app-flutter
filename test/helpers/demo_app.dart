import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/flavor.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';

/// Registers the demo's dependencies, with history ending on 2026-12-03, and signs in as the demo user unless
/// [signedIn] is false. Pair it with `tearDown(getIt.reset)`.
Future<void> setUpDemo({bool signedIn = true}) async {
  configureDependencies(FlavorConfig.parse(Flavor.demo, const {}), today: DateTime(2026, 12, 3));
  if (signedIn) {
    final session = Session(
      token: 'demo-token',
      expiresAt: DateTime.now().add(const Duration(days: 30)),
      user: getIt<DemoData>().user,
    );
    await getIt<SessionStore>().write(session);
  }
}
