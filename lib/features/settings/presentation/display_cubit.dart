import 'package:chama_ledger/features/settings/domain/display.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The language and theme in use, read at start and kept when changed (SPEC §3.12).
class DisplayCubit extends Cubit<DisplayPreferences> {
  new(this._store) : super(const DisplayPreferences());

  final DisplaySettingsStore _store;

  Future<void> load() async {
    final preferences = await _store.read();
    // The app can close before a slow read answers.
    if (!isClosed) {
      emit(preferences);
    }
  }

  Future<void> setLanguage(String? languageCode) =>
      _save(DisplayPreferences(languageCode: languageCode, themeMode: state.themeMode));

  Future<void> setThemeMode(ThemeMode themeMode) =>
      _save(DisplayPreferences(languageCode: state.languageCode, themeMode: themeMode));

  Future<void> _save(DisplayPreferences preferences) async {
    emit(preferences);
    await _store.write(preferences);
  }
}
