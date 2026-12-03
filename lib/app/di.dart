import 'package:chama_ledger/app/flavor.dart';
import 'package:get_it/get_it.dart';

/// The app's service locator.
///
/// Route builders read it to create a page's bloc; the widgets below only talk to that bloc (CLAUDE.md layering).
final GetIt getIt = GetIt.instance;

/// Registers what the app needs for [config]. As features arrive, each registers its repository here: the fake one
/// for the demo (`config.usesFakeData`), the real one for dev and prod.
void configureDependencies(FlavorConfig config) {
  getIt.registerSingleton<FlavorConfig>(config);
}
