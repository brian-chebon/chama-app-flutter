import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/flavor.dart';
import 'package:chama_ledger/app/not_found_page.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/native/sms_code_reader.dart';
import 'package:chama_ledger/core/network/network_status.dart';
import 'package:chama_ledger/core/widgets/live_refresh.dart';
import 'package:chama_ledger/features/ask/domain/ask.dart';
import 'package:chama_ledger/features/ask/presentation/ask_cubit.dart';
import 'package:chama_ledger/features/ask/presentation/ask_page.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/auth/presentation/sign_in_bloc.dart';
import 'package:chama_ledger/features/auth/presentation/sign_in_page.dart';
import 'package:chama_ledger/features/documents/presentation/documents_page.dart';
import 'package:chama_ledger/features/fines/presentation/fines_page.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/home/presentation/home_cubit.dart';
import 'package:chama_ledger/features/home/presentation/home_page.dart';
import 'package:chama_ledger/features/inbox/presentation/inbox_page.dart';
import 'package:chama_ledger/features/invites/domain/invites.dart';
import 'package:chama_ledger/features/invites/presentation/join_cubit.dart';
import 'package:chama_ledger/features/invites/presentation/join_page.dart';
import 'package:chama_ledger/features/loans/presentation/apply_loan_page.dart';
import 'package:chama_ledger/features/loans/presentation/loan_page.dart';
import 'package:chama_ledger/features/loans/presentation/loans_page.dart';
import 'package:chama_ledger/features/meetings/domain/meetings.dart';
import 'package:chama_ledger/features/meetings/domain/minutes_summary.dart';
import 'package:chama_ledger/features/meetings/presentation/meeting_cubit.dart';
import 'package:chama_ledger/features/meetings/presentation/meeting_page.dart';
import 'package:chama_ledger/features/meetings/presentation/meetings_page.dart';
import 'package:chama_ledger/features/meetings/presentation/minutes_summary_cubit.dart';
import 'package:chama_ledger/features/merry_go_round/presentation/merry_go_round_page.dart';
import 'package:chama_ledger/features/monthly_notes/domain/monthly_notes.dart';
import 'package:chama_ledger/features/payments/domain/payments.dart';
import 'package:chama_ledger/features/payments/presentation/pay_page.dart';
import 'package:chama_ledger/features/reports/presentation/reports_page.dart';
import 'package:chama_ledger/features/settings/presentation/close_account_cubit.dart';
import 'package:chama_ledger/features/settings/presentation/close_account_page.dart';
import 'package:chama_ledger/features/settings/presentation/settings_page.dart';
import 'package:chama_ledger/features/statement/presentation/statement_cubit.dart';
import 'package:chama_ledger/features/statement/presentation/statement_page.dart';
import 'package:chama_ledger/features/treasurer/presentation/treasurer_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Every path in the app, written once for links, notifications and deep links (SPEC §3.10, §3.11).
abstract final class Routes {
  static const home = '/';

  /// Shown for the moment it takes to read the saved session at launch.
  static const starting = '/starting';

  static const signIn = '/sign-in';

  /// The person's statement in the selected group.
  static const statement = '/statement';

  /// The treasurer's cash screen (app SPEC §3, item 8).
  static const treasurer = '/treasurer';

  /// Loans (app SPEC §3, item 5).
  static const loans = '/loans';

  static const applyLoan = '/loans/apply';

  static String loan(String id) => '/loans/${Uri.encodeComponent(id)}';

  /// The merry-go-round (app SPEC §3, item 6).
  static const merryGoRound = '/merry-go-round';

  /// The app lock, notifications, phones signed in and sign out (SPEC §3.12).
  static const settings = '/settings';

  /// Closing the account, from settings.
  static const closeAccount = '/settings/close-account';

  /// The group's books, for officials (the platform's SPEC §19).
  static const reports = '/reports';
  static const documents = '/documents';
  static const ask = '/ask';

  /// Messages from every group (SPEC §3.10).
  static const inbox = '/inbox';

  /// Fines and the group's rules.
  static const fines = '/fines';

  /// Meetings (app SPEC §3, item 7).
  static const meetings = '/meetings';

  static String meeting(String id) => '/meetings/${Uri.encodeComponent(id)}';

  /// A join link's invite (SPEC §3.11). The platform's `https://<domain>/join/<id>` opens here through App Links.
  static String join(String inviteId) => '/join/${Uri.encodeComponent(inviteId)}';

  /// Paying by M-Pesa (app SPEC §3, item 3), for [scheduleId] when given.
  static String pay([String? scheduleId]) =>
      Uri(path: '/pay', queryParameters: scheduleId == null ? null : {'schedule': scheduleId}).toString();

  /// Paying one of the person's fines by M-Pesa: [owed] and [title] are shown as the fines screen had them.
  static String payFine(String fineId, {required Money owed, required String title}) => Uri(
    path: '/pay/fine/${Uri.encodeComponent(fineId)}',
    queryParameters: {'owed': '${owed.minor}', 'title': title},
  ).toString();

  /// A repayment on the person's loan by M-Pesa, up to [owed].
  static String payLoan(String loanId, {required Money owed, required String title}) => Uri(
    path: '/pay/loan/${Uri.encodeComponent(loanId)}',
    queryParameters: {'owed': '${owed.minor}', 'title': title},
  ).toString();
}

/// The app's router. [initialLocation] lets tests start on any path, as a deep link would.
///
/// - [auth] decides who sees what: nobody gets past sign-in without a session, and a signed-in person never sees it.
///   A link opened while signed out is kept in `?from=` and opened after sign-in.
/// - An unknown path, such as a notification for a screen this version doesn't have, shows [NotFoundPage] instead of
///   crashing.
GoRouter createRouter({required AuthBloc auth, required Listenable refresh, String initialLocation = Routes.home}) =>
    GoRouter(
      initialLocation: initialLocation,
      refreshListenable: refresh,
      redirect: (context, state) => authRedirect(auth.state, state.uri),
      routes: [
        // The signed-in screens share the person's groups. Signing out leaves the shell and drops them, so the next
        // person to sign in never sees the last one's.
        ShellRoute(
          builder: (context, state, child) =>
              BlocProvider(create: (context) => _loaded(GroupsCubit(getIt<GroupsRepository>())), child: child),
          routes: [
            GoRoute(
              path: Routes.home,
              builder: (context, state) => BlocProvider(
                create: (context) => HomeCubit(groups: getIt(), statements: getIt(), clock: getIt()),
                child: HomePage(
                  network: getIt.isRegistered<NetworkStatus>() ? getIt() : null,
                  invites: getIt.isRegistered<InvitesRepository>() ? getIt() : null,
                  notes: getIt.isRegistered<MonthlyNotesRepository>() ? getIt() : null,
                ),
              ),
            ),
            GoRoute(
              path: Routes.statement,
              builder: (context, state) => BlocProvider(
                create: (context) => StatementCubit(getIt(), sharer: getIt()),
                child: StatementPage(clock: getIt()),
              ),
            ),
            GoRoute(path: Routes.treasurer, builder: (context, state) => const TreasurerPage()),
            GoRoute(path: Routes.loans, builder: (context, state) => const LoansPage()),
            GoRoute(path: Routes.merryGoRound, builder: (context, state) => const MerryGoRoundPage()),
            GoRoute(path: Routes.meetings, builder: (context, state) => const MeetingsPage()),
            GoRoute(path: Routes.fines, builder: (context, state) => const FinesPage()),
            GoRoute(path: Routes.inbox, builder: (context, state) => const InboxPage()),
            GoRoute(path: Routes.reports, builder: (context, state) => const ReportsPage()),
            GoRoute(path: Routes.documents, builder: (context, state) => const DocumentsPage()),
            GoRoute(
              path: Routes.ask,
              builder: (context, state) => switch (context.read<GroupsCubit>().state) {
                GroupsLoaded(:final selected) => BlocProvider(
                  key: ValueKey(selected.group.id),
                  create: (context) {
                    final cubit = AskCubit(getIt<AskRepository>(), selected.group.id, live: appRealtime.mine());
                    unawaited(cubit.load());
                    return cubit;
                  },
                  child: const AskPage(),
                ),
                _ => const Scaffold(),
              },
            ),
            GoRoute(path: Routes.settings, builder: (context, state) => const SettingsPage()),
            GoRoute(
              path: Routes.closeAccount,
              builder: (context, state) => BlocProvider(
                create: (context) => CloseAccountCubit(
                  auth: getIt(),
                  account: getIt(),
                  phone: switch (context.read<AuthBloc>().state) {
                    AuthSignedIn(:final session) => session.user.phone,
                    _ => null,
                  },
                ),
                child: const CloseAccountPage(),
              ),
            ),
            GoRoute(
              path: '/meetings/:id',
              builder: (context, state) => switch (context.read<GroupsCubit>().state) {
                GroupsLoaded(:final selected) => MultiBlocProvider(
                  key: ValueKey('${selected.group.id}/${state.pathParameters['id']}'),
                  providers: [
                    BlocProvider(
                      create: (context) {
                        final cubit = MeetingCubit(
                          getIt<MeetingsRepository>(),
                          selected.group.id,
                          state.pathParameters['id']!,
                          official: selected.role.isOfficial,
                          live: appRealtime.group(selected.group.id),
                        );
                        unawaited(cubit.load());
                        return cubit;
                      },
                    ),
                    // Made only when the page shows the AI card: an official, with draft minutes.
                    BlocProvider(
                      create: (context) {
                        final cubit = MinutesSummaryCubit(
                          getIt<MinutesSummaries>(),
                          selected.group.id,
                          state.pathParameters['id']!,
                          live: appRealtime.mine(),
                        );
                        unawaited(cubit.load());
                        return cubit;
                      },
                    ),
                  ],
                  child: const MeetingPage(),
                ),
                _ => const Scaffold(),
              },
            ),
            GoRoute(
              path: '/join/:invite',
              builder: (context, state) => BlocProvider(
                key: ValueKey(state.pathParameters['invite']),
                create: (context) {
                  final cubit = JoinCubit(getIt<InvitesRepository>(), state.pathParameters['invite']!);
                  unawaited(cubit.load());
                  return cubit;
                },
                child: const JoinPage(),
              ),
            ),
            GoRoute(
              path: '/pay',
              builder: (context, state) => PayPage(scheduleId: state.uri.queryParameters['schedule']),
            ),
            GoRoute(
              path: '/pay/fine/:id',
              builder: (context, state) => PayDuePage(
                target: PaymentTarget.fine(state.pathParameters['id']!),
                owed: _owed(state),
                title: state.uri.queryParameters['title'] ?? '',
              ),
            ),
            GoRoute(
              path: '/pay/loan/:id',
              builder: (context, state) => PayDuePage(
                target: PaymentTarget.loan(state.pathParameters['id']!),
                owed: _owed(state),
                title: state.uri.queryParameters['title'] ?? '',
              ),
            ),
            // Before /loans/:id, so "apply" isn't read as a loan ID.
            GoRoute(path: Routes.applyLoan, builder: (context, state) => const ApplyLoanPage()),
            GoRoute(
              path: '/loans/:id',
              builder: (context, state) => LoanPage(loanId: state.pathParameters['id']!),
            ),
          ],
        ),
        GoRoute(path: Routes.starting, builder: (context, state) => const Scaffold()),
        GoRoute(
          path: Routes.signIn,
          builder: (context, state) => BlocProvider(
            create: (context) => SignInBloc(getIt<AuthRepository>()),
            child: SignInPage(
              demoCode: getIt<FlavorConfig>().usesFakeData ? DemoData.otp : null,
              smsCodeReader: getIt.isRegistered<SmsCodeReader>() ? getIt<SmsCodeReader>() : null,
            ),
          ),
        ),
      ],
      errorBuilder: (context, state) => const NotFoundPage(),
    );

GroupsCubit _loaded(GroupsCubit cubit) {
  unawaited(cubit.load());
  return cubit;
}

/// Where [uri] should go instead for [auth], or null to stay.
@visibleForTesting
String? authRedirect(AuthState auth, Uri uri) {
  final path = uri.path;
  final from = _from(uri);

  return switch (auth) {
    AuthUnknown() => path == Routes.starting ? null : _withFrom(Routes.starting, uri.toString()),
    AuthSignedOut() => path == Routes.signIn ? null : _withFrom(Routes.signIn, from ?? uri.toString()),
    AuthSignedIn() => path == Routes.signIn || path == Routes.starting ? from ?? Routes.home : null,
  };
}

String _withFrom(String path, String from) =>
    from == Routes.home || from.startsWith(Routes.starting) || from.startsWith(Routes.signIn)
    ? path
    : Uri(path: path, queryParameters: {'from': from}).toString();

/// The `from` link, only if it is a path inside the app.
String? _from(Uri uri) => switch (uri.queryParameters['from']) {
  final from? when from.startsWith('/') && !from.startsWith('//') => from,
  _ => null,
};

/// Tells the router to run its redirect again whenever a stream emits, such as an [AuthBloc]'s states.
class StreamListenable extends ChangeNotifier {
  new(Stream<Object?> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _subscription;

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}

/// What the fines or loan screen said was owed, from the link; a link with nothing usable owes nothing, so the
/// payment form refuses every amount instead of guessing one.
Money _owed(GoRouterState state) => Money.ofMinor(int.tryParse(state.uri.queryParameters['owed'] ?? '') ?? 0);
