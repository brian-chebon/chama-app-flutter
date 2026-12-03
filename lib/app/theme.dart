import 'package:material_ui/material_ui.dart';

/// The colour both themes are generated from (Material 3 tonal palettes, SPEC §8).
///
/// A placeholder deep teal until Brian picks the brand colour: changing this one value changes every colour in both
/// themes. It is kept away from M-Pesa green, so the app never looks like Safaricom's.
const brandSeed = Color(0xFF006A6A);

/// The app's light or dark theme.
ThemeData appTheme(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(seedColor: brandSeed, brightness: brightness),
  // 48 dp tap targets and standard spacing on every platform, the web demo included (CLAUDE.md rule 5). Material
  // shrinks both on desktop and web by default.
  materialTapTargetSize: MaterialTapTargetSize.padded,
  visualDensity: VisualDensity.standard,
);
