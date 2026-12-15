import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_style.dart';

// Plaka (iOS-native chrome, competition-plate area colours; light + dark).
// The ONLY file a design style edits — values from design-language.md.

/// Interactive tint: monochrome ink (light) / chalk (dark). Area colours
/// live in `AppTokens.areas` and never decorate.
const ink = Color(0xFF151617);
const chalk = Color(0xFFF1F1EF);

List<BoxShadow> _sh(Color c, double blur, double y) => [
  BoxShadow(color: c, blurRadius: blur, offset: Offset(0, y)),
];

AppStyle stylePack(ColorScheme s) =>
    s.brightness == Brightness.dark ? _dark : _light;

// Platform fonts (San Francisco); numerals use heavy tabular SF.
const _light = AppStyle(
  surface1: Color(0xFFECEDEE), // chalk-concrete ground
  surface2: Color(0xFFFFFFFF), // cards
  surface3: Color(0xFFF6F6F7),
  surfaceOverlay: Color(0xFFFFFFFF),
  borderWidth: 0.5,
  borderColor: Color(0xFFD5D6D9),
  radiusSm: 10,
  radiusMd: 14,
  radiusLg: 18,
  radiusXl: 22,
  shadow3: [
    BoxShadow(color: Color(0x14000000), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0F000000), blurRadius: 16, offset: Offset(0, 6)),
  ],
);

final _dark = AppStyle(
  surface1: const Color(0xFF141516), // rubber black
  surface2: const Color(0xFF222326), // graphite cards
  surface3: const Color(0xFF2B2C30),
  surfaceOverlay: const Color(0xFF2B2C30),
  borderWidth: 0.5,
  borderColor: const Color(0xFF34363A),
  radiusSm: 10,
  radiusMd: 14,
  radiusLg: 18,
  radiusXl: 22,
  shadow3: _sh(const Color(0x99000000), 20, 8),
);
