import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/flavor.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Starts the app as [flavor]. Each `lib/main_<flavor>.dart` calls this and nothing else.
///
/// The config is read and checked first, so a build with a missing or wrong config stops at launch with a message
/// saying what to fix, instead of failing at its first request.
Future<void> bootstrap(Flavor flavor) async {
  WidgetsFlutterBinding.ensureInitialized();

  final config = FlavorConfig.fromEnvironment(flavor)..checkBuildFlavor(appFlavor);
  configureDependencies(config);
  // Phase 2 starts Firebase here, only when config.usesFirebase is true.

  runApp(const ChamaApp());
}
