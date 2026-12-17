import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_style.dart';

// Pastel glass (owner's reference, 2026-12-17; light + dark).
// The ONLY file a design style edits — values from design-language.md.

/// Text and selection ink (light) / its dark-mode counterpart.
const ink = Color(0xFF17171A);
const chalk = Color(0xFFF5F4F2);

AppStyle stylePack(ColorScheme s) =>
    s.brightness == Brightness.dark ? _dark : _light;

// Platform fonts (San Francisco); bold tabular numerals.
const _light = AppStyle(
  surface1: Color(0xFFF4F2F0), // warm off-white ground under the blobs
  surface2: Color(0xD1FFFFFF), // translucent white glass card
  surface3: Color(0xB3FFFFFF), // inner tile on a card
  surfaceOverlay: Color(0xFFFFFFFF),
  borderWidth: 0.5,
  borderColor: Color(0x14000000),
  radiusSm: 12,
  radiusMd: 18,
  radiusLg: 28,
  radiusXl: 32,
  // Contact, lift and a wide warm ambient: the card floats off the blobs.
  shadow3: [
    BoxShadow(color: Color(0x0D2B1A14), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x142B1A14), blurRadius: 12, offset: Offset(0, 4)),
    BoxShadow(
      color: Color(0x242B1A14),
      blurRadius: 44,
      spreadRadius: -6,
      offset: Offset(0, 20),
    ),
  ],
);

const _dark = AppStyle(
  surface1: Color(0xFF0F0F12),
  surface2: Color(0xD91C1C21), // graphite glass
  surface3: Color(0x14FFFFFF),
  surfaceOverlay: Color(0xFF1C1C21),
  borderWidth: 0.5,
  borderColor: Color(0x17FFFFFF),
  radiusSm: 12,
  radiusMd: 18,
  radiusLg: 28,
  radiusXl: 32,
  shadow3: [
    BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x73000000), blurRadius: 34, offset: Offset(0, 14)),
  ],
);
