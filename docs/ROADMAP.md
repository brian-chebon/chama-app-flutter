# Roadmap

Work top to bottom. Each phase ends with something installable and green CI. Tick tasks as they're merged. Section
references (§) point to `docs/SPEC.md`. "Platform" means the sibling repo `chama-platform-laravel`, which must ship the
matching API pieces first.

> **Scope for v1.0 (decided 2026-12-08).** This is a portfolio project, so v1.0 is the demo: every screen works on the
> built-in data, in the browser (GitHub Pages, deployed from `main` by `.github/workflows/release.yml`) and on Android
> (the APK attached to each GitHub release). Items still unticked below are **parked**: each is built only if a job
> being applied for asks for it. That includes the Google Play release, which needs a $25 account and 12 testers for
> 14 days, and whose rules for loan apps in Kenya may ask for a licence.

## Phase 0: setup

- [x] Tools from `docs/SETUP.md` §1. `flutter doctor -v` is clean for Android and web, and an Android emulator (API 35+)
  exists. (Ruby/Fastlane waits for Phase 4.)
- [x] With Brian, confirm the product name and the **application ID** (permanent after the first Play upload).
- [x] Scaffold with `flutter create . --project-name <snake_case_name> --org <reverse-domain> --platforms android,ios,web`.
  - The folder isn't empty: keep `CLAUDE.md`, `README.md`, `.gitignore` and `docs/`.
  - The project name must be a valid Dart package name; the folder name is not.
- [x] Lints: `analysis_options.yaml` with very_good_analysis (or flutter_lints plus strict rules). Codegen with
  build_runner. gen-l10n with `en` and `sw`.
  - 2026-12-03: very_good_analysis 11.1 at page width 120; freezed + json_serializable (snake_case, checked);
    gen-l10n into `lib/core/l10n/`. The two Kiswahili strings await Brian's review.
- [x] Flavors `demo`/`dev`/`prod` (Android `productFlavors` and the three entry points). Demo mode runs without Firebase
  (§2).
  - 2026-12-03: `lib/app/flavor.dart` reads and checks the config at launch; per-flavor manifests (INTERNET, dev-only
    cleartext). Firebase itself arrives in Phase 2, behind `FlavorConfig.usesFirebase`.
- [x] `.github/workflows/ci.yml`:
  - format, analyze, and tests with coverage;
  - builds of the demo APK and web;
  - a macOS job running `flutter build ios --no-codesign`;
  - badges in the README.
  - 2026-12-03: four jobs (checks, demo APK, web, iOS). Coverage and the APK size go to the run summary; the APK, web
    build and lcov file are kept 14 days as artifacts.
- [x] Repo files: LICENSE (MIT unless Brian says otherwise), PR template, and Dependabot for pub and actions.
- [x] ADRs:
  - 0001: record decisions.
  - 0002: BLoC.
  - 0003: offline outbox.
  - 0004: flavors and demo mode.
- [ ] **Google Play Console** (Brian's account, $25):
  - create the app and upload the first AAB **by hand** to internal testing;
  - start recruiting **12 testers for closed testing now**, so the 14-day clock runs while we build.
  - 2026-12-03: release builds sign with the upload key from `android/key.properties` (steps in `docs/SETUP.md` §8).
    Waiting on Brian: the Play account, the upload key, and the production API URL, since a prod build refuses to
    start without an https one.

## Phase 1: foundations

**Done when:** the demo flavor works end to end, the web demo is live, and the dev flavor signs in against the platform.

- [x] App shell:
  - theme (light/dark), router, DI, l10n;
  - shared loading, empty and error widgets.
  - 2026-12-03: `lib/app/` (theme from one seed colour, go_router with a not-found page, get_it), `lib/core/widgets/`
    (skeleton `LoadingView`, `EmptyView`, `ErrorView`) and the sealed `Failure` in `lib/core/errors/`. The brand
    colour is a placeholder teal until Brian picks one.
- [x] Fake repositories and a seeded fictional dataset for every feature (§2).
  - 2026-12-03: the sealed `Result` (`lib/core/result.dart`), domain entities and repository interfaces for sign-in,
    groups and statements, json_serializable DTOs checked against copies of the platform's documented responses
    (`test/fixtures/api/`), and fakes over one seeded dataset (`lib/core/demo/`). Later features add their own fakes
    in their slices.
- [x] Sign-in (§3.1): phone + OTP (fake in demo), token storage, biometric unlock, sign out, group switcher.
  - 2026-12-03: phone + OTP with the platform's phone rules (`lib/core/phone/`), the session in secure storage, sign
    out, and the router guard that keeps a followed link through sign-in (`lib/features/auth/`, `lib/app/router.dart`).
    Then the group switcher in the app bar (`lib/features/groups/presentation/`), and the app lock with the
    phone's fingerprint, face or PIN (`AppLockCubit`, `LockScreen`, `docs/native.md`). Later, with settings: the
    language choice on first launch, and remembering the selected group between launches.
  - 2026-12-03: the API client (`lib/core/network/`) and the real auth, groups and statement repositories are
    registered for dev and prod. A 401 fires `SessionExpiry` for the auth feature to act on.
  - 2026-12-04: `ChamaApp` turns `SessionExpiry` into `AuthSessionExpired`: the person is signed out and sign-in says
    why. An expired session keeps the app lock setting (nobody chose to sign out) but lifts the lock screen.
- [x] Home (§3.2) and statement (§3.4), with the PDF built in an isolate.
  - 2026-12-04: home shows the person's savings, loan balance, fines and merry-go-round, where each contribution stands
    (arrears or paid ahead), the group's totals for officials, and the last 90 days of statement lines, with
    pull-to-refresh that keeps the numbers when it fails and the offline strip on top (`lib/features/home/`). The
    statement screen has a date-range picker, a lazy list per account with opening, money in, money out and closing, and
    "Share as PDF": the PDF is laid out in a background isolate from strings already translated on the main one
    (`lib/features/statement/`).
  - 2026-12-05: the next payment and its due date under each contribution, and for officials an approvals card: how
    many requests another official made wait for them, by kind (loans open the loans screen; the rest are decided on
    the web), from the platform's `next_due` and `approvals_waiting` (313bbb4). With that, home is complete except the
    read-model cache below.
- [x] Drift read-model cache, offline banner and pull-to-refresh.
  - 2026-12-03: the database is in place (`lib/core/storage/`, drift, ISO-8601 times with milliseconds) with the
    outbox and per-group sync cursors. The read-model tables, the offline banner and pull-to-refresh are still to do.
  - 2026-12-04: members and contribution schedules are cached per group by `DriftReadModelSink` (schema 2), and
    `OfflineBanner` shows while the phone has no connection. Caching the home and statement reads, and pull-to-refresh,
    are still to do.
  - 2026-12-05: home (`GET groups`, `GET groups/{g}`) and each statement range keep their last good answer in drift
    (`cached_responses`, schema 3) and show it when there is no signal; any other failure is still shown, since the
    saved answer may no longer hold. Clearing the session (sign-out or expiry) wipes the cache, so the next person on
    the phone never sees it. Pull-to-refresh was already on home.
- [x] `packages/chama_sync` v0 (§4): outbox, push/pull, backoff and tests. Treasurer offline cash recording (§3.8),
  which needs the platform's sync endpoints.
  - 2026-12-01: the package is done (34 tests, analyzer clean). The drift store, the dio transport and the treasurer
    screen come with the app shell.
  - 2026-12-03: `DriftOutboxStore` and `DioSyncTransport`, one per group from get_it, with a test that runs the engine
    on the drift store. The read-model sink and the treasurer screen are still to do.
  - 2026-12-04: the treasurer's cash screen (`/treasurer`, in the home menu for treasurers): pick a member, record,
    and a queue showing each payment as waiting, sending, synced or rejected with the reason, with "Sync now". Writes
    go out as soon as there is a signal, and every group syncs when the connection comes back (`SyncEngines`).
    `SyncEngine.syncNow()` skips the backoff for those two cases. The demo fakes the platform, rejecting cash over
    KES 100,000 to show a rejection.
- [x] Bloc and widget tests for all of the above. First golden baselines.
  - 2026-12-07: `test/goldens/`: home, loans, fines, pay, meetings and settings with the demo's data on a 360 × 640 dp
    phone, light and dark (12 images, 184 KB). A change to how a screen looks fails `flutter test` until the images are
    made again on purpose (`flutter test --update-goldens --tags golden`) and reviewed in the pull request. The
    comparator lets 0.5% of pixels differ, for anti-aliasing between the CI runner and a laptop on the same Flutter.
- [ ] Web build of the demo flavor on Firebase Hosting, linked from the README.
  - 2026-12-08: GitHub Pages instead (no Firebase project needed): `release.yml` builds the demo with the repo's base
    href and deploys it on every push to `main`. It goes live once Pages is switched on (*Settings → Pages → Source:
    GitHub Actions*) and `main` is updated; then tick this.
- [ ] README v1: screenshots, web demo link, a Mermaid architecture diagram, and how to run the demo flavor.
  - 2026-12-05: the Mermaid architecture diagram and how to run the demo are in. Screenshots and the web demo link
    wait for the Firebase Hosting deploy.
  - 2026-12-08: screenshots with real text, made from the demo by `tool/screenshots/readme_screenshots_test.dart`, and
    the web demo and APK links. The demo's home now shows the same loan, fines and monthly note figures as the other
    screens (`test/core/demo/demo_screens_agree_test.dart`).

## Phase 2: money and real-time

- [x] M-Pesa pay flow (§3.3): STK with the Idempotency-Key, Reverb confirmation, polling fallback and timeouts.
  - 2026-12-05: `/pay` (in the home menu, and a "Pay" button beside each contribution on home): choose the
    contribution, the amount (whole shillings, suggested from the arrears) and optionally another phone, then
    `POST payments/stk` with a ULID `Idempotency-Key` (platform 02944ec). The key is kept when a send is lost on the
    way, so trying again can't ring the phone twice, and renewed for a different payment or after a refusal. The
    screen polls `GET payments/{id}` every 3 s; after 2 minutes it stops and offers "check status", and "stop waiting"
    says the prompt can't be taken back. Contract tests read the platform's documented examples. The demo's M-Pesa
    answers after 4 s and refuses over KES 70,000. Paying loans and fines came on 2026-12-07 (below).
  - 2026-12-06: Reverb confirmation. A `PaymentConfirmed` or `PaymentFailed` for the payment on screen ends the poll's
    wait at once (or checks once more after the screen stopped asking); the answer still comes from
    `GET payments/{id}`, and polling stays as the fallback.
  - 2026-12-07: fines and loans. The platform's prompt now takes `fine_id` or `loan_id` instead of `schedule_id`
    (chama-platform-laravel, 2026-12-07), and a payment says what it pays in `for`. "Pay by M-Pesa" under each of
    the person's own unpaid fines and on their own active or defaulted loan opens `/pay/fine/{id}` or
    `/pay/loan/{id}`: the amount starts at what is owed (whole shillings, at most KES 250,000) and can be less; the
    waiting, paid and failed screens are the contribution's. Coming back reloads the fines or the loan. Left: the
    merry-go-round, whose payouts the officials make and which members pay as a contribution already.
- [x] Loans (§3.5):
  - products, eligibility, apply and guarantors;
  - the schedule, matching **`test/fixtures/loan-test-vectors.json`** copied from the platform;
    - 2026-12-01: `lib/core/loans/loan_schedule.dart` reproduces all 13 vectors; `lib/core/money` is in place.
  - repayments, and the approvals inbox.
  - 2026-12-04: the loan screens on the platform's Loans API (`lib/features/loans/`, `/loans`, `/loans/apply`,
    `/loans/:id`, in the home menu): what waits on this person first (guarantor answers, and decisions for officials),
    their loans and the products; applying with a check against the limit and a guarantor picker; each loan's terms,
    guarantors, decision, schedule and repayments, with the next steps by role. Contract tests read the platform's
    documented examples, and the quote's schedule is checked against the app's own loan maths. Paying out and
    recording repayments stay on the web, with the treasurer.
- [x] Merry-go-round (§3.6). Meetings and attendance, plus the live meeting board (§3.7).
  - 2026-12-04: the merry-go-round screen (`/merry-go-round`, in the home menu) on `GET groups/{g}/merry-go-round`:
    each running cycle's order and calendar, who has been paid, and this person's turn picked out. Read only; officials
    run it on the web.
  - 2026-12-05: meetings (`/meetings`, `/meetings/:id`, in the home menu) on the platform's meetings API: what comes
    next, the past meetings with this person's attendance, the agenda, the totals and the published minutes. An
    official marks attendance at an open meeting with one tap per member; each mark goes through the outbox as
    `attendance.marked`, so it works with no signal, and shows as waiting until it is sent. Closing the meeting and
    writing the minutes stay on the web.
  - 2026-12-06: live over Reverb (§5): the meeting screen fetches again on `MeetingUpdated` (another official's
    mark, the meeting closing, minutes published), keeping this person's marks still on their way, and shows "Live"
    while connected. Home refreshes on `ContributionRecorded` and the person's own `PaymentConfirmed`; the inbox
    bell on a new message. Still to do: the contributions board (collected today) on the phone.
  - 2026-12-07: the live board on the phone: on the meeting day, while it is open, the meeting screen shows how many
    of the members are marked and the money counted that day, from the platform's `live` on the meeting, and fetches
    again when a contribution is recorded for that day.
- [x] Fines: `/fines` (in the home menu) on the platform's `fines` and `fine-rules`: what this person still owes,
  part payments, paid and waived fines, and the group's rules in plain words. Officials see everyone's. Charging and
  waiving stay on the web, with the officials. (2026-12-05) A person pays their own unpaid fines by M-Pesa from
  here (2026-12-07).
- [x] Settings (§3.12).
  - 2026-12-05: `/settings` from the home menu, which no longer holds the lock switch and sign out: the app lock,
    which messages come by app notification, SMS or email (the platform's `me/notification-preferences`; the inbox is
    always on), the phones signed in with a sign-out for each other phone (`devices`), where to download one's data
    (on the web), and sign out.
  - 2026-12-05: language (the phone's, English or Kiswahili) and theme (the phone's, light or dark), applied at once
    and kept between launches in secure storage (`DisplayCubit`). The download itself stays on the web.
  - 2026-12-06: the platform learns the language too (`PUT me/locale`, `PlatformLanguage`): on sign-in and on each
    change, when the account's saved language differs from the app's (the one picked, or the phone's), so texts,
    emails and the platform's refusals arrive in it. Sent once; a failure tries again on the next sign-in or change.
  - 2026-12-05: close account (`/settings/close-account`): what it means, then a sign-in code texted to the person's
    phone confirms `DELETE me`; the platform anonymises a member, or says why not (a loan owed, an office held), and
    the app signs out. Members who joined by phone have no web password, so this is their only way to do it.
- [x] Reports for officials (added 2026-12-05, on the platform's SPEC §19): the loan portfolio with PAR30, income
  since 1 January, the balance sheet and whether the trial balance balances, from the menu on home. CSV downloads and
  other dates stay on the web.
- [x] Documents (added 2026-12-06, on the platform's SPEC §9): the constitution, by-laws and other papers from the
  home menu, for every member. Text and Markdown open in the app, PDFs go to the share sheet (printing); uploads and
  older versions stay on the web.
- [x] Ask the records (added 2026-12-06, on the platform's SPEC §20a): ask from the home menu, wait (poll nudged by
  `AiAnswerReady`), read the answer with its quoted passages and their sources.
- [x] Monthly note on home (added 2026-12-06, on the platform's SPEC §20c): the latest ready note under the
  balances, with its figures; the demo has one on last month.
- [ ] FCM push, local notifications, deep-link routing and device registration (§7, §3.10).
  - 2026-12-05: the in-app inbox (`/inbox`, the bell on home with the unread count) on the platform's
    `me/notifications`: opening a message marks it read, switches to its group and goes to its `path`, which is the
    same deep link a push will carry. FCM itself (the token, `POST devices`, foreground messages) waits for Brian's
    Firebase project.
- [ ] Crashlytics (symbols uploaded in CI), Analytics, and Remote Config with the minimum-version gate (§7).
- [ ] Patrol integration tests running on an emulator in CI (§11).

## Phase 3: native, polish, accessibility

- [x] SMS User Consent MethodChannel in Kotlin, with tests, plus OTP autofill (§6). Written up in `docs/native.md`.
  - 2026-12-05: `SmsConsentHandler` (Kotlin) on `chama/sms_consent`; Dart reads the code from the allowed text
    (`otpFrom`) and the code step signs in with it. No SMS permission. Still to try on a phone or emulator with a real
    text (`docs/native.md`, Testing).
- [ ] Home-screen widget in Kotlin and Swift via home_widget (§3.13, §6).
  - 2026-12-07: Android. `ChamaWidgetProvider` (RemoteViews) draws the group, savings, and the next contribution due or
    what the person is behind by, from lines the app writes in its own language after each home load. The money is
    hidden while the app lock is on, and the widget is blanked when the lock is turned on and on sign-out. Light and
    dark colours, a Kiswahili description, and tests for the lines, the platform calls and the home screen
    (docs/native.md). Still to do: the iOS WidgetKit extension, which needs Xcode.
- [ ] App Links join flow (the platform serves `assetlinks.json`) (§3.11).
  - 2026-12-05: `/join/:invite` shows the invite from `GET me` and joins (`POST invites/{id}/accept`, then opens the
    group) or turns it down after a confirm; a link to someone else's or an answered invite says so. Home lists invites
    waiting for an answer. The manifest claims `https://<appLinkHost>/join/` with `autoVerify`; the platform serves
    `assetlinks.json` and the join page. Still to do: check verification on a phone once the Play signing key exists.
- [ ] Voice-note minutes: record and upload. AI summary display and the Ask screen with sources (§3.7, §3.9).
  - 2026-12-06: AI summary of the draft minutes (platform §20b, ADR 0014). On a meeting whose minutes are still a
    draft, an official asks (`POST meetings/{id}/minutes/summary`) and the card follows it until it is made: a poll
    every 4 s for up to 3 minutes, ended early by `MinutesSummaryReady` on their own channel, then "Check again". It
    shows the summary, decisions, action items (owner, due) and amounts in English or Kiswahili, says when the notes
    changed since, and copies the text for the minutes, which are still edited and published on the web. The demo's
    last meeting has draft minutes for officials and a fake summary. The Ask screen with sources is built too (see
    Ask the records above). Still to do: voice notes, which wait for the platform's transcriber (§21).
- [ ] Accessibility pass: a TalkBack walk-through, text scale 200% and contrast. Brian reviews the Kiswahili copy.
  - 2026-12-05: `test/app/screens_accessibility_test.dart` opens every screen in the home menu (and settings, close
    account, join) on a 360 dp phone at 100% and 200% text, light and dark, checking tap targets, labels, contrast and
    overflow. It found four layouts that broke: the loan status chip (any size), and at 200% the fines amounts, the
    inbox's "Mark all read" (now an icon with that tooltip) and the settings pickers. `AdaptiveListTile` moves a
    trailing value under the title above 130% text. Still to do: the TalkBack walk-through on a phone.
- [ ] Performance pass on a budget phone: cold start, APK size and jank, recorded in `docs/perf.md` (§9).

## Phase 4: release

- [ ] Fastlane `supply` to internal/closed tracks from CI (Play service account). Version numbers come from git tags.
- [ ] Store listing in EN/SW, screenshots (demo flavor), privacy policy URL, Data safety form, content rating, financial
  features declaration, and a demo login for review (§12).
- [ ] Closed test done (12 testers × 14 days), then apply for production, then **production release on Google Play**.
- [ ] Publish `chama_sync` to pub.dev: name check, README, example and changelog; aim for full pub points.
  - 2026-12-05: ready apart from the upload. The name is free (pub.dev answered 404), `example/example.dart` runs a
    whole sync against a pretend server, the pubspec has topics and an issue tracker, and `dart pub publish --dry-run`
    (on a copy without `publish_to: none`) reports 0 warnings. To publish: delete the `publish_to` line, then
    `dart pub publish` from `packages/chama_sync` signed in to pub.dev as Brian.
- [ ] Logs via otel_logging_dart through the platform's telemetry endpoint.
- [ ] Final README: Google Play link, web demo, GIFs, architecture, ADRs and performance numbers.
- [ ] Tag `v1.0.0` and write the CHANGELOG.
  - 2026-12-08: `CHANGELOG.md` is written. A `v*` tag makes the GitHub release with the demo APK and that version's
    changelog section (`release.yml`).
