import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// The root widget.
///
/// For now it shows the product name and what it does, in the phone's language. The app shell task brings the router,
/// the light and dark themes and dependency injection.
class ChamaApp extends StatelessWidget {
  const new({super.key, this.locale});

  /// Forces a language (in tests, and later from the language setting). Null follows the phone.
  final Locale? locale;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => context.l10n.appTitle,
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const _WelcomePage(),
    );
  }
}

class _WelcomePage extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Text(l10n.appTagline, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
      ),
    );
  }
}
