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
