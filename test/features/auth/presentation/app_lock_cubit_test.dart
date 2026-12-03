import 'package:bloc_test/bloc_test.dart';
import 'package:chama_ledger/features/auth/data/app_lock_fakes.dart';
import 'package:chama_ledger/features/auth/presentation/app_lock_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeDeviceAuthenticator phone;
  late InMemoryAppLockSettings settings;
  late DateTime now;

  setUp(() {
    phone = FakeDeviceAuthenticator();
    settings = InMemoryAppLockSettings();
    now = DateTime(2026, 12, 3, 9);
  });

  AppLockCubit build() => AppLockCubit(authenticator: phone, settings: settings, now: () => now);
  const on = AppLockState.unlocked(enabled: true, available: true);
  const off = AppLockState.unlocked(enabled: false, available: true);

  group('at launch', () {
    blocTest<AppLockCubit, AppLockState>(
      'locks a returning person who turned the lock on',
      setUp: () => settings = InMemoryAppLockSettings(enabled: true),
      build: build,
      act: (cubit) => cubit.start(returning: true),
      expect: () => [const AppLockState.locked()],
    );

    blocTest<AppLockCubit, AppLockState>(
      'does not lock right after signing in with a code',
      setUp: () => settings = InMemoryAppLockSettings(enabled: true),
      build: build,
      act: (cubit) => cubit.start(returning: false),
      expect: () => [on],
    );

    blocTest<AppLockCubit, AppLockState>(
      'does not lock someone who left it off',
      build: build,
      act: (cubit) => cubit.start(returning: true),
      expect: () => [off],
    );

    blocTest<AppLockCubit, AppLockState>(
      'opens unlocked on a phone that can no longer check its owner',
      setUp: () {
        settings = InMemoryAppLockSettings(enabled: true);
        phone.available = false;
      },
      build: build,
      act: (cubit) => cubit.start(returning: true),
      expect: () => [const AppLockState.unlocked(enabled: true, available: false)],
    );
  });

  group('unlocking', () {
    blocTest<AppLockCubit, AppLockState>(
      'unlocks when the check passes',
      build: build,
      seed: () => const AppLockState.locked(),
      act: (cubit) => cubit.unlock(reason: 'Unlock'),
      expect: () => [const AppLockState.locked(authenticating: true), on],
    );

    blocTest<AppLockCubit, AppLockState>(
      'stays locked, and says so, when it fails',
      setUp: () => phone.passes = false,
      build: build,
      seed: () => const AppLockState.locked(),
      act: (cubit) => cubit.unlock(reason: 'Unlock'),
      expect: () => [const AppLockState.locked(authenticating: true), const AppLockState.locked(failed: true)],
    );
  });

  group('the setting', () {
    blocTest<AppLockCubit, AppLockState>(
      'turns on only after the owner passes the check',
      build: build,
      seed: () => off,
      act: (cubit) => cubit.setEnabled(enabled: true, reason: 'Confirm'),
      expect: () => [on],
      verify: (_) async {
        expect(phone.prompts, 1);
        expect(await settings.isEnabled(), isTrue);
      },
    );

    blocTest<AppLockCubit, AppLockState>(
      'stays off when the check fails',
      setUp: () => phone.passes = false,
      build: build,
      seed: () => off,
      act: (cubit) => cubit.setEnabled(enabled: true, reason: 'Confirm'),
      expect: () => <AppLockState>[],
      verify: (_) async => expect(await settings.isEnabled(), isFalse),
    );

    blocTest<AppLockCubit, AppLockState>(
      'turns off',
      setUp: () => settings = InMemoryAppLockSettings(enabled: true),
      build: build,
      seed: () => on,
      act: (cubit) => cubit.setEnabled(enabled: false, reason: 'Confirm'),
      expect: () => [off],
      verify: (_) async => expect(await settings.isEnabled(), isFalse),
    );

    blocTest<AppLockCubit, AppLockState>(
      'is turned off for the next person after signing out',
      setUp: () => settings = InMemoryAppLockSettings(enabled: true),
      build: build,
      seed: () => on,
      act: (cubit) => cubit.reset(),
      expect: () => [off],
      verify: (_) async => expect(await settings.isEnabled(), isFalse),
    );
  });

  group('in the background', () {
    blocTest<AppLockCubit, AppLockState>(
      'locks after 5 minutes away',
      build: build,
      seed: () => on,
      act: (cubit) {
        cubit.backgrounded();
        now = now.add(const Duration(minutes: 5));
        cubit.resumed();
      },
      expect: () => [const AppLockState.locked()],
    );

    blocTest<AppLockCubit, AppLockState>(
      'stays open after a shorter trip away',
      build: build,
      seed: () => on,
      act: (cubit) {
        cubit.backgrounded();
        now = now.add(const Duration(minutes: 4, seconds: 59));
        cubit.resumed();
      },
      expect: () => <AppLockState>[],
    );

    blocTest<AppLockCubit, AppLockState>(
      'never locks with the setting off',
      build: build,
      seed: () => off,
      act: (cubit) {
        cubit.backgrounded();
        now = now.add(const Duration(hours: 1));
        cubit.resumed();
      },
      expect: () => <AppLockState>[],
    );
  });
}
