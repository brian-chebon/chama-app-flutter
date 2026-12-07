import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/app/theme.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/native/home_screen_widget.dart';
import 'package:chama_ledger/core/network/session_expiry.dart';
import 'package:chama_ledger/core/widgets/live_refresh.dart';
import 'package:chama_ledger/features/auth/presentation/app_lock_cubit.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/auth/presentation/lock_screen.dart';
import 'package:chama_ledger/features/settings/domain/display.dart';
import 'package:chama_ledger/features/settings/presentation/display_cubit.dart';
import 'package:chama_ledger/features/settings/presentation/platform_language.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The root widget: theme, languages, the router, who is signed in, and the app lock. Needs `configureDependencies`
/// first.
class ChamaApp extends StatefulWidget {
  const new({super.key, this.locale, this.themeMode, this.initialLocation = Routes.home});

  /// Forces a language (in tests). Null uses the one picked in settings, or the phone's.
  final Locale? locale;

  /// Forces light or dark (in tests). Null uses the one picked in settings (SPEC §3.12), or the phone's.
  final ThemeMode? themeMode;

  /// Where the app opens. Tests and deep links start elsewhere.
  final String initialLocation;

  @override
  State<ChamaApp> createState() => _ChamaAppState();
}

class _ChamaAppState extends State<ChamaApp> with WidgetsBindingObserver {
  late final AuthBloc _auth = AuthBloc(repository: getIt(), store: getIt());
  late final AppLockCubit _lock = AppLockCubit(authenticator: getIt(), settings: getIt());
  late final DisplayCubit _display = DisplayCubit(getIt());
  late final StreamListenable _authChanges = StreamListenable(_auth.stream);
  late final StreamSubscription<AuthState> _lockFollowsAuth;
  late final List<StreamSubscription<Object>> _languageFollows;
  late final PlatformLanguage _platformLanguage = PlatformLanguage(
    getIt(),
    phoneLanguage: () => WidgetsBinding.instance.platformDispatcher.locale.languageCode,
  );
  late final StreamSubscription<void> _sessionExpiry;
  late final StreamSubscription<AppLockState> _widgetFollowsLock;

  // Made once: building a router on every rebuild would throw away the navigation stack.
  late final GoRouter _router = createRouter(
    auth: _auth,
    refresh: _authChanges,
    initialLocation: widget.initialLocation,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    var previous = _auth.state;
    _lockFollowsAuth = _auth.stream.listen((state) {
      _followAuth(previous, state);
      previous = state;
    });
    // A 401 from the API client signs the person out (SPEC §5). The bloc ignores repeats once signed out, so several
    // requests refused together sign out once.
    _sessionExpiry = getIt<SessionExpiry>().stream.listen((_) => _auth.add(const AuthSessionExpired()));
    // Turning the lock on blanks the home-screen widget at once; home then writes it again without the money.
    var lockWasOn = false;
    _widgetFollowsLock = _lock.stream.listen((state) {
      final on = switch (state) {
        AppLockUnlocked(:final enabled) => enabled,
        AppLockLocked() => true,
        AppLockChecking() => lockWasOn,
      };
      if (on && !lockWasOn) {
        unawaited(getIt<HomeScreenWidget>().clear());
      }
      lockWasOn = on;
    });
    // The platform's saved language follows the app's: on sign-in, and whenever it is changed in settings.
    _languageFollows = [
      _auth.stream.listen((_) => _followLanguage()),
      _display.stream.listen((_) => _followLanguage()),
    ];
    _auth.add(const AuthStarted());
    unawaited(_display.load());
  }

  /// The lock applies to a session opened from storage, not to one just signed into with a code, and goes with the
  /// person who signs out. A session that expired keeps the setting, since nobody chose to sign out, but lifts the
  /// cover so the sign-in screen shows.
  void _followAuth(AuthState previous, AuthState current) {
    switch ((previous, current)) {
      case (AuthUnknown(), AuthSignedIn()):
        unawaited(_lock.start(returning: true));
      case (AuthUnknown(), AuthSignedOut()) ||
          (AuthSignedOut(), AuthSignedIn()) ||
          (AuthSignedIn(), AuthSignedOut(expired: true)):
        unawaited(_lock.start(returning: false));
      case (AuthSignedIn(), AuthSignedOut()):
        unawaited(_lock.reset());
      case _:
        break;
    }
  }

  void _followLanguage() {
    switch (_auth.state) {
      case AuthSignedIn(:final session):
        unawaited(_platformLanguage.follow(session.user, _display.state));
      case AuthSignedOut():
        _platformLanguage.forget();
      case _:
        break;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        _lock.backgrounded();
        appRealtime.pause();
      case AppLifecycleState.resumed:
        _lock.resumed();
        appRealtime.resume();
      case AppLifecycleState.inactive || AppLifecycleState.detached:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_lockFollowsAuth.cancel());
    unawaited(_sessionExpiry.cancel());
    unawaited(_widgetFollowsLock.cancel());
    for (final subscription in _languageFollows) {
      unawaited(subscription.cancel());
    }
    _router.dispose();
    _authChanges.dispose();
    unawaited(_lock.close());
    unawaited(_auth.close());
    unawaited(_display.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _auth),
        BlocProvider.value(value: _lock),
        BlocProvider.value(value: _display),
      ],
      child: BlocBuilder<DisplayCubit, DisplayPreferences>(
        builder: (context, display) => MaterialApp.router(
          routerConfig: _router,
          onGenerateTitle: (context) => context.l10n.appTitle,
          locale: widget.locale ?? display.locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          themeMode: widget.themeMode ?? display.themeMode,
          builder: (context, child) => _LockCover(child: child!),
        ),
      ),
    );
  }
}

/// Covers the screens while the app is locked, or while it is still finding out whether it is. The screens stay
/// underneath, so unlocking returns to the same place, but hidden from screen readers.
class _LockCover extends StatelessWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<AppLockCubit>().state;

    return Stack(
      children: [
        ExcludeSemantics(excluding: lock is! AppLockUnlocked, child: child),
        switch (lock) {
          AppLockChecking() => const Scaffold(),
          AppLockLocked() => const LockScreen(),
          AppLockUnlocked() => const SizedBox.shrink(),
        },
      ],
    );
  }
}
