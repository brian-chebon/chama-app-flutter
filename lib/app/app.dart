import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/app/theme.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The root widget: theme, languages, the router, and who is signed in. Needs `configureDependencies` first.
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
  late final AuthBloc _auth = AuthBloc(repository: getIt(), store: getIt())..add(const AuthStarted());
  late final StreamListenable _authChanges = StreamListenable(_auth.stream);

  // Made once: building a router on every rebuild would throw away the navigation stack.
  late final GoRouter _router = createRouter(
    auth: _auth,
    refresh: _authChanges,
    initialLocation: widget.initialLocation,
  );

  @override
  void dispose() {
    _router.dispose();
    _authChanges.dispose();
    unawaited(_auth.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _auth,
      child: MaterialApp.router(
        routerConfig: _router,
        onGenerateTitle: (context) => context.l10n.appTitle,
        locale: widget.locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        themeMode: widget.themeMode,
      ),
    );
  }
}
