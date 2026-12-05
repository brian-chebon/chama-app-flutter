# Chama App

[![CI](https://github.com/brian-chebon/chama-app-flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/brian-chebon/chama-app-flutter/actions/workflows/ci.yml)

The Android, iOS and web app for members and officials of chamas (savings groups), welfare groups and small SACCOs in
Kenya. It covers balances and statements, M-Pesa payments with live confirmation, loans and the merry-go-round, and
meetings, including an offline treasurer mode that records cash at meetings with no signal and syncs it later.

> **Status: in development.** Nothing below is finished until it's ticked in [docs/ROADMAP.md](docs/ROADMAP.md). The web
> demo, the Google Play link and screenshots will appear here as each phase ships.

## What it will do

- **Offline-first.** A local SQLite outbox syncs safely: no double-counting, and every write shows whether it's pending,
  synced or rejected.
- **M-Pesa STK Push**, with confirmation in real time over WebSockets.
- **Statements and loans.** Statements as PDFs, loan schedules, the merry-go-round calendar, and a live meeting board.
- **Notifications** that open the right screen, plus an Android home-screen widget and OTP autofill.
- **Languages and accessibility.** English and Kiswahili, large-text and screen-reader support, and tuning for budget
  Android phones.
- **Demo flavor.** It runs with no account or backend, so anyone can try it.

## Try the demo

The demo flavor runs on built-in data with no account or backend: sign in with any Kenyan number and the code it shows.

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run --flavor demo -t lib/main_demo.dart --dart-define-from-file=env/demo.json
```

To run against a local [chama-platform-laravel](https://github.com/brian-chebon/chama-platform-laravel), copy
`env/dev.example.json` to `env/dev.json` and use `--flavor dev -t lib/main_dev.dart` instead ([setup](docs/SETUP.md)).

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
    native["Kotlin: SMS User Consent"] -.->|method channel| pages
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
- **Contract tests** run every `Api…` repository against byte-for-byte copies of the platform's documented example
  responses (`test/fixtures/api`), so a change on either side that breaks the other fails CI.

## Stack

Flutter · Dart 3 · BLoC · go_router · dio · drift (SQLite) · workmanager · Firebase (Cloud Messaging, Crashlytics,
Analytics, Remote Config, Hosting) · Kotlin and Swift (widget, platform channel) · Patrol · GitHub Actions · Fastlane

## Backend

[chama-platform-laravel](https://github.com/brian-chebon/chama-platform-laravel) provides the Laravel REST API,
offline-sync endpoints and WebSockets.

## Docs

- [Specification](docs/SPEC.md)
- [Roadmap](docs/ROADMAP.md)
- [Setup](docs/SETUP.md)
- [Architecture decisions](docs/adr/)

## Licence

[MIT](LICENSE)
