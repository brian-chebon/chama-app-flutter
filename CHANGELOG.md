# Changelog

Notable changes to the app, newest first. Versions follow [Semantic Versioning](https://semver.org); the format follows
[Keep a Changelog](https://keepachangelog.com).

## [1.0.0] - 2026-12-08

The first release. The demo runs on built-in fictional data with no account or backend: in the browser at
<https://brian-chebon.github.io/chama-app-flutter/>, or on Android from the APK attached to this release (signed with
a debug key, so Android asks before installing it).

### Members

- Sign in by phone and a texted code, read from the SMS with Android's SMS User Consent; an app lock with the phone's
  fingerprint, face or PIN; a group switcher.
- Home: savings, loan balance, fines, the merry-go-round, each contribution's arrears and next due date, the group's
  totals for officials, and the month's note.
- Statements by date range, shared as a PDF laid out in a background isolate.
- Pay a contribution, a fine or a loan repayment by M-Pesa Express, with one idempotency key per payment and the
  confirmation arriving live.
- Loans (apply, guarantee, decide, follow the schedule), the merry-go-round calendar, fines, meetings, documents, an
  inbox, and "Ask the records" with the quoted passages.
- An Android home-screen widget with the group balance, drawn in Kotlin and hidden while the app lock is on.
- Settings: app lock, notification channels, signed-in phones, language (English or Kiswahili), theme, and closing the
  account.

### Officials and treasurers

- Record cash at a meeting with no signal: writes go into the `chama_sync` outbox and are sent once, in order, when the
  signal returns, each shown as waiting, sending, synced or rejected.
- Mark attendance offline, follow the live meeting board, and read an AI summary of the draft minutes.
- The approvals waiting for them, and the group's reports with PAR30.

### Engineering

- BLoC (cubits), go_router, get_it, dio and drift; every repository has an API version and a fake over one seeded
  dataset, picked per flavor (demo, dev, prod).
- Offline reads from the last good answer cached in drift, cleared on sign-out.
- Live updates over the platform's Reverb WebSockets, with polling as the fallback.
- `packages/chama_sync`: a pure-Dart offline outbox and sync engine with its own tests.
- Contract tests run every API repository against the platform's documented example responses.
- Golden images of the main screens in light and dark, and an accessibility test of every screen at 100% and 200% text.
- CI on every push: format, analyze, tests with coverage, the demo APK, the web build and an iOS build without signing;
  `main` publishes the web demo to GitHub Pages.

[1.0.0]: https://github.com/brian-chebon/chama-app-flutter/releases/tag/v1.0.0
