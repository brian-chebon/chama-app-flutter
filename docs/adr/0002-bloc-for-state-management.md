# 0002. BLoC for state management

- **Status:** accepted
- **Date:** 2026-12-01

## Context

Several flows are long-running and driven by events from outside the screen:
- the M-Pesa payment wait, which listens on a WebSocket, falls back to polling and times out after 2 minutes;
- the offline queue, which changes as sync runs in the background;
- sign-in with OTP autofill and biometrics.

These need state that is easy to test step by step, and a clear rule for where logic lives so widgets stay thin. The
options considered were flutter_bloc, Riverpod, Provider with ChangeNotifier, and GetX.

## Decision

Use **flutter_bloc**.

- **BLoC** (explicit events) for flows like payment, sync, sign-in and live meetings. **Cubit** for simple screens such
  as settings or a filtered list.
- States are Dart 3 **sealed classes**, so every `switch` in the UI is checked for exhaustiveness.
- **Layering:** widgets talk only to blocs and cubits. Blocs and cubits depend on repository interfaces, never on dio or
  drift. Dependencies are wired with **get_it**.
- Every bloc and cubit has **bloc_test** tests.

## Consequences

- Each flow becomes a list of events and states that `bloc_test` can drive and assert, including the payment timeout and
  the WebSocket-to-polling fallback, with fake repositories and no device.
- The library is widely used and well documented, so the code is familiar to other Flutter developers.
- It costs more boilerplate than Riverpod or Provider. Cubits keep simple screens short, and freezed generates the
  state classes' boilerplate.
- Revisit if a feature needs fine-grained dependency graphs that blocs make awkward. Riverpod would then be the first
  alternative, adopted per feature.
