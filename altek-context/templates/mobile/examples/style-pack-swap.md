# Example: Style-Pack Swap — Proof of Mechanics

One composition — `AppCard` + `AppTextField` + `AppButton` + `showAppSheet` — rendered under four style
packs. The widget code appears ONCE and never changes; each reskin is nothing but a different
`lib/core/theme/style_pack.dart` filling the same `AppStyle` slot set. Your project ships one pack
(`{{DESIGN_STYLE}}` → `standards/design-language.md`); the other three prove the contract.

HARD RULE: widgets never branch on a style name; `style_pack.dart` is the only file that differs between packs.
HARD RULE: if a new style needs a widget change, the slot contract is being violated — stop, extend `AppStyle` (normative home: [standards/design-tokens.md](standards/design-tokens.md)) so EVERY pack gains the new slot, then fill it in every pack.

## The composition (written once)

```dart
// lib/features/settings/presentation/widgets/account_card.dart — zero style-specific code
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/theme_context.dart';
import 'package:{{PACKAGE_NAME}}/core/widgets/app_button.dart';
import 'package:{{PACKAGE_NAME}}/core/widgets/app_card.dart';
import 'package:{{PACKAGE_NAME}}/core/widgets/app_sheet.dart';
import 'package:{{PACKAGE_NAME}}/core/widgets/app_text_field.dart';

// FOCAL: "Save changes" (the only filled button). PATTERN: form + bottom actions. RHYTHM: lg between fields, xl before actions.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.onSave, required this.onReset, required this.saving});
  final VoidCallback onSave, onReset;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final sp = context.tokens.space;
    return AppCard(
      title: Text(context.l10n.accountTitle),
      subtitle: Text(context.l10n.accountSubtitle),
      child: Column(crossAxisAlignment: .stretch, children: [
        AppTextField(label: context.l10n.displayNameLabel, hint: context.l10n.visibleToTeamHint, textInputAction: .next),
        SizedBox(height: sp.lg),
        AppTextField(label: context.l10n.emailLabel, keyboardType: .emailAddress, textInputAction: .done),
        SizedBox(height: sp.xl),
        Row(mainAxisAlignment: .end, children: [
          AppButton(variant: .text, label: context.l10n.resetProfile, onPressed: () => showAppSheet(context, builder: (_) => const ResetProfileSheet())),
          SizedBox(width: sp.sm),
          AppButton(label: context.l10n.saveChanges, loading: saving, onPressed: onSave), // variant .filled is the default
        ]),
      ]),
    );
  }
}
```

`AppCard` paints `style.surface1` + `style.cardRadius` + `style.shadow1` + the hairline and stays opaque in every
pack. `AppSheet` uses `surfaceOverlay` + `sheetRadius`; when `style.isGlass` the sheet (and `AppDialog`, the nav
shell) wraps itself in `ClipRRect` → `BackdropFilter.grouped(sigma: style.blurSigma)`. That branching lives in the
catalog ([standards/component-system.md](standards/component-system.md)), driven by slot VALUES, never by a pack name.

## enterprise-clean (default for the enterprise profile)

```dart
// lib/core/theme/style_pack.dart
AppStyle stylePack(ColorScheme s) {
  final dark = s.brightness == .dark;
  final shadow = s.shadow.withValues(alpha: dark ? 0.35 : 0.08);
  return AppStyle(
    surface1: s.surfaceContainerLowest, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer, surfaceOverlay: s.surfaceContainerHigh,
    blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant,
    radiusSm: 6, radiusMd: 8, radiusLg: 12, radiusXl: 16,
    shadow1: [BoxShadow(color: shadow, blurRadius: 2, offset: const Offset(0, 1))],
    shadow2: [BoxShadow(color: shadow, blurRadius: 8, offset: const Offset(0, 2))],
    shadow3: [BoxShadow(color: shadow, blurRadius: 24, offset: const Offset(0, 8))],
    displayFont: 'InterTight', bodyFont: 'Inter', monoFont: 'JetBrainsMono',
    motionMultiplier: 1.0,
  );
}
```

## glassmorphism

```dart
// lib/core/theme/style_pack.dart — glass lives ONLY in surfaceOverlay (sheets, dialogs, shell); body cards stay opaque.
// Per-screen BackdropFilter cap and the high-contrast / reduced-motion fallback: pack spec (standards/design-language.md).
AppStyle stylePack(ColorScheme s) {
  final dark = s.brightness == .dark;
  final shadow = s.shadow.withValues(alpha: dark ? 0.45 : 0.10);
  return AppStyle(
    surface1: s.surfaceContainerLow, surface2: s.surfaceContainer, surface3: s.surfaceContainerHigh,
    surfaceOverlay: s.surface.withValues(alpha: dark ? 0.65 : 0.55), // text-safe floors of the pack's alpha band
    blurSigma: 16, borderWidth: 1, borderColor: Colors.white.withValues(alpha: dark ? 0.14 : 0.35), // the 1 dp light edge
    radiusSm: 10, radiusMd: 14, radiusLg: 20, radiusXl: 28,
    shadow1: [BoxShadow(color: shadow, blurRadius: 12, offset: const Offset(0, 4))],
    shadow2: [BoxShadow(color: shadow, blurRadius: 24, offset: const Offset(0, 8))],
    shadow3: [BoxShadow(color: shadow, blurRadius: 48, offset: const Offset(0, 16))],
    displayFont: 'Sora', bodyFont: 'Inter', monoFont: 'JetBrainsMono',
    motionMultiplier: 1.15,
    extras: {'sp.backdropAsset': 'assets/textures/glass_backdrop.webp', 'sp.glassHighlightAlpha': dark ? 0.08 : 0.45}, // namespaced; read with defaults
  );
}
```

## neubrutalism

```dart
// lib/core/theme/style_pack.dart — hard offset shadows (blurRadius 0), 2 dp frames, 4 dp radius ceiling (pack spec).
AppStyle stylePack(ColorScheme s) {
  final ink = s.onSurface;
  return AppStyle(
    surface1: s.surfaceContainerLowest, surface2: s.tertiaryContainer, surface3: s.secondaryContainer, surfaceOverlay: s.surfaceContainerLowest,
    blurSigma: 0, borderWidth: 2, borderColor: ink,
    radiusSm: 0, radiusMd: 2, radiusLg: 4, radiusXl: 4,
    shadow1: [BoxShadow(color: ink, offset: const Offset(2, 2))],
    shadow2: [BoxShadow(color: ink, offset: const Offset(4, 4))],
    shadow3: [BoxShadow(color: ink, offset: const Offset(6, 6))],
    displayFont: 'ArchivoBlack', bodyFont: 'SpaceGrotesk', monoFont: 'SpaceMono',
    motionMultiplier: 0.6,
  );
}
```

## dark-aurora (dark-first — the light scheme is the fallback ramp)

```dart
// lib/core/theme/style_pack.dart — dark recipe; the aurora mesh is a cached asset in extras, never a live blur (pack spec).
AppStyle stylePack(ColorScheme s) {
  final ring = BoxShadow(color: s.outline.withValues(alpha: 0.5), spreadRadius: 1); // overlay separation ring
  final glow = BoxShadow(color: s.primary.withValues(alpha: 0.30), blurRadius: 32);
  return AppStyle(
    surface1: s.surfaceContainerLowest, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer, // raised = lighter
    surfaceOverlay: s.surfaceContainerHigh, // opaque: no blur in this pack, so no translucency under text
    blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant.withValues(alpha: 0.6),
    radiusSm: 8, radiusMd: 12, radiusLg: 16, radiusXl: 24,
    shadow1: const [], shadow2: const [], // elevation is lightness, not shadow
    shadow3: [ring, glow], // ring + glow — top tier only
    textureAsset: 'assets/textures/grain_128.webp', // tiled grain at 3 % — the ONLY use of textureAsset
    displayFont: 'SpaceGrotesk', bodyFont: 'Inter', monoFont: 'IBMPlexMono',
    motionMultiplier: 1.0,
    extras: const {'sp.auroraAsset': 'assets/textures/aurora_mesh.webp', 'sp.auroraAlpha': 0.40, 'sp.glowAlpha': 0.30}, // AppScaffold paints the mesh
  );
}
```

## What actually changed

| Surface | enterprise-clean | glassmorphism | neubrutalism | dark-aurora |
|---|---|---|---|---|
| Card face | tonal lowest tier, 1 dp hairline | opaque body card; glass sheet 55 % / 65 % + σ 16 | flat white, 2 dp ink frame | deep tonal tier, 3 % grain, aurora mesh (`sp.auroraAsset`) behind the shell |
| Shadow | soft 2–24 blur | large diffuse 12–48 | hard offset, zero blur | none on tiers 1–2; ring + glow on the top tier only |
| Radius md | 8 | 14 | 2 | 12 |
| Motion feel | 1.0 | 1.15 — floatier | 0.6 — snap | 1.0 — ambient texture instead |
| Faces | InterTight / Inter / JetBrainsMono | Sora / Inter / JetBrainsMono | ArchivoBlack / SpaceGrotesk / SpaceMono | SpaceGrotesk / Inter / IBMPlexMono |

Zero lines of widget code changed. `AppTokens` (spacing, semantic colors, tap target) and the `ColorScheme`
roles are identical across all four; a pack that wants a different mood changes the `dynamicSchemeVariant`
in its spec, not the roles' names. Every pack also defines a quiet variant for data-dense surfaces (forms
≥ 6 fields, tables, settings) in `standards/design-language.md`, consumed the same way.

## Verifying the swap in CI

```dart
// test/core/theme/style_pack_swap_test.dart — the same golden composition under each candidate pack
testWidgets('AccountCard renders under every pack without widget changes', (tester) async {
  final scheme = ColorScheme.fromSeed(seedColor: AppTheme.seed);
  const packs = <(String, AppStyle Function(ColorScheme))>[ // test-only copies of each pack's stylePack
    ('enterprise_clean', enterpriseCleanPack), ('glass', glassPack), ('brutal', brutalPack), ('aurora', auroraPack),
  ];
  for (final (name, build) in packs) {
    final theme = AppTheme.build(brightness: .light).copyWith(extensions: [AppTokens.of(scheme), build(scheme)]);
    await tester.pumpWidget(MaterialApp(theme: theme, home: AccountCard(onSave: () {}, onReset: () {}, saving: false)));
    await expectLater(find.byType(AccountCard), matchesGoldenFile('goldens/account_card_$name.png'));
  }
});
```

## Why this reads human-designed

- Personality lives in `AppStyle`; craft lives in widgets ([standards/design-craft.md](standards/design-craft.md)) —
  the separation is what lets each pack commit fully. Neubrutalism kills radius, blur AND softness together;
  glass slows motion as it softens surfaces.
- The `extras` map (`sp.*` keys, read with defaults) gives packs signature details without ever leaking a
  style name into widget code.
- Because every slot is a `ThemeExtension` field with `lerp`, switching packs at runtime (design review
  builds) tweens instead of snapping.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-language.md](standards/design-language.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [examples/theme-and-tokens.md](examples/theme-and-tokens.md)
