import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/app/theme.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The root widget: theme, languages and the router.
class ChamaApp extends StatefulWidget {
  const new({super.key, this.locale, this.themeMode = ThemeMode.system, this.initialLocation = Routes.home});

  /// Forces a language (in tests, and later from the language setting). Null follows the phone.
  final Locale? locale;

  /// Light, dark or the phone's choice. The settings screen (SPEC §3.12) will let people pick.
  final ThemeMode themeMode;

  /// Where the app opens. Tests and deep links start elsewhere.
  final String initialLocation;

  @override
  State<ChamaApp> createState() => _ChamaAppState();
}

class _ChamaAppState extends State<ChamaApp> {
  // Made once: building a router on every rebuild would throw away the navigation stack.
  late final GoRouter _router = createRouter(initialLocation: widget.initialLocation);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      routerConfig: _router,
      onGenerateTitle: (context) => context.l10n.appTitle,
      locale: widget.locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      themeMode: widget.themeMode,
    );
  }
}
