# Chama App: product and technical specification

This app is the mobile and web client of the Chama Platform. The API, sync rules, events, money and loan maths are
defined in the platform repo's `docs/SPEC.md` (§4–§7, §13–§15). This file covers the app side. Section numbers are
referenced from `CLAUDE.md` and `ROADMAP.md`.

## 1. Users and permissions

- **Roles:** member, treasurer, secretary and chairperson, all per group.
- **Permissions:** the app reads them from the API's token abilities and from `GET /me`. It hides what a user can't do,
  but the server still enforces everything.
- **Multiple groups:** a user can belong to several groups, with a group switcher in the app bar.

## 2. Flavors and environments

| Flavor | Data | Firebase | Use |
|---|---|---|---|
| `demo` | Fake repositories + seeded fictional data | none | Web demo for reviewers, store screenshots, tests |
| `dev` | Local or staging platform API | dev project | Day-to-day development |
| `prod` | Production platform API | prod project | Store releases |

- **Entry points:** `lib/main_demo.dart`, `lib/main_dev.dart`, `lib/main_prod.dart`.
- **Android:** `productFlavors` with application ID suffixes `.demo` and `.dev`, and launcher names "Chama Demo",
  "Chama Dev" and "Chama Ledger".
  - Only `dev` and `prod` get the INTERNET permission in release builds; the demo has none.
  - Only `dev` may use plain HTTP, and only to `10.0.2.2` and `localhost`.
- **iOS:** schemes can come later; CI builds iOS without code signing.
- **Firebase must stay optional.** The app starts and works with no Firebase config in the demo flavor.
- **The demo dataset** (`lib/core/demo/demo_data.dart`) tells the same story as the platform's demo seeder, with
  fictional people only:
  - Neema Mfano (no phone number, an example.com email) signs in with any number and the code `123456`;
  - she is treasurer of Umoja Women Group (savings and merry-go-round, so the official's home shows) and a member of
    Bidii Welfare (two missed months, so arrears show);
  - a year of contributions ends on the day the app starts, so the demo always looks current, and balances, arrears,
    group totals and statements are all computed from the same payments, so the screens agree;
  - each fake repository waits 400 ms, so loading states show, and can be set to fail with any `Failure`.
  - Each later feature (loans, payments, meetings) adds its own fake over the same data in its own slice.

## 3. Features and screens

1. **Onboarding and sign-in:**
   - language choice (English/Kiswahili);
   - phone entry (Kenyan numbers, normalised to E.164);
   - OTP, autofilled on Android via SMS User Consent (§6);
   - biometric unlock for returning users;
   - group selection.
2. **Home:**
   - my savings and my loan balance, the next contribution due and any arrears, and recent activity;
   - for officials, group totals and an approvals badge;
   - pull-to-refresh and an offline banner.
   - **Built (2026-12-06):** the member's latest monthly note (the platform's SPEC §20c, `GET monthly-notes`) under
     the balances: the AI's few sentences on last month, with "The figures" from the books it was written from, and
     a line that the figures win if they disagree. Nothing shows before the first note or if it fails to load.
3. **Pay with M-Pesa.**
   - The user enters an amount and a purpose: contribution, loan repayment, fine or merry-go-round.
   - The app calls `POST …/payments/stk` with an `Idempotency-Key`.
   - A waiting screen listens on `private-user.{id}`. `PaymentConfirmed` shows the receipt.
   - If the channel is quiet, it falls back to polling `GET payments/{id}`.
   - After 2 minutes it shows "check status", and it handles cancellation.
4. **Statement:**
   - a date-range filter, a lazy list and totals;
   - a PDF export built in an isolate, then shared.
5. **Loans:**
   - products and an eligibility check;
   - the application, including a guarantor picker;
   - my loans and the schedule table (which must match the shared vectors), and repayments;
   - for officials, an online-only approvals inbox.
6. **Merry-go-round:** the order and calendar, who has been paid, and my slot.
7. **Meetings:**
   - upcoming meetings and attendance (officials);
   - **live meeting mode**: a real-time board of contributions;
   - minutes: read them, and the secretary can record a voice note. It uploads with a pre-signed URL, and the AI summary
     appears once reviewed.
   - **Built (2026-12-06):** officials see an AI summary card under draft minutes: ask, wait (polling, or the live
     `MinutesSummaryReady`), read it in either language and copy it for the minutes. Members never see drafts.
8. **Treasurer offline mode:**
   - record cash contributions per member during a meeting, with no connection;
   - a queue screen shows each write as pending, synced or rejected (with the reason);
   - a manual "sync now" button.
9. **Ask:** a question about the group's constitution or minutes. The answer comes from the server, with cited
   passages; show the sources.
   - **Built (2026-12-06):** "Ask the records" from the home menu, for every member (the platform's `POST ask` and
     `GET ai-requests[/{id}]`). The answer is made in the background: the screen checks every 3 s for up to 3 minutes,
     and the live `AiAnswerReady` on the person's own channel ends the wait at once. Each answer shows the passages it
     quotes with the record they came from. One question at a time; only the asker sees their questions.
   - **Documents (built 2026-12-06):** the group's constitution, by-laws and other papers from the home menu, for every
     member (the platform's `GET documents`): the current version of each, constitution first. Text and Markdown open
     in the app; a PDF goes to the share sheet. Officials upload on the web.
10. **Notifications:**
    - push for payment confirmed, contribution reminder, loan due and approval needed;
    - tapping a notification deep-links to the right screen;
    - an in-app inbox.
11. **Join by link:** `https://<platform-domain>/join/<code>` opens the app through Android App Links. The platform
    serves `/.well-known/assetlinks.json` with the Play signing certificate fingerprint. iOS Universal Links come later.
12. **Settings:**
    - language and theme; the language is saved on the platform account too (`PUT me/locale`), so texts, emails and
      the platform's messages use it;
    - biometrics, with a lock after 5 minutes in the background;
    - notification preferences;
    - devices and sign out;
    - "download my data".
13. **Home-screen widget:** the next contribution due and my balance. It refreshes after each sync and on push.

## 4. Offline and sync (`packages/chama_sync`)

**Outbox:**
- **Columns:** `id` (ULID), `idempotency_key`, `type`, `payload` (JSON), `recorded_at`, `attempts`,
  `status` (pending|sending|synced|rejected), `last_error`.
- **Per group:** both endpoints are nested under the group, so the app runs one engine per group, each with its own
  queue and cursor.
- **Push:** in batches of up to 50 to `POST /api/v1/groups/{group}/sync/push`. Each item's result is handled:
  - `applied` and `duplicate` mean synced;
  - `rejected` is shown to the user with the reason. The server repeats the first result for a key, so "fix and
    resend" queues a new mutation with a new key and removes the rejected one.
- **422:** a malformed batch is an app bug. The batch stays queued and the error is logged (with no personal data).
  So is the per-item `idempotency_conflict` (a key reused for a different change): it is shown as rejected and logged.

**When it syncs:**
- at app start and when the connection comes back;
- periodically through workmanager (Android's minimum interval is about 15 minutes; iOS is best-effort);
- when the user taps "sync now".

Retries use exponential backoff with jitter, capped at 30 minutes.

**Pull:** `GET /api/v1/groups/{group}/sync/pull?cursor=` updates the drift read models and applies tombstones. A 410
`sync_reset_required` (the server has pruned its log past our cursor) clears the read models and the cursor, then pulls
from the start. Balances aren't in the pull: the home screen caches `GET /api/v1/groups/{group}`.

**Conflict rules:** exactly as the platform SPEC §14 defines them; never invent client-side rules.

**Engine design:** pure Dart behind small ports (storage, transport, clock), with unit tests using a fake clock and a
fake transport. It is published to pub.dev once stable. Check the name is free first, and aim for full pub points as
with `otel_logging_dart`.

## 5. Networking and real-time

- **Requests** (`lib/core/network/`):
  - The base URL comes from the flavor config, with paths under `/api/v1/`.
  - With no connection, a request fails at once as a `NetworkFailure`, without waiting for the timeout.
  - An auth interceptor adds the Bearer token. A 401 to a request that carried one fires `SessionExpiry`; the auth
    feature then clears the session and goes to sign-in. The network layer never clears it itself.
  - Retries cover idempotent requests only (GET, HEAD): after a lost connection, a timeout or a 502/503/504, at most
    twice, with backoff and jitter. A POST is never resent from here; sync push and payments carry their own keys.
  - Timeouts: 15 s to connect and 30 s to receive.
  - `application/problem+json` maps to typed failures (`failureFromDio`), and repositories return a `Result`
    through `guard()`.
  - Debug builds log method, path, status and time only: no headers, query strings or bodies (§10).
- **Real-time (built 2026-12-06, `lib/core/realtime/`; platform ADR 0013):**
  - The app asks the platform where to connect (`GET realtime`: Reverb's public key, host, port and the person's own
    channel); nothing about Reverb is built into the app. Turned off there, the app polls as before.
  - A Pusher protocol 7 client over `web_socket_channel`. It connects only while a screen listens, signs each join
    with `POST broadcasting/auth`, and joins `private-group.{id}` and `private-user.{id}`.
  - Reconnects with backoff (1 s doubling to 30 s) and joins the same channels again; pings after the server's
    activity timeout and counts a missing pong as a drop. Closes in the background and on sign-out, which also forgets
    the person's channel.
  - Events are signals (ids and counts, never balances): a screen that hears one fetches again through the API, so
    what it shows always passed the platform's policies. `LiveRefresh` gathers a burst into one fetch.

## 6. Native code (documented in `docs/native.md`)

- **SMS User Consent (Android, Kotlin):**
  - MethodChannel `chama/sms_consent`: `startSmsUserConsent()`, then a BroadcastReceiver for
    `SmsRetriever.SMS_RETRIEVED_ACTION`, then the consent intent. The 6-digit code is parsed and returned to Dart.
  - No READ_SMS permission, as Play policy requires.
  - Test it with the emulator's "send SMS" control.
- **Home-screen widget:**
  - Android: Kotlin, with RemoteViews or Jetpack Glance.
  - iOS: a Swift WidgetKit extension.
  - Data is shared through home_widget and refreshed from Dart.
- **Biometrics:** local_auth, falling back to the device PIN.
- **Contact picker:** the system picker intent, with no contacts permission.

## 7. Firebase

- **FCM:**
  - Ask for the Android 13+ notification permission at a sensible moment, not at first launch.
  - Use notification channels per type.
  - Data messages carry the deep-link route.
  - Register the device token with `POST /api/v1/devices`.
- **Crashlytics:** non-fatal reports for sync failures, with context but no personal data. Upload obfuscation symbols in
  CI.
- **Analytics:** screen views plus key funnels (sign-in, payment), with no personal data.
- **Remote Config:** `min_supported_version` (forces an update screen), `ai_ask_enabled` and `live_meeting_enabled`.

## 8. UI and UX

- **Look and copy:**
  - Material 3, with the brand colour still to be decided.
  - Light and dark themes, plus skeleton loaders and empty/error states.
  - Kiswahili copy is written natively and reviewed by Brian.
  - Locales are `en_KE` and `sw_KE` for dates and numbers.
- **Golden tests:** key screens in light/dark × en/sw × text scale 1.0/2.0, generated on Linux CI only.

## 9. Performance budgets (measure and record; don't guess)

- **Cold start** on a budget Android phone: target under 2.5 s, measured in profile mode.
- **Release APK size** (arm64, `--analyze-size`): target ≤ 20 MB.
- **Scrolling:** no jank in long lists (builders, `const` widgets, cached images). Profile with DevTools.

## 10. Security

- **Tokens and builds:**
  - Tokens live in secure storage.
  - Release builds are obfuscated with split debug info.
- **Certificate pinning:** decide in an ADR (the trade-off is cert rotation).
- **Statements and PII:** statement screens may set FLAG_SECURE (optional). No personal data in logs.

## 11. Testing strategy

- **Unit tests:**
  - repositories, the money and loan maths (shared vectors), formatting;
  - the sync engine, with a fake clock and fake transport.
- **Bloc tests:** every bloc and cubit.
- **Widget tests:** key screens, plus Flutter's accessibility guideline matchers (tap targets, labels, contrast).
- **Golden tests:** per §8.
- **Integration tests (patrol, Android emulator in CI):**
  - sign in, then pay (fake gateway on the dev stack, or demo), then see the statement update;
  - go offline, record cash, come back online, and see it synced.
- **Coverage gate:** ≥ 80% of `lib/`, excluding generated files.

## 12. Release

- **Before the first upload:** the **application ID is decided with Brian**. It can't change after the first Play
  upload.
- **Play setup:** Play App Signing, with the upload key in CI secrets.
- **Track order:**
  1. internal testing;
  2. closed testing (new personal accounts need **at least 12 testers opted in for 14 days** before they can apply for
     production);
  3. production.
- **Store listing and forms:**
  - Listing in English and Kiswahili; screenshots from the demo flavor.
  - Privacy policy URL (served by the platform), Data safety form and content rating.
  - The financial features declaration.
  - App-access instructions with a demo login for Google's reviewers.
- **Web:** the demo flavor on Firebase Hosting.
- **iOS:** builds in CI without signing. TestFlight only if Brian buys Apple Developer membership ($99/year).
