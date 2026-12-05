import 'package:material_ui/material_ui.dart';

/// The language and theme the person picked (SPEC §3.12). Null language and [ThemeMode.system] follow the phone.
@immutable
final class DisplayPreferences {
  const new({this.languageCode, this.themeMode = ThemeMode.system});

  /// `en` or `sw`, or null for the phone's language.
  final String? languageCode;
  final ThemeMode themeMode;

  Locale? get locale => switch (languageCode) {
    final String code => Locale(code),
    null => null,
  };

  @override
  bool operator ==(Object other) =>
      other is DisplayPreferences && other.languageCode == languageCode && other.themeMode == themeMode;

  @override
  int get hashCode => Object.hash(languageCode, themeMode);
}

/// Where [DisplayPreferences] are kept between launches.
abstract interface class DisplaySettingsStore {
  Future<DisplayPreferences> read();

  Future<void> write(DisplayPreferences preferences);
}
