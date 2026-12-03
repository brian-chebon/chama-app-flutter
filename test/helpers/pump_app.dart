import 'package:chama_ledger/app/theme.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The languages and themes the app ships, for tests that loop over them.
const languages = ['en', 'sw'];
const List<Brightness> brightnesses = [Brightness.light, Brightness.dark];

extension PumpApp on WidgetTester {
  /// Pumps [widget] as a page body with the app's real theme and translations.
  Future<void> pumpApp(Widget widget, {String language = 'en', Brightness brightness = Brightness.light}) {
    return pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: appTheme(brightness),
        home: Scaffold(body: widget),
      ),
    );
  }

  /// Sets a 360 x 640 dp screen (a common budget Android phone) at [textScale], undone after the test.
  void useSmallPhone({double textScale = 1}) {
    view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(view.reset);
    addTearDown(platformDispatcher.clearTextScaleFactorTestValue);
  }

  /// Checks Flutter's accessibility guidelines: 48 dp tap targets (Android and iOS), labelled targets, AA contrast.
  Future<void> expectAccessible() async {
    final semantics = ensureSemantics();
    await expectLater(this, meetsGuideline(androidTapTargetGuideline));
    await expectLater(this, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(this, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(this, meetsGuideline(textContrastGuideline));
    semantics.dispose();
  }
}
