# Native code

What the app changes or adds on Android and iOS, and why. Keep each piece small (CLAUDE.md: native code); Dart-side
logic stays in Dart with its own tests.

## App lock (local_auth)

The app lock (SPEC §3.1, §3.12) uses the phone's own fingerprint, face or screen-lock check through local_auth 3.

**Android:**
- `MainActivity` extends `FlutterFragmentActivity`, not `FlutterActivity`: the system prompt (BiometricPrompt) is
  shown as a fragment.
- `LaunchTheme` and `NormalTheme` (in `values/` and `values-night/`) inherit from `Theme.AppCompat.DayNight.NoActionBar`.
  Our minimum SDK is 24, and on Android 8 and below the prompt crashes without an AppCompat theme.
- `USE_BIOMETRIC` in the main manifest, so every flavor can offer the lock.
- The prompt allows the screen lock's PIN, pattern or password as well as biometrics (`biometricOnly: false`), so
  phones without a fingerprint reader can still lock the app.

**iOS:** `NSFaceIDUsageDescription` in `Info.plist` ("Unlock Chama Ledger with Face ID."). Without it, iOS ends the
app the first time Face ID is asked for.

**Testing:** on an emulator, enrol a fingerprint in Settings > Security, then use the emulator's extended controls
(Fingerprint) to touch the sensor. In widget tests, local_auth's platform call never answers, so `setUpDemo` swaps in
`FakeDeviceAuthenticator`.
