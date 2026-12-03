import 'package:flutter/foundation.dart';

/// The three builds of the app (docs/adr/0004-flavors-and-demo-mode.md). Each has an entry point, `lib/main_<name>.dart`,
/// and on Android a product flavor of the same name.
enum Flavor {
  /// Fake repositories and seeded fictional data. No backend, no Firebase: anyone can try it.
  demo,

  /// A local or staging platform, and the dev Firebase project.
  dev,

  /// The production platform and Firebase project. What the Play Store gets.
  prod,
}

/// What differs between the flavors, read once at startup from the `--dart-define`s (`env/<flavor>.json`).
@immutable
final class FlavorConfig {
  const new _({required this.flavor, this.apiBaseUrl});

  /// Reads the config for [flavor] from this build's `--dart-define`s. Throws [FlavorConfigException] if it's incomplete.
  factory fromEnvironment(Flavor flavor) =>
      FlavorConfig.parse(flavor, const {'API_BASE_URL': String.fromEnvironment('API_BASE_URL')});

  /// Builds the config for [flavor] from [env], the define values by key (empty when not given).
  factory parse(Flavor flavor, Map<String, String> env) {
    if (flavor == Flavor.demo) {
      // The demo never talks to a server, whatever was passed in.
      return const FlavorConfig._(flavor: Flavor.demo);
    }

    return FlavorConfig._(flavor: flavor, apiBaseUrl: _origin(flavor, env['API_BASE_URL'] ?? ''));
  }

  final Flavor flavor;

  /// The platform's origin, such as `http://10.0.2.2` for a local platform seen from the Android emulator. The network
  /// layer adds the paths (`/api/v1/...`, `/broadcasting/auth`). Null in the demo.
  final Uri? apiBaseUrl;

  /// Whether the app uses the fake repositories and seeded fictional data instead of the platform API.
  bool get usesFakeData => flavor == Flavor.demo;

  /// Whether the app starts Firebase (push, Crashlytics, Analytics, Remote Config). The demo must run without it, so
  /// Firebase-only features check this and stay off instead of crashing.
  bool get usesFirebase => flavor != Flavor.demo;

  /// Throws [FlavorConfigException] if the app was built with a different `--flavor` from this entry point's, such as
  /// `--flavor demo -t lib/main_prod.dart`, which would put production behaviour under the demo's app ID.
  ///
  /// [buildFlavor] is Flutter's `appFlavor`. It is null where there is no `--flavor` (web, iOS until it has schemes,
  /// tests), which is fine.
  void checkBuildFlavor(String? buildFlavor) {
    if (buildFlavor != null && buildFlavor != flavor.name) {
      throw FlavorConfigException(
        'Built with --flavor $buildFlavor but started from lib/main_${flavor.name}.dart. '
        'Use them in pairs: --flavor ${flavor.name} -t lib/main_${flavor.name}.dart.',
      );
    }
  }

  static Uri _origin(Flavor flavor, String value) {
    final file = 'env/${flavor.name}.json';
    if (value.isEmpty) {
      throw FlavorConfigException(
        'API_BASE_URL is missing for ${flavor.name}. Run with --dart-define-from-file=$file'
        '${flavor == Flavor.dev ? ' (copy env/dev.example.json to start)' : ''}.',
      );
    }

    final uri = Uri.tryParse(value);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) {
      throw FlavorConfigException(
        'API_BASE_URL in $file must be an http(s) URL such as http://10.0.2.2, not "$value".',
      );
    }
    if ((uri.path.isNotEmpty && uri.path != '/') || uri.hasQuery || uri.hasFragment) {
      throw FlavorConfigException(
        'API_BASE_URL in $file is the platform origin only, such as ${uri.origin}, not "$value": '
        'the app adds /api/v1 itself.',
      );
    }
    if (flavor == Flavor.prod && !uri.isScheme('https')) {
      throw FlavorConfigException('API_BASE_URL for prod must use https, not "$value".');
    }

    return Uri.parse(uri.origin);
  }
}

/// A flavor's config is incomplete or doesn't match the build. Thrown at launch, so it never surfaces as a confusing
/// network error later.
final class FlavorConfigException implements Exception {
  const new(this.message);

  final String message;

  @override
  String toString() => 'FlavorConfigException: $message';
}
