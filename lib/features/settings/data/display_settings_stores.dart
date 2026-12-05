import 'package:chama_ledger/features/settings/domain/display.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the language and theme in the same store as the session and the app lock, rather than adding a plugin for
/// two short strings.
final class SecureDisplaySettingsStore implements DisplaySettingsStore {
  new([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static const _language = 'display_language';
  static const _theme = 'display_theme';

  @override
  Future<DisplayPreferences> read() async {
    try {
      final language = await _storage.read(key: _language);
      final theme = await _storage.read(key: _theme);
      return DisplayPreferences(
        languageCode: const {'en', 'sw'}.contains(language) ? language : null,
        themeMode: ThemeMode.values.firstWhere((m) => m.name == theme, orElse: () => ThemeMode.system),
      );
    } on Object {
      return const DisplayPreferences();
    }
  }

  @override
  Future<void> write(DisplayPreferences preferences) async {
    final language = preferences.languageCode;
    await (language == null ? _storage.delete(key: _language) : _storage.write(key: _language, value: language));
    await _storage.write(key: _theme, value: preferences.themeMode.name);
  }
}

/// For the demo and tests: forgotten when the app closes.
final class InMemoryDisplaySettingsStore implements DisplaySettingsStore {
  DisplayPreferences _preferences = const DisplayPreferences();

  @override
  Future<DisplayPreferences> read() async => _preferences;

  @override
  Future<void> write(DisplayPreferences preferences) async => _preferences = preferences;
}
