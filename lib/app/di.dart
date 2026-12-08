import 'package:chama_ledger/app/flavor.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/local_clock.dart';
import 'package:chama_ledger/core/native/home_screen_widget.dart';
import 'package:chama_ledger/core/native/sms_code_reader.dart';
import 'package:chama_ledger/core/network/api_client.dart';
import 'package:chama_ledger/core/network/network_status.dart';
import 'package:chama_ledger/core/network/session_expiry.dart';
import 'package:chama_ledger/core/realtime/pusher_realtime.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/realtime/realtime_api.dart';
import 'package:chama_ledger/core/storage/app_database.dart';
import 'package:chama_ledger/core/storage/drift_outbox_store.dart';
import 'package:chama_ledger/core/storage/drift_read_model_sink.dart';
import 'package:chama_ledger/core/storage/response_cache.dart';
import 'package:chama_ledger/core/sync/dio_sync_transport.dart';
import 'package:chama_ledger/core/sync/sync_engines.dart';
import 'package:chama_ledger/features/ask/data/ask_repositories.dart';
import 'package:chama_ledger/features/ask/domain/ask.dart';
import 'package:chama_ledger/features/auth/data/api_auth_repository.dart';
import 'package:chama_ledger/features/auth/data/app_lock_fakes.dart';
import 'package:chama_ledger/features/auth/data/cache_clearing_session_store.dart';
import 'package:chama_ledger/features/auth/data/fake_auth_repository.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_ledger/features/auth/data/local_auth_device_authenticator.dart';
import 'package:chama_ledger/features/auth/data/secure_app_lock_settings.dart';
import 'package:chama_ledger/features/auth/data/secure_session_store.dart';
import 'package:chama_ledger/features/auth/domain/app_lock.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/documents/data/documents_repositories.dart';
import 'package:chama_ledger/features/documents/domain/documents.dart';
import 'package:chama_ledger/features/fines/data/fines_repositories.dart';
import 'package:chama_ledger/features/fines/domain/fines.dart';
import 'package:chama_ledger/features/groups/data/api_groups_repository.dart';
import 'package:chama_ledger/features/groups/data/fake_groups_repository.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/inbox/data/inbox_repositories.dart';
import 'package:chama_ledger/features/inbox/domain/inbox.dart';
import 'package:chama_ledger/features/invites/data/invites_repositories.dart';
import 'package:chama_ledger/features/invites/domain/invites.dart';
import 'package:chama_ledger/features/loans/data/api_loans_repository.dart';
import 'package:chama_ledger/features/loans/data/fake_loans_repository.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';
import 'package:chama_ledger/features/meetings/data/meetings_repositories.dart';
import 'package:chama_ledger/features/meetings/data/minutes_summaries.dart';
import 'package:chama_ledger/features/meetings/domain/meetings.dart';
import 'package:chama_ledger/features/meetings/domain/minutes_summary.dart';
import 'package:chama_ledger/features/merry_go_round/data/merry_go_round_repositories.dart';
import 'package:chama_ledger/features/merry_go_round/domain/merry_go_round.dart';
import 'package:chama_ledger/features/monthly_notes/data/monthly_notes_repositories.dart';
import 'package:chama_ledger/features/monthly_notes/domain/monthly_notes.dart';
import 'package:chama_ledger/features/payments/data/payments_repositories.dart';
import 'package:chama_ledger/features/payments/domain/payments.dart';
import 'package:chama_ledger/features/reports/data/reports_repositories.dart';
import 'package:chama_ledger/features/reports/domain/reports.dart';
import 'package:chama_ledger/features/settings/data/account_repositories.dart';
import 'package:chama_ledger/features/settings/data/display_settings_stores.dart';
import 'package:chama_ledger/features/settings/domain/account.dart';
import 'package:chama_ledger/features/settings/domain/display.dart';
import 'package:chama_ledger/features/statement/data/api_statement_repository.dart';
import 'package:chama_ledger/features/statement/data/fake_statement_repository.dart';
import 'package:chama_ledger/features/statement/data/pdf_statement_sharer.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:chama_ledger/features/statement/domain/statement_pdf_document.dart';
import 'package:chama_ledger/features/treasurer/data/fake_treasurer_repository.dart';
import 'package:chama_ledger/features/treasurer/data/sync_treasurer_repository.dart';
import 'package:chama_ledger/features/treasurer/domain/treasurer.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';

/// The app's service locator.
///
/// Route builders read it to create a page's bloc; the widgets below only talk to that bloc (CLAUDE.md layering).
final GetIt getIt = GetIt.instance;

/// Registers what the app needs for [config]: the fake repositories over [DemoData] for the demo, and for dev and prod
/// the API client, the database and the real repositories. Tests pass [today] to fix the app's [LocalClock] and the demo
/// history's last day to that day.
///
/// Sync runs per group (platform SPEC §14), so its store and transport are factories taking the group's ID:
/// `getIt<OutboxStore>(param1: groupId)` and `getIt<SyncTransport>(param1: groupId)`.
void configureDependencies(FlavorConfig config, {DateTime? today}) {
  getIt
    ..registerSingleton<FlavorConfig>(config)
    ..registerSingleton<LocalClock>(LocalClock(today))
    // The phone's real fingerprint or PIN check in every flavor; on the web it reports itself unavailable.
    ..registerLazySingleton<DeviceAuthenticator>(LocalAuthDeviceAuthenticator.new)
    // Real in every flavor: the demo's statements make real PDFs too.
    ..registerLazySingleton<StatementSharer>(PdfStatementSharer.new)
    ..registerLazySingleton<DocumentSharer>(PrintingDocumentSharer.new)
    // For every flavor, so the auth feature always listens. Only the real API client fires it; in the demo it stays
    // quiet.
    ..registerLazySingleton<SessionExpiry>(SessionExpiry.new, dispose: (expiry) => expiry.close())
    // The home-screen widget (SPEC §3.13): Android only for now; iOS needs its WidgetKit extension first.
    ..registerLazySingleton<HomeScreenWidget>(
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? NativeHomeScreenWidget.new : NoHomeScreenWidget.new,
    );

  if (config.usesFakeData) {
    final demo = DemoData.seeded(today: today ?? DateTime.now());
    getIt
      ..registerSingleton<DemoData>(demo)
      ..registerLazySingleton<AuthRepository>(() => FakeAuthRepository(demo))
      ..registerLazySingleton<GroupsRepository>(() => FakeGroupsRepository(demo))
      ..registerLazySingleton<StatementRepository>(() => FakeStatementRepository(demo))
      ..registerLazySingleton<SessionStore>(InMemorySessionStore.new)
      ..registerLazySingleton<AppLockSettings>(InMemoryAppLockSettings.new)
      ..registerLazySingleton<DisplaySettingsStore>(InMemoryDisplaySettingsStore.new)
      ..registerLazySingleton<TreasurerRepository>(FakeTreasurerRepository.new)
      ..registerLazySingleton<LoansRepository>(() => FakeLoansRepository(demo))
      ..registerLazySingleton<MerryGoRoundRepository>(() => FakeMerryGoRoundRepository(demo))
      ..registerLazySingleton<PaymentsRepository>(() => FakePaymentsRepository(demo))
      ..registerLazySingleton<MeetingsRepository>(() => FakeMeetingsRepository(demo))
      ..registerLazySingleton<MinutesSummaries>(FakeMinutesSummaries.new)
      ..registerLazySingleton<FinesRepository>(() => FakeFinesRepository(demo))
      ..registerLazySingleton<InboxRepository>(() => FakeInboxRepository(demo))
      ..registerLazySingleton<ReportsRepository>(() => FakeReportsRepository(demo))
      ..registerLazySingleton<DocumentsRepository>(FakeDocumentsRepository.new)
      ..registerLazySingleton<AskRepository>(FakeAskRepository.new)
      ..registerLazySingleton<MonthlyNotesRepository>(() => FakeMonthlyNotesRepository(demo))
      ..registerLazySingleton<AccountRepository>(FakeAccountRepository.new)
      ..registerLazySingleton<InvitesRepository>(FakeInvitesRepository.new)
      // The demo has no platform to listen to: its screens poll their fakes as before.
      ..registerLazySingleton<Realtime>(NoRealtime.new);
  } else {
    // FlavorConfig refuses to start dev or prod without one, so it is always set here.
    final origin = config.apiBaseUrl!;
    // The sign-in text's code, read with the person's consent (Android only; docs/native.md).
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      getIt.registerLazySingleton<SmsCodeReader>(MethodChannelSmsCodeReader.new);
    }
    getIt
      ..registerLazySingleton<ResponseCache>(() => DriftResponseCache(getIt.call<AppDatabase>))
      // Clearing the session wipes the cached answers too, so the next person never sees them.
      ..registerLazySingleton<SessionStore>(
        () => CacheClearingSessionStore(
          SecureSessionStore(),
          getIt.call<ResponseCache>,
          onCleared: () async {
            await getIt<Realtime>().forget();
            await getIt<HomeScreenWidget>().clear();
          },
        ),
      )
      ..registerLazySingleton<AppLockSettings>(SecureAppLockSettings.new)
      ..registerLazySingleton<DisplaySettingsStore>(SecureDisplaySettingsStore.new)
      ..registerLazySingleton<NetworkStatus>(DeviceNetworkStatus.new)
      ..registerLazySingleton<Dio>(
        () => createApiClient(
          origin: origin,
          sessions: getIt<SessionStore>(),
          network: getIt<NetworkStatus>(),
          onUnauthenticated: getIt<SessionExpiry>().notify,
        ),
        dispose: (dio) => dio.close(),
      )
      // Live updates over Reverb (platform SPEC §15), opened only while a screen listens.
      ..registerLazySingleton<Realtime>(
        () => PusherRealtime(ApiRealtimeGateway(getIt<Dio>())),
        dispose: (realtime) => (realtime as PusherRealtime).dispose(),
      )
      ..registerLazySingleton<AppDatabase>(AppDatabase.onDevice, dispose: (db) => db.close())
      ..registerLazySingleton<AuthRepository>(
        () => ApiAuthRepository(getIt<Dio>(), deviceName: _deviceName, platform: _platform),
      )
      ..registerLazySingleton<GroupsRepository>(() => ApiGroupsRepository(getIt<Dio>(), cache: getIt<ResponseCache>()))
      ..registerLazySingleton<StatementRepository>(
        () => ApiStatementRepository(getIt<Dio>(), cache: getIt<ResponseCache>()),
      )
      ..registerLazySingleton<LoansRepository>(() => ApiLoansRepository(getIt<Dio>()))
      ..registerLazySingleton<MerryGoRoundRepository>(() => ApiMerryGoRoundRepository(getIt<Dio>()))
      ..registerLazySingleton<PaymentsRepository>(() => ApiPaymentsRepository(getIt<Dio>()))
      ..registerLazySingleton<FinesRepository>(() => ApiFinesRepository(getIt<Dio>()))
      ..registerLazySingleton<InboxRepository>(() => ApiInboxRepository(getIt<Dio>()))
      ..registerLazySingleton<ReportsRepository>(() => ApiReportsRepository(getIt<Dio>()))
      ..registerLazySingleton<DocumentsRepository>(() => ApiDocumentsRepository(getIt<Dio>()))
      ..registerLazySingleton<AskRepository>(() => ApiAskRepository(getIt<Dio>()))
      ..registerLazySingleton<MonthlyNotesRepository>(() => ApiMonthlyNotesRepository(getIt<Dio>()))
      ..registerLazySingleton<AccountRepository>(() => ApiAccountRepository(getIt<Dio>()))
      ..registerLazySingleton<InvitesRepository>(() => ApiInvitesRepository(getIt<Dio>()))
      ..registerFactoryParam<OutboxStore, String, void>((groupId, _) => DriftOutboxStore(getIt<AppDatabase>(), groupId))
      ..registerFactoryParam<SyncTransport, String, void>((groupId, _) => DioSyncTransport(getIt<Dio>(), groupId))
      // One engine per group, kept, so a group's syncs never overlap; all of them run when the signal comes back.
      ..registerLazySingleton<SyncEngines>(
        () => SyncEngines(
          (groupId) => SyncEngine(
            store: getIt<OutboxStore>(param1: groupId),
            transport: getIt<SyncTransport>(param1: groupId),
            sink: DriftReadModelSink(getIt<AppDatabase>(), groupId),
          ),
          network: getIt<NetworkStatus>(),
        ),
        dispose: (engines) => engines.close(),
      )
      ..registerLazySingleton<TreasurerRepository>(
        () => SyncTreasurerRepository(getIt<AppDatabase>(), getIt<SyncEngines>()),
      )
      ..registerLazySingleton<MeetingsRepository>(() => ApiMeetingsRepository(getIt<Dio>(), getIt<SyncEngines>()))
      ..registerLazySingleton<MinutesSummaries>(() => ApiMinutesSummaries(getIt<Dio>()));
  }
}

/// The platform's device platform: `android`, `ios` or `web` (null for desktop builds, which only developers run).
String? get _platform => kIsWeb
    ? 'web'
    : switch (defaultTargetPlatform) {
        TargetPlatform.android => 'android',
        TargetPlatform.iOS => 'ios',
        _ => null,
      };

/// What the person sees for this phone in their device list on the web. No model name: that needs another plugin and
/// adds little.
String get _deviceName => 'Chama Ledger (${_platform ?? defaultTargetPlatform.name})';
