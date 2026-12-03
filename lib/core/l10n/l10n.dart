import 'package:chama_ledger/core/l10n/gen/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

export 'package:chama_ledger/core/l10n/gen/app_localizations.dart';

/// The delegates for `MaterialApp.localizationsDelegates`. Use this, not `AppLocalizations.localizationsDelegates`.
///
/// The generated list names `flutter_localizations`' Material delegate, which serves the deprecated
/// `package:flutter/material.dart`. This app's widgets come from `material_ui`, which looks up its own
/// `MaterialLocalizations`, so with the generated list a Kiswahili phone gets no Material strings and widgets that need
/// them (the back button's tooltip, date pickers) throw "No MaterialLocalizations found". English still works through
/// `MaterialApp`'s built-in English delegate, which hides the bug. `material_ui`'s list also brings the Cupertino and
/// Widgets delegates.
const List<LocalizationsDelegate<Object?>> appLocalizationsDelegates = [
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

/// `context.l10n.appTitle` instead of `AppLocalizations.of(context).appTitle`.
extension AppLocalizationsContext on BuildContext {
  /// The strings for the nearest locale.
  AppLocalizations get l10n => AppLocalizations.of(this);
}
