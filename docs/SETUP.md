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
- **Keys:** `API_BASE_URL`, `PLAY_STORE_URL`.
  - Read today: `API_BASE_URL`, the platform's origin with no path (`http://10.0.2.2`; the app adds `/api/v1`). `dev`
    and `prod` stop at launch without it, and `prod` requires https (`lib/app/flavor.dart`). `PLAY_STORE_URL` is read
    when its feature lands.
  - No Reverb keys: the app asks the platform for them after sign-in (`GET realtime`), so a new key or host needs no
    new build.
- **Firebase:** `flutterfire configure` runs per flavor. The generated options and service files stay out of git (see
  `.gitignore`), and CI writes them from secrets.

## 4. Running against the platform locally

- **Start the platform:** run it with Sail in `../chama-platform-laravel` (its `docs/SETUP.md` §4).
- **Which URL to use:**
  - The Android emulator reaches this machine at `http://10.0.2.2`.
  - A real phone needs the platform's cloudflared tunnel URL.
  - Live updates: the platform's `REVERB_PUBLIC_HOST` and `REVERB_PUBLIC_PORT` must be reachable from the phone
    (`10.0.2.2` and `8080` for the emulator; the tunnel's host and 443 for a real phone).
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

## 8. Release signing and the first Play upload

Play App Signing: Google keeps the key that signs what users install, and you sign each upload with an **upload
key** that you keep. A lost upload key can be reset through Play support, but it takes days, so back it up.

1. **Create the upload key** once, outside the repo. `keytool` ships with Android Studio (`jbr/bin/keytool`).

   ```sh
   mkdir -p ~/keys
   keytool -genkeypair -v -keystore ~/keys/chama-ledger-upload.jks -storetype PKCS12 \
     -alias upload -keyalg RSA -keysize 2048 -validity 10000
   ```

   Keep the password in a password manager and a copy of the `.jks` file somewhere safe.
2. **Point Gradle at it** in `android/key.properties` (gitignored). `storeFile` must be an absolute path:

   ```properties
   storeFile=/home/<you>/keys/chama-ledger-upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```

   Without this file, release builds are signed with the debug key. That keeps CI and `flutter run --release` working,
   and Play refuses a debug-signed bundle, so one can't reach the store by mistake.
3. **Build the bundle.** It needs `env/prod.json` with the production `API_BASE_URL` (https only; the app refuses to
   start without it). Raise the build number after `+` in `pubspec.yaml`'s `version` for every upload.

   ```sh
   flutter build appbundle --flavor prod -t lib/main_prod.dart --dart-define-from-file=env/prod.json \
     --obfuscate --split-debug-info=build/symbols
   ```

   The bundle is `build/app/outputs/bundle/prodRelease/app-prod-release.aab`. Keep `build/symbols` for each version:
   it turns obfuscated crash stacks back into names.
4. **Play Console:** create the app, then *Testing → Internal testing → Create release*, accept Play App Signing and
   upload the `.aab`. For the closed test, add at least 12 testers (an email list or a Google Group); each must opt
   in from the link and stay opted in for 14 days before you can apply for production.
5. **App Links:** *Test and release → App integrity* then shows the app signing key's SHA-256. The platform's
   `/.well-known/assetlinks.json` needs it (SPEC §3.11): set `ANDROID_APP_SHA256` on the platform, and build the app
   with `-PappLinkHost=<platform domain>` (docs/native.md, "Join links").
