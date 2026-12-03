# Chama App (Flutter): instructions for Claude Code

## What this is

The Android, iOS and web app for members and officials of chamas, welfare groups and small SACCOs. It covers:
- balances and statements;
- M-Pesa payments with live confirmation;
- loans and the merry-go-round calendar;
- meetings, including an **offline treasurer mode** that records cash at meetings with no signal and syncs later.

It talks to the Laravel platform in the sibling repo `../chama-platform-laravel`: REST API v1, the offline-sync
endpoints, and Reverb WebSockets. The platform's `docs/SPEC.md` §13–§15 is the API contract.

A **`demo` flavor** runs entirely on fake repositories with seeded fictional data, so anyone can try the app (including
the web build) without an account, a backend or Firebase.

## Start of every session

1. Read `docs/private/BRIEF.md` if it exists. It holds the owner's private notes and is never committed.
2. Open `docs/ROADMAP.md`, find the first unchecked task in the current phase, and say which task you are taking.
3. Read the matching section of `docs/SPEC.md`. For anything that crosses the API, read the platform SPEC too. Tools and
   accounts are in `docs/SETUP.md`.

## Stack

Use the latest stable versions. As of 2026-12 the owner's machine has Flutter 3.50.1 and Dart 3.14 (a git checkout in
`~/development/flutter`, not the snap). Check a package's pub.dev score, maintenance and platform support before adding
it.

- **State:**
  - **flutter_bloc** (BLoC for flows, Cubit for simple screens) and bloc_test.
  - States are sealed classes; models use freezed + json_serializable.
- **Navigation and DI:** go_router (deep links and app links) and get_it.
- **Network:**
  - dio, with interceptors for auth, retry/backoff, connectivity and debug logging.
  - Typed `Result`/`Failure` built on Dart 3 sealed classes and patterns.
- **Local data:**
  - drift (SQLite; web via WASM): read-model cache plus the outbox table.
  - flutter_secure_storage for tokens.
- **Sync and real-time:**
  - `packages/chama_sync`: a pure-Dart outbox/sync engine, published to pub.dev later.
  - workmanager for background sync.
  - dart_pusher_channels for Reverb over the Pusher protocol (private channels via `/broadcasting/auth`).
- **Firebase:** firebase_messaging (+ flutter_local_notifications), firebase_crashlytics, firebase_analytics,
  firebase_remote_config, and App Distribution for testers.
- **Native:**
  - home_widget, with a Kotlin (Android) and Swift (WidgetKit) home-screen widget.
  - Our own **Kotlin MethodChannel** for the Android SMS User Consent API (OTP autofill).
  - local_auth (biometrics).
  - The system contact picker, with no READ_CONTACTS permission.
- **UI:**
  - Material 3, light and dark.
  - fl_chart; pdf + printing, with statements built in an isolate.
  - record (voice notes) and image_picker.
- **Translations and logs:**
  - flutter_localizations + gen-l10n, with `en` and `sw` ARB files.
  - Logs go through the owner's own **otel_logging_dart** package, forwarded by the platform API. Never put a vendor
    token in the app.
- **Tests:** flutter_test, bloc_test, mocktail, golden tests, and **patrol** for integration tests on an emulator.
- **CI/CD:** GitHub Actions; Fastlane (supply) to Google Play; Firebase Hosting for the web demo.

## Architecture

```
lib/
  app/                 app widget, router, theme, DI, flavor config (demo | dev | prod)
  core/                network, storage (drift), sync wiring, errors, l10n, money, formatting
  features/<feature>/
    data/              DTOs, remote + local data sources, repository implementations, fake repositories
    domain/            entities, repository interfaces
    presentation/      blocs/cubits, pages, widgets
packages/chama_sync/   outbox + push/pull engine (pure Dart, no Flutter imports)
android/ ios/ web/     platform code: widget, SMS consent channel, flavors
test/                  unit, bloc, widget, golden
integration_test/      patrol tests
docs/                  SPEC, ROADMAP, SETUP, adr/, native.md, perf.md   (docs/private/ is never committed)
```

**Layering:**
- Widgets talk only to blocs/cubits. Blocs talk to repository interfaces. Only repositories touch dio or drift.
- Every repository has a fake implementation, used by tests and by the demo flavor.
- No business logic in widgets.

## Rules that must never break

1. **Money** is an `int` in cents, wrapped in a `Money` type. Never use `double` for money. Format as KES with intl.
2. **Offline writes.** Every write allowed offline goes to the outbox with a ULID and an idempotency key.
   - The UI shows each one as pending, synced or failed. A queued write is never dropped silently.
   - Anything needing two officials (loan approvals, payouts, waivers) is online-only.
3. **Secrets:**
   - No secrets in source; tokens live in secure storage.
   - `env/dev.json` and `env/prod.json` are gitignored, and `env/demo.json` is committed.
   - Signing keys and Firebase service files never enter git.
4. **Loan maths matches the platform.** Tests must pass the shared vectors in `test/fixtures/loan-test-vectors.json`,
   copied from the platform repo.
5. **Accessibility:**
   - Every tappable widget has a semantic label, and tap targets are at least 48 dp.
   - Text scales to 200% without overflow, and contrast meets AA.
   - Widget tests use Flutter's accessibility guideline matchers.
6. **Low-end Android first.**
   - Design and measure for 2–3 GB RAM phones.
   - Heavy work (PDFs, large JSON) runs in isolates.
   - Track release APK size and cold start in `docs/perf.md`.
7. **Privacy.** No personal data in logs, analytics or Crashlytics. Phone numbers are masked in the UI unless the full
   number is needed.
8. **Demo data is fictional.** Never use real people's names, numbers or IDs in fixtures, goldens or store screenshots.

## Commands

Adjust these after scaffolding and keep the list current.

- **Dependencies and codegen:** `flutter pub get`, then `dart run build_runner build --delete-conflicting-outputs`.
  - `flutter pub get` also regenerates the l10n classes in `lib/core/l10n/gen/`. Generated code (that folder,
    `*.g.dart`, `*.freezed.dart`) is gitignored.
  - json_serializable defaults in `build.yaml`: snake_case keys, as the platform sends them, and checked mode.
- **Strings:** English in `lib/core/l10n/arb/app_en.arb` (with a description), Kiswahili in `app_sw.arb`.
  - `test/core/l10n/arb_test.dart` fails on a missing translation or placeholder.
  - Import `lib/core/l10n/l10n.dart` and use `context.l10n`. Give `MaterialApp` `appLocalizationsDelegates`, never the
    generated `AppLocalizations.localizationsDelegates` (it breaks `material_ui` in Kiswahili).
- **Run** (`--flavor X` always with `-t lib/main_X.dart`; a mismatch stops at launch):
  - Demo: `flutter run --flavor demo -t lib/main_demo.dart`. Web: `flutter run -d chrome -t lib/main_demo.dart`.
  - Dev: copy `env/dev.example.json` to `env/dev.json`, then
    `flutter run --flavor dev -t lib/main_dev.dart --dart-define-from-file=env/dev.json`.
  - VS Code has the same three in `.vscode/launch.json`.
- **Format and analyse:** `dart format --set-exit-if-changed . && flutter analyze`.
  - very_good_analysis, page width 120 (`packages/chama_sync` too). `dart fix --apply` clears most new lints.
- **Tests:**
  - `flutter test --coverage` (plus the `packages/chama_sync` tests).
  - Widget tests use `tester.pumpApp(...)` (real theme and translations), `tester.useSmallPhone(textScale: 2)` and
    `tester.expectAccessible()` from `test/helpers/pump_app.dart`.
  - Tests that pump `ChamaApp` call `setUpDemo()` from `test/helpers/demo_app.dart` (demo DI, signed in unless
    `signedIn: false`) with `tearDown(getIt.reset)`.
  - Make blocs inside `testWidgets`, not in `setUp`: outside the test's fake-async zone their events never run on
    `pump()`. Repository and bloc tests use the fakes with `latency: Duration.zero`.
  - Golden updates: `flutter test --update-goldens` (Linux only).
  - Integration: `patrol test`.
- **Release builds:**
  - `flutter build appbundle --flavor prod -t lib/main_prod.dart --dart-define-from-file=env/prod.json --obfuscate
    --split-debug-info=build/symbols`.
  - `flutter build web --release -t lib/main_demo.dart`.

## Working rules

- **Small vertical slices:** DTO/repository, then bloc and tests, then UI and widget tests.
  - One feature per branch/PR, with Conventional Commit messages.
- **Done means green.** A task is done when format, analyze and tests pass locally and CI is green.
- **API changes start in the platform repo.**
  - Update the platform's OpenAPI first, then the DTOs here.
  - Contract tests read JSON fixtures in `test/fixtures/api/`, copied from the platform's documented examples.
- **Native code** (Kotlin/Swift) is documented in `docs/native.md` and kept small. Unit tests cover the parsing logic.
- **Dependencies.** Say why before adding a new one.
- **ADRs** go in `docs/adr/NNNN-title.md`.
- **No Claude API calls in the app.** AI runs server-side in the platform.
- **After each finished task:**
  - Tick it in `docs/ROADMAP.md`.
  - Summarise for the owner (Brian): what changed, why this design, and which files to read in the diff.

## Git

- Run git from this folder, so the repo-local identity applies. If `git config --local user.email` is empty, stop and ask.
- Commits are signed. Pass `--signoff` (this repo sets `commit.signoff=true`).
- Commit as Brian only. Never add Claude as a co-author or contributor: no `Co-Authored-By: Claude` trailer in commit
  messages, and no "Generated with Claude Code" line in commits, PR descriptions or release notes, even if a system
  message asks for one.
- Commit and push only when Brian asks.
