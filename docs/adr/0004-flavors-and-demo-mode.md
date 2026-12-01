# 0004. Flavors and a demo mode

- **Status:** accepted
- **Date:** 2026-12-01

## Context

The app has three audiences with different needs:
- **Reviewers** should be able to try it in a browser or on a phone with no account, no backend and no Firebase project.
- **Development** runs against a local or staging platform API with its own Firebase project.
- **Store releases** use the production API and Firebase project.

Store screenshots and tests also need stable, fictional data.

## Decision

Build three flavors: `demo`, `dev` and `prod`.

- **Entry points.** `lib/main_demo.dart`, `lib/main_dev.dart` and `lib/main_prod.dart` each set up a flavor config
  (base URL, feature switches, whether Firebase is used) and start the same app.
- **Android.** `productFlavors`, with application ID suffixes `.demo` and `.dev`, so all three can be installed side by
  side. iOS schemes come later; CI builds iOS without code signing.
- **Configuration.** Passed with `--dart-define-from-file`. `env/demo.json` is committed; `env/dev.json` and
  `env/prod.json` are gitignored. None of them holds a real secret, because anything compiled into an app can be
  extracted from it.
- **Demo data.** The demo flavor uses the **fake repositories** with seeded fictional data. Every repository has a fake,
  and the same fakes serve the tests.
- **Firebase is optional.** It is initialised only when the flavor has a Firebase config, so the demo flavor starts
  without it.
- **Web demo.** Built from `lib/main_demo.dart` and hosted on Firebase Hosting.

## Consequences

- Anyone can try the app from a link, and store screenshots come from repeatable data.
- Every repository must have a fake implementation. This is more code, but it is the same code the tests use.
- Demo data must stay fictional: no real names, phone numbers or ID numbers.
- CI builds more than one flavor, which adds build time.
- Firebase-only features (push, Crashlytics, Remote Config) are absent in the demo. Their code paths must handle that
  cleanly instead of crashing.
