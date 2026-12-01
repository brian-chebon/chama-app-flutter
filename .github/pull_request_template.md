## What and why

<!-- What changed, and why. Link the ROADMAP task or issue. -->

## How to test

<!-- Steps a reviewer can follow: flavor, device or emulator, and screenshots for UI changes. -->

## Checklist

- [ ] `dart format --set-exit-if-changed .` and `flutter analyze` are clean
- [ ] Tests added or updated (unit, bloc, widget or golden); `flutter test` passes
- [ ] Money stays an `int` in cents inside `Money`; no `double`
- [ ] Offline writes go through the outbox; approvals and payouts stay online-only
- [ ] Every new repository has a fake, and the `demo` flavor still runs without Firebase
- [ ] Tappable widgets have semantic labels and 48 dp targets; text scales to 200%
- [ ] No secrets or personal data in source, logs or analytics; fixtures are fictional
- [ ] `docs/ROADMAP.md` ticked, and an ADR added for any significant decision
- [ ] Commits are signed off (`git commit -s`)
