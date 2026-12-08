// The README screenshots (docs/images), from the demo's fictional data on a 360 × 760 dp phone (720 × 1520 pixels). Unlike the golden
// tests, these draw real text: Roboto and the Material icons are loaded from the Flutter SDK. They live outside test/,
// so `flutter test` and CI never run them. Make them again after a screen changes:
//
//   flutter test --update-goldens tool/screenshots/readme_screenshots_test.dart
//
// and look at the images before committing them.
import 'dart:io';

import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../test/helpers/demo_app.dart';

void main() {
  setUpAll(_loadSdkFonts);
  setUp(setUpDemo);
  tearDown(getIt.reset);

  // Each screen: where the app opens, light or dark, and what to tap before the picture.
  final screens = <String, (String, ThemeMode, String?)>{
    'app-home': (Routes.home, ThemeMode.light, null),
    'app-home-dark': (Routes.home, ThemeMode.dark, null),
    'app-statement': (Routes.statement, ThemeMode.light, null),
    'app-loans': (Routes.loans, ThemeMode.light, null),
    'app-loan': (Routes.loans, ThemeMode.light, 'still owed'),
    'app-meeting': (Routes.meetings, ThemeMode.light, 'Meeting 2026-11'),
    'app-treasurer': (Routes.treasurer, ThemeMode.light, null),
  };

  for (final MapEntry(key: name, value: (path, themeMode, tap)) in screens.entries) {
    testWidgets(name, (tester) async {
      tester.view
        ..physicalSize = const Size(720, 1520)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      // The test binding draws shadows as outlines; a screenshot wants the real ones.
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      WidgetsApp.debugAllowBannerOverride = false;
      addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);

      await tester.pumpWidget(ChamaApp(locale: const Locale('en'), themeMode: themeMode, initialLocation: path));
      await tester.pumpAndSettle();
      if (tap != null) {
        await tester.tap(find.textContaining(tap).first);
        await tester.pumpAndSettle();
      }

      await expectLater(find.byType(ChamaApp), matchesGoldenFile('../../docs/images/$name.png'));
      debugDisableShadows = true;
      WidgetsApp.debugAllowBannerOverride = true;
    });
  }
}

/// Loads Roboto (the Material text font on Android) and the Material icons from the SDK running the test.
Future<void> _loadSdkFonts() async {
  final root =
      Platform.environment['FLUTTER_ROOT'] ?? File(Platform.resolvedExecutable).parent.path.split('/bin/').first;
  final fonts = Directory('$root/bin/cache/artifacts/material_fonts');
  Future<void> load(String family, Iterable<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = File('${fonts.path}/$file').readAsBytesSync();
      loader.addFont(Future.syncValue(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await load('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf', 'Roboto-Light.ttf']);
  await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
}
