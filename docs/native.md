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

## SMS User Consent (sign-in code)

The code step fills in the sign-in code from the text the platform sends, once the person allows it (SPEC §3.1, §6).
It needs no SMS permission, as Play policy requires.

**Android (Kotlin):** `SmsConsentHandler` on the MethodChannel `chama/sms_consent`, created in
`MainActivity.configureFlutterEngine` and disposed in `cleanUpFlutterEngine`.
- `start` calls `SmsRetriever.getClient(activity).startSmsUserConsent(null)` (any sender: the platform's sender ID
  differs by country and SMS provider) and registers a receiver for `SMS_RETRIEVED_ACTION`, exported but guarded by
  `SmsRetriever.SEND_PERMISSION`, so only Play services can send it.
- When a text with a code arrives from a number not in the person's contacts, Android's consent screen opens
  (`startActivityForResult`); `MainActivity.onActivityResult` hands the result back. Allowed: the call answers with the
  message text. Declined, no message within Play services' five minutes, or any failure: null.
- A new `start` replaces a waiting one; `stop` gives up when the person leaves the code screen.
- Dependency: `com.google.android.gms:play-services-auth-api-phone` 18.3.1, and `androidx.core` for
  `ContextCompat.registerReceiver` with `RECEIVER_EXPORTED` (required from Android 14).

**Dart:** `MethodChannelSmsCodeReader` (`lib/core/native/sms_code_reader.dart`) finds the code with `otpFrom`: six
digits standing alone, so a phone number or an amount is never taken for one. The parsing lives in Dart, with its own
tests; Kotlin only returns the text. `SignInPage` gets the reader in dev and prod on Android; the demo and the web have
none, and the person types the code. A code filled in signs in at once, unless the person has started typing.

**Testing:** run the dev flavor on an emulator, ask for a code, then send a text from the emulator's extended controls
(Phone > SMS) from a number that isn't a contact, containing a 6-digit code. Widget tests use a scripted reader; the
channel is tested with a mock method-call handler.

## Join links (Android App Links)

An official's invite text links to `https://<platform>/join/<code>`, where the code is the invite's membership id
(SPEC §3.11). `AndroidManifest.xml` claims `/join/` on that host with `android:autoVerify="true"`; the host is the
`appLinkHost` Gradle property (`-PappLinkHost=…`, default `chama.example.com`). Android opens the app only after it
reads the platform's `/.well-known/assetlinks.json` and finds this app's package and signing-certificate SHA-256 there;
the platform builds that file from `ANDROID_APP_PACKAGES` and `ANDROID_APP_SHA256`. Until then the link opens the
platform's join page in the browser, which says to get the app.

In the app, go_router routes `/join/:invite` to the join screen: signed out, the link waits through sign-in (`?from=`);
signed in, the screen finds the invite among the person's (`GET me`) and joins or turns it down. Home also lists every
invite waiting for an answer, for people who lost the text.

Check on a phone: `adb shell pm get-app-links io.github.brianchebon.chama_ledger` shows `verified` for the host once the
file is right; `adb shell am start -a android.intent.action.VIEW -d https://<host>/join/<id>` opens the screen.


## Home-screen widget (home_widget)

`ChamaWidgetProvider.kt` draws four lines on the Android home screen: the group's name, the person's savings, the next
contribution due (or what they are behind by), and when it was written (SPEC §3.13). The app writes the lines, already
in the person's language and with the money formatted, through home_widget's storage every time home shows new numbers,
then asks Android to redraw the provider (`lib/core/native/home_screen_widget.dart`). The Kotlin side only reads the
four strings (`title`, `balance`, `due`, `updated`), so there is no second copy of the formatting or the Kiswahili.

- **Privacy:** with the app lock on, the widget names the group and shows "Open the app to see your numbers." instead
  of any money. Turning the lock on blanks the widget at once; signing out (clearing the session) blanks it too, so the
  next person on the phone never sees the last one's numbers.
- **No polling:** `updatePeriodMillis` is 0. The widget is as fresh as the last time home loaded, which the bottom line
  says.
- **Tap:** opens the app through `HomeWidgetLaunchIntent`, behind the app lock when it is on.
- **Colours:** `res/values/widget.xml` and `values-night/` hold the theme's surface and text colours for light and dark;
  `values-sw/` translates the two strings Android itself shows (the widget picker's description and the empty state).
- **iOS:** not yet. It needs a WidgetKit extension target in Xcode with an App Group shared with the app, which can't
  be added without Xcode; until then `NoHomeScreenWidget` makes every call a no-op there and on the web.

Check on a phone: long-press the home screen, add "Chama Demo" (or the flavor's name) from the widgets list, then open
the app once; the widget shows the demo member's savings and next contribution.
