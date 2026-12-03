import 'package:bloc_test/bloc_test.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/phone/phone_number.dart';
import 'package:chama_ledger/features/auth/data/fake_auth_repository.dart';
import 'package:chama_ledger/features/auth/presentation/sign_in_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
  final phone = PhoneNumber.tryParse('0700 000 000')!;
  late FakeAuthRepository repository;

  setUp(() => repository = FakeAuthRepository(demo, latency: Duration.zero));

  SignInBloc build() => SignInBloc(repository);

  group('phone step', () {
    blocTest<SignInBloc, SignInState>(
      'refuses what is not a phone number, without asking the platform',
      build: build,
      act: (bloc) => bloc.add(const SignInPhoneSubmitted('0700')),
      expect: () => [const SignInState.phone(problem: SignInProblem.invalidPhone)],
    );

    blocTest<SignInBloc, SignInState>(
      'asks for a code, then moves to the code step',
      build: build,
      act: (bloc) => bloc.add(const SignInPhoneSubmitted('0700 000 000')),
      expect: () => [const SignInState.phone(submitting: true), SignInState.code(phone: phone)],
    );

    blocTest<SignInBloc, SignInState>(
      'stays on the phone step when the request fails',
      build: build,
      act: (bloc) {
        repository.failure = const NetworkFailure();
        bloc.add(const SignInPhoneSubmitted('0700 000 000'));
      },
      expect: () => [const SignInState.phone(submitting: true), const SignInState.phone(failure: NetworkFailure())],
    );
  });

  group('code step', () {
    blocTest<SignInBloc, SignInState>(
      'signs in with the right code',
      build: build,
      seed: () => SignInState.code(phone: phone),
      act: (bloc) => bloc.add(const SignInCodeSubmitted(' ${DemoData.otp} ')),
      expect: () => [
        SignInState.code(phone: phone, submitting: true),
        isA<SignInDone>().having((done) => done.session.user, 'user', demo.user),
      ],
    );

    blocTest<SignInBloc, SignInState>(
      'asks for all 6 digits before asking the platform',
      build: build,
      seed: () => SignInState.code(phone: phone),
      act: (bloc) => bloc.add(const SignInCodeSubmitted('1234')),
      expect: () => [SignInState.code(phone: phone, problem: SignInProblem.incompleteCode)],
    );

    blocTest<SignInBloc, SignInState>(
      'says the code is wrong when the platform refuses it',
      build: build,
      seed: () => SignInState.code(phone: phone),
      act: (bloc) => bloc.add(const SignInCodeSubmitted('000000')),
      expect: () => [
        SignInState.code(phone: phone, submitting: true),
        SignInState.code(phone: phone, problem: SignInProblem.wrongCode),
      ],
    );

    blocTest<SignInBloc, SignInState>(
      'keeps the code step when the platform is out of reach',
      build: build,
      seed: () => SignInState.code(phone: phone),
      act: (bloc) {
        repository.failure = const NetworkFailure();
        bloc.add(const SignInCodeSubmitted(DemoData.otp));
      },
      expect: () => [
        SignInState.code(phone: phone, submitting: true),
        SignInState.code(phone: phone, failure: const NetworkFailure()),
      ],
    );

    blocTest<SignInBloc, SignInState>(
      'sends a new code',
      build: build,
      seed: () => SignInState.code(phone: phone, problem: SignInProblem.wrongCode),
      act: (bloc) => bloc.add(const SignInCodeResendRequested()),
      expect: () => [SignInState.code(phone: phone, submitting: true), SignInState.code(phone: phone, resent: true)],
    );

    blocTest<SignInBloc, SignInState>(
      'goes back to the phone step for another number',
      build: build,
      seed: () => SignInState.code(phone: phone),
      act: (bloc) => bloc.add(const SignInNumberChangeRequested()),
      expect: () => [const SignInState.phone()],
    );
  });
}
