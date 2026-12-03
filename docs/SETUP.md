# Setup: tools, accounts and configuration

## 1. Tools

| Tool | Why | Check |
|---|---|---|
| Flutter (stable) + Dart | The app | `flutter doctor -v` |
| Android SDK, an emulator (API 35+, x86_64), Java 17/21 for Gradle | Android builds and patrol tests | `flutter doctor -v`, `adb devices` |
| Chrome | Web builds and debugging | `flutter devices` |
| Firebase CLI and FlutterFire CLI | Firebase config per flavor, Hosting | `firebase --version`; `dart pub global activate flutterfire_cli` |
| Patrol CLI | Integration tests | `dart pub global activate patrol_cli` |
| Ruby + Bundler + Fastlane | Play uploads (Phase 4) | `bundle exec fastlane --version` |
| VS Code (Dart + Flutter extensions) + Claude Code | Editor and agent (see `.vscode/extensions.json`) | |
| macOS + Xcode | Only to build iOS locally; CI builds iOS for you | |

**Gradle's JDK:** Android Studio's bundled JDK works. If Gradle complains about the Java version, point Flutter at a
JDK 17 or 21 with `flutter config --jdk-dir <path>`.

**PATH:** add `$ANDROID_HOME/platform-tools` to `PATH` so `adb` works in the terminal.

## 2. Accounts

| Service | What you need | Notes |
|---|---|---|
| GitHub | Public repo, Actions | Actions minutes (including macOS) are free on public repos |
| Firebase | Projects for `dev` and `prod`; FCM, Crashlytics, Analytics, Remote Config, Hosting, App Distribution | All free on the Spark plan |
| Google Play Console | Developer account ($25 one-time) and identity verification | New personal accounts: closed test with **≥ 12 testers for 14 days** before production access |
| Apple Developer | Optional ($99/year) | Only for TestFlight or the App Store |

## 3. Environment files

- **Files:**
  - `env/demo.json` is committed. It needs no backend, and the demo ignores any keys it is given.
  - `env/dev.json` and `env/prod.json` are gitignored. Start with `cp env/dev.example.json env/dev.json`.
- **Keys:** `API_BASE_URL`, `REVERB_HOST`, `REVERB_PORT`, `REVERB_SCHEME`, `REVERB_APP_KEY`, `PLAY_STORE_URL`.
  - Read today: `API_BASE_URL`, the platform's origin with no path (`http://10.0.2.2`; the app adds `/api/v1`). `dev`
    and `prod` stop at launch without it, and `prod` requires https (`lib/app/flavor.dart`). The other keys are read
    when their features land.
- **Firebase:** `flutterfire configure` runs per flavor. The generated options and service files stay out of git (see
  `.gitignore`), and CI writes them from secrets.

## 4. Running against the platform locally

- **Start the platform:** run it with Sail in `../chama-platform-laravel` (its `docs/SETUP.md` §4).
- **Which URL to use:**
  - The Android emulator reaches this machine at `http://10.0.2.2`.
  - A real phone needs the platform's cloudflared tunnel URL.
  - Reverb uses the same host on its port, or through the tunnel.
- **Test OTP autofill:** send an SMS to the emulator from its extended controls (Phone → SMS). The message must contain
  the code.

## 5. Connecting to GitHub (first push)

1. On GitHub, create an **empty** public repository: no README, .gitignore or licence.
2. In this folder, `git config --local --list` should show the owner's email and `commit.gpgsign=true`. The folder is
   already a git repo with the repo-local identity set, so don't clone over it.
3. `git remote add origin git@github.com:<github-user>/chama-app-flutter.git`
4. Make the first commit, signed and with sign-off, then run `git push -u origin main`.
5. On GitHub:
   - Protect `main` (require a PR and green CI).
   - Turn on Dependabot alerts and secret scanning.
   - Add the secrets from §6.

## 6. CI/CD secrets

- **Android signing:** `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`,
  `ANDROID_KEY_PASSWORD`.
- **Play uploads:** `PLAY_SERVICE_ACCOUNT_JSON` (Play Console API access, used by Fastlane).
- **Firebase config:** `FIREBASE_OPTIONS_DEV`, `FIREBASE_OPTIONS_PROD`, `GOOGLE_SERVICES_JSON_DEV`,
  `GOOGLE_SERVICES_JSON_PROD` (base64).
- **Hosting:** `FIREBASE_SERVICE_ACCOUNT_HOSTING`, for the web demo deploy.
- **Coverage:** `CODECOV_TOKEN` (optional).

## 7. Costs

- Google Play: $25 once.
- Apple Developer: $99/year, optional.
- Firebase Spark: free.
- GitHub Actions on a public repo: free.
- A budget Android phone for performance checks: optional. A friend's phone works.
