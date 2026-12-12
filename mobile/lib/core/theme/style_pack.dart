import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_style.dart';

// Cupertino Native (emulated iOS 15–18 chrome; seed #2E7D7A, light + dark).
// The ONLY file a design style edits — values from design-language.md.

/// Brand seed; `DynamicSchemeVariant.fidelity` keeps the tint hue-exact.
const brandSeed = Color(0xFF2E7D7A);

List<BoxShadow> _sh(Color c, double blur, double y) => [
  BoxShadow(color: c, blurRadius: blur, offset: Offset(0, y)),
];

AppStyle stylePack(ColorScheme s) =>
    s.brightness == Brightness.dark ? _dark(s) : _light(s);

// STAND-IN(MS7): displayFont/bodyFont stay null (platform fonts) until
// brand fonts are bundled under assets/fonts/.
AppStyle _light(ColorScheme s) => AppStyle(
  surface1: s.surfaceContainerLow,
  surface2: s.surfaceContainerLowest,
  surface3: s.surfaceContainerLowest,
  surfaceOverlay: s.surfaceContainerLowest,
  borderWidth: 0.5,
  borderColor: s.outlineVariant.withValues(alpha: 0.6),
  radiusSm: 10,
  radiusMd: 12,
  radiusLg: 10,
  radiusXl: 10,
  shadow3: _sh(s.shadow.withValues(alpha: 0.10), 20, 8),
);

AppStyle _dark(ColorScheme s) => AppStyle(
  surface1: Colors.black, // OLED black by design
  surface2: s.surfaceContainerLow,
  surface3: s.surfaceContainer,
  surfaceOverlay: s.surfaceContainer,
  borderWidth: 0.5,
  borderColor: s.outlineVariant.withValues(alpha: 0.6),
  radiusSm: 10,
  radiusMd: 12,
  radiusLg: 10,
  radiusXl: 10,
  shadow3: _sh(s.shadow.withValues(alpha: 0.6), 20, 8),
);
