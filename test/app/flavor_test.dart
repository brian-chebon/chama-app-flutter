import 'package:chama_ledger/app/flavor.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher _refused(String why) =>
    throwsA(isA<FlavorConfigException>().having((e) => e.message, 'message', contains(why)));

void main() {
  group('demo', () {
    test('needs no config, and ignores a server it is given', () {
      final config = FlavorConfig.parse(Flavor.demo, const {'API_BASE_URL': 'https://chama.example'});

      expect(config.flavor, Flavor.demo);
      expect(config.apiBaseUrl, isNull);
    });

    test('uses fake data and runs without Firebase', () {
      final config = FlavorConfig.parse(Flavor.demo, const {});

      expect(config.usesFakeData, isTrue);
      expect(config.usesFirebase, isFalse);
    });
  });

  group('dev and prod', () {
    test('use the platform and Firebase', () {
      for (final flavor in [Flavor.dev, Flavor.prod]) {
        final config = FlavorConfig.parse(flavor, const {'API_BASE_URL': 'https://chama.example'});

        expect(config.usesFakeData, isFalse, reason: flavor.name);
        expect(config.usesFirebase, isTrue, reason: flavor.name);
      }
    });

    test('dev reaches a local platform over http', () {
      final config = FlavorConfig.parse(Flavor.dev, const {'API_BASE_URL': 'http://10.0.2.2:8000/'});

      expect(config.apiBaseUrl, Uri.parse('http://10.0.2.2:8000'));
    });

    test('refuse to start without API_BASE_URL, naming the file to pass', () {
      expect(() => FlavorConfig.parse(Flavor.dev, const {}), _refused('--dart-define-from-file=env/dev.json'));
      expect(() => FlavorConfig.parse(Flavor.prod, const {'API_BASE_URL': ''}), _refused('env/prod.json'));
    });

    test('refuse a value that is not an http(s) URL', () {
      for (final value in ['10.0.2.2', '/api/v1', 'ftp://chama.example', 'https://']) {
        expect(() => FlavorConfig.parse(Flavor.dev, {'API_BASE_URL': value}), _refused('http(s) URL'), reason: value);
      }
    });

    test('refuse a path, since the app adds /api/v1 itself', () {
      for (final value in ['http://10.0.2.2/api/v1', 'https://chama.example/?x=1', 'https://chama.example/#top']) {
        expect(() => FlavorConfig.parse(Flavor.dev, {'API_BASE_URL': value}), _refused('origin only'), reason: value);
      }
    });

    test('prod refuses plain http', () {
      expect(() => FlavorConfig.parse(Flavor.prod, const {'API_BASE_URL': 'http://chama.example'}), _refused('https'));
    });
  });

  group('checkBuildFlavor', () {
    final prod = FlavorConfig.parse(Flavor.prod, const {'API_BASE_URL': 'https://chama.example'});

    test('accepts the matching --flavor, or none (web, tests)', () {
      expect(() => prod.checkBuildFlavor('prod'), returnsNormally);
      expect(() => prod.checkBuildFlavor(null), returnsNormally);
    });

    test('refuses an entry point built under another flavor', () {
      expect(() => prod.checkBuildFlavor('demo'), _refused('--flavor prod -t lib/main_prod.dart'));
    });
  });
}
