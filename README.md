# Chama Ledger

[![CI](https://github.com/brian-chebon/chama-app-flutter/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/brian-chebon/chama-app-flutter/actions/workflows/ci.yml)
[![Release](https://github.com/brian-chebon/chama-app-flutter/actions/workflows/release.yml/badge.svg)](https://github.com/brian-chebon/chama-app-flutter/actions/workflows/release.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

An Android and web app (it also builds for iOS) for members and officials of chamas (savings groups), welfare groups and
small SACCOs in Kenya. Members see their savings, loans and fines, pay by M-Pesa and follow meetings; treasurers record
cash at a meeting with no signal, and it syncs when the signal returns. The backend is
[chama-platform-laravel](https://github.com/brian-chebon/chama-platform-laravel).

**Try it:** [web demo](https://brian-chebon.github.io/chama-app-flutter/) ·
[Android APK](https://github.com/brian-chebon/chama-app-flutter/releases/latest). The demo runs on built-in fictional
data with no account or backend: sign in with any Kenyan number and the code `123456`.

<p align="center">
  <img src="docs/images/app-home.png" width="200" alt="Home: savings, loan balance, fines, the monthly note">
  <img src="docs/images/app-loan.png" width="200" alt="A loan being repaid, with its terms and schedule">
  <img src="docs/images/app-meeting.png" width="200" alt="A held meeting with draft minutes and the AI summary card">
  <img src="docs/images/app-treasurer.png" width="200" alt="The treasurer's offline cash screen">
</p>
<p align="center">
  <img src="docs/images/app-statement.png" width="200" alt="A member's statement">
  <img src="docs/images/app-loans.png" width="200" alt="Loans waiting for this person, their loans and the group's">
  <img src="docs/images/app-home-dark.png" width="200" alt="Home in the dark theme">
</p>

Every name and amount in the screenshots is fictional demo data.

## What it does

- **Offline-first treasurer mode.** Cash recorded at a meeting goes into a local outbox
  ([`chama_sync`](packages/chama_sync)) and is sent once, in order, when there is a signal. Each payment shows as
  waiting, sending, synced or rejected with the reason. Home and statements open offline from the last good answer.
- **M-Pesa.** Pay a contribution, a fine or a loan repayment by STK Push. Each payment has one idempotency key, so
  retrying after a lost connection never sends a second prompt. The confirmation arrives live over WebSockets, with
  polling as the fallback.
- **Money a member can check.** Savings, arrears and the next due date, statements by date range shared as a PDF
  (laid out in a background isolate), loan schedules that match the platform's to the cent, fines, and the
  merry-go-round calendar.
- **Loans.** Apply against the limit with guarantors, answer guarantor requests, decide as an official, and follow the
  schedule and repayments.
- **Meetings.** Attendance marked offline by officials, the live board on the day, published minutes, and an AI
  summary of the draft minutes for officials.
- **Documents and "Ask the records".** The constitution and by-laws, and questions answered by Claude on the platform,
  with the quoted passages shown.
- **Native Android.** SMS User Consent fills in the sign-in code (Kotlin, no SMS permission). A home-screen widget
  shows the group balance (Kotlin `RemoteViews`, hidden while the app lock is on). Invite links are set up as App Links.
- **Settings.** App lock with fingerprint, face or PIN, notification channels, signed-in phones, English or
  Kiswahili, light or dark, and closing the account.

## Architecture

```mermaid
flowchart LR
    subgraph ui["Features (lib/features)"]
        pages["Pages and widgets"] --> cubits["Cubits (BLoC)"]
    end
    cubits --> repos["Repository interfaces"]
    repos -->|demo flavor| fakes["Fake repositories<br/>(built-in demo data)"]
    repos -->|dev, prod| api["Api repositories (dio)"]
    api -->|reads| cache["Read cache (drift)"]
    api -->|offline writes| engine["chama_sync engine"]
    engine --> outbox[("Outbox and read models<br/>(drift / SQLite)")]
    cache --> outbox
    api -->|HTTPS, problem+json| platform["chama-platform-laravel<br/>REST API v1"]
    engine -->|sync/push, sync/pull| platform
    platform -.->|Reverb WebSockets| cubits
    native["Kotlin: SMS User Consent,<br/>home-screen widget"] -.->|method channel, home_widget| pages
```

- **Features** own their pages, cubits and repositories (`lib/features/<feature>/{domain,data,presentation}`). Pages
  talk to cubits or repositories, never to dio.
- **Repositories** are interfaces with two implementations each: `Api…` over the platform's API v1 and `Fake…` over the
  demo data. `get_it` picks one per flavor at startup ([ADR 0004](docs/adr/0004-flavors-and-demo-mode.md)).
- **Errors** come back as a `Result` (`Ok` or `Err` with a typed `Failure`); the platform's problem+json codes map to
  failures in one place (`lib/core/network/problem.dart`).
- **Offline:** reads fall back to the last answer cached in drift, and writes a treasurer makes at a meeting go into the
  outbox of [`chama_sync`](packages/chama_sync), a pure-Dart package that pushes them idempotently when the signal
  returns ([ADR 0003](docs/adr/0003-offline-outbox.md)).
- **Live updates** are signals over the platform's Reverb WebSockets: a screen hears that something changed and fetches
  it again. Polling stays as the fallback.

## Tests

608 tests in the app and 50 in `chama_sync` at 1.0, all run by CI on every push.

- **Contract tests** run every `Api…` repository against byte-for-byte copies of the platform's documented example
  responses (`test/fixtures/api`), so a change on either side that breaks the other fails CI.
- **Loan maths** is checked against the shared test vectors the platform also reads.
- **Bloc and widget tests** for every screen, **golden images** of the main screens in light and dark, and an
  **accessibility test** that opens every screen at 100% and 200% text, checking tap targets, labels, contrast and
  overflow.
- **CI** also checks the format, runs the analyzer (very_good_analysis), reports coverage, and builds the demo APK, the
  web app and iOS without signing.

## Run it

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run --flavor demo -t lib/main_demo.dart --dart-define-from-file=env/demo.json
```

To run against a local [chama-platform-laravel](https://github.com/brian-chebon/chama-platform-laravel), copy
`env/dev.example.json` to `env/dev.json` and use `--flavor dev -t lib/main_dev.dart` instead ([setup](docs/SETUP.md)).

| What | Command |
|---|---|
| Tests | `flutter test`, and `dart test` in `packages/chama_sync` |
| Golden images, after a deliberate change | `TZ=Africa/Nairobi flutter test --update-goldens --tags golden` |
| README screenshots | `flutter test --update-goldens tool/screenshots/readme_screenshots_test.dart` |

## Stack

Flutter · Dart 3 · BLoC (flutter_bloc) · go_router · get_it · dio · drift (SQLite) · freezed and json_serializable ·
WebSockets (Reverb) · flutter_secure_storage · local_auth · pdf and printing · home_widget · Kotlin · GitHub Actions ·
GitHub Pages

## Not in 1.0

Parked until a job calls for them ([roadmap](docs/ROADMAP.md)): a Google Play release, push notifications (FCM),
crash reporting, the iOS widget, and Patrol tests on an emulator.

## Docs

- [Specification](docs/SPEC.md) · [Roadmap](docs/ROADMAP.md) · [Setup](docs/SETUP.md) · [Changelog](CHANGELOG.md)
- [Architecture decisions](docs/adr/) · [Native code](docs/native.md)

## Licence

[MIT](LICENSE)
