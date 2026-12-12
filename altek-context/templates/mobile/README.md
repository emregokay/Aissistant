# Mobile template (kit documentation — never emitted)

Template tree the orchestrator uses to generate a project-specific `ai-context/` rulebook for a **Flutter**
repository targeting iOS and Android: a store-facing **consumer** app or a B2B / field / internal
**enterprise** app. This README documents the kit; it is never copied into a generated repo.

## Baseline stack (pins verified 2026-10-06)

- **Platform:** Flutter 3.47.6 stable (2026-10-01; 3.47.0 2026-08-12) pinned via `.fvmrc`, Dart 3.13.5 (2026-10)
  (2026-10-01), `material_ui` 1.5.0 + `cupertino_ui` 1.1.1 (2026-09; `package:flutter/material.dart` deprecation
  expected Nov 2026, unverified), Impeller everywhere. Android minSdk 24 · target/compileSdk 36 · AGP 9.1.0 ·
  Gradle 9.3.1 · Kotlin 2.4.0 (2026-08); iOS 15.0 floor, Xcode 26, SwiftPM, UIScene lifecycle, `PrivacyInfo.xcprivacy`.
- **Architecture:** feature-first MVVM per the official Flutter architecture guide; state + DI
  `bloc` (flutter_bloc 9.1.1, 2025-05 + get_it 9.3.0, 2026-09 + injectable 3.0.0, 2026-05; default, the house style)
  or `riverpod` (flutter_riverpod 3.4.3, 2026-09; only when asked); go_router 18.0.2 + go_router_builder 4.5.0 (2026-09) typed routes; dio 5.11.1 (2026-09)
  behind one `ApiClient`; freezed 4.0.2 + json_serializable 6.14.1 (2026-09/08); sealed `Failure` + `Result<T>`.
- **Data:** drift 2.35.1 (2026-10) default local DB, shared_preferences 2.5.6 (2026-10),
  flutter_secure_storage 11.2.0 (2026-09), cached_network_image 4.0, stale-while-revalidate caching, cursor
  pagination, optional offline-first outbox + sync (enterprise).
- **UI:** `ThemeData` as the only token source (`ColorScheme.fromSeed`, `ThemeExtension<AppTokens>`,
  `ThemeExtension<AppStyle>` as the style-pack slot set), the `App*` widget catalog, M3 window-size classes,
  `Durations`/`Easing` motion tokens, gen-l10n, WCAG 2.2 AA gates (`meetsGuideline` in every screen test).
- **Quality & ops:** very_good_analysis 11.0.0 (2026-09) + strict analyzer modes, mocktail 1.0.5, alchemist
  0.14.0, patrol 4.10.0 (2026-09), coverage gate ≥ 80 % data/domain/core; sentry_flutter 9.30.1 (2026-09)
  default crash reporter (firebase_crashlytics 5.4.0, 2026-09 alternative); GitHub Actions default CI; fastlane + match;
  flavors dev/staging/prod via `--dart-define-from-file`; OWASP MASVS v2.1.0 (2025-01) control map; optional Shorebird.

## What the tree covers

- `core/` (every repo): architecture, project structure, startup, state management, DI, navigation and deep
  links; networking, models, repositories and caching, local storage, session and auth, realtime, errors,
  request pacing (refresh throttle, toggle settle, paging back-off, polling only while active);
  design tokens, design craft, component system, screen anatomy, async-state UI, forms, motion and haptics,
  responsive and adaptive layout, accessibility, i18n, images, feedback; performance, security and privacy,
  logging, coding style, platform integration, push, analytics, lifecycle; flavors, CI/CD and release, store
  compliance, platform config; agent rules, feature checklist, testing, dev workflow, pitfalls.
- `profiles/consumer/`: onboarding and first run, growth and engagement, monetization (IAP / ads),
  store presence and ASO, consumer UX conventions; onboarding-flow example.
- `profiles/enterprise/`: enterprise auth and SSO, MDM and managed config, offline-first sync, data capture at
  scale, role-based UI, kiosk and device modes, enterprise UX conventions; offline-sync-queue example.
- `design-styles/`: [design-styles/_catalog.md](design-styles/_catalog.md) (selection questionnaire, suitability
  matrix, pack mechanics) and twelve packs — `enterprise-clean` (enterprise default), `material-you` (consumer
  default), `material-expressive`, `cupertino-native`, `minimalism`, `dark-aurora`, `glassmorphism`,
  `liquid-glass`, `bento-modernism`, `editorial-big-type`, `neubrutalism`, `claymorphism`. A pack fills ONLY the
  `AppStyle` slot set; swapping packs is a token diff with zero widget changes.
- `examples/`: feature end to end, bootstrap and router, API client, theme and tokens, list screen with
  pagination, form screen, testing recipes, style-pack swap, push and deep-link routing.

## Mechanics

- **Assembly:** core + ONE profile (`mobile.profile`, interview M0) + ONE design style (M3), flattened to
  `ai-context/<dir>/x.md`; on a path collision the profile file wins; the chosen `design-styles/<pack>.md` is
  instantiated as `standards/design-language.md` ([../../ORCHESTRATOR.md](../../ORCHESTRATOR.md) §Mobile
  interview and §Assembly › Mobile). [MANIFEST.md](MANIFEST.md) is the single source of file mapping and
  conditions; [INDEX.md](INDEX.md) and [PROJECT_MAP.md](PROJECT_MAP.md) are the generated-INDEX and fill-in
  map templates.
- **Conditions:** file-level in MANIFEST (`auth.enabled`, `modules.realtime`, `mobile.push`,
  `mobile.analytics`, `mobile.mdm`, `mobile.kiosk`, `mobile.offline=offline-first`,
  `mobile.deep_links or mobile.push`); block-level `<!-- IF:key --> … <!-- /IF -->` for the state library,
  backend kind, local DB, crash reporter, CI provider, code push, tablet, background, native code, device
  capabilities, profile-specific links and `auth.*`. Keys: [../../DISCOVERY.md](../../DISCOVERY.md) (Mobile
  keys); tokens: [../../PLACEHOLDERS.md](../../PLACEHOLDERS.md) (`{{PACKAGE_NAME}}`, `{{APP_ID}}`,
  `{{MOBILE_PROFILE}}`, `{{STATE_MGMT}}`, `{{FLUTTER_VERSION}}`, `{{MIN_IOS}}`, `{{MIN_ANDROID_SDK}}`…).
- **Links:** every link in a template doc is written relative to the generated `ai-context/` root; the
  generator rewrites it file-relative at emission. A link to a conditional doc sits inside its IF block.
- **Versions:** every version fact carries its date or `(unverified)`; the pins above are the kit's locked
  stack and PROJECT_MAP tells the generator to re-pin from `pubspec.lock`.

## Examples policy

Examples are copyable reference implementations, never a second home for rules: every value in them is owned by
a standards doc, agents copy a block and rename (`{{PACKAGE_NAME}}`, `{{RESOURCE}}`, route and provider names)
instead of re-designing it, and a generic example is replaced by one derived from real code once the repo has a
mature feature ([examples/README.md](examples/README.md)). Examples stay ≤ 320 lines; when an example and a
standard disagree, the standard wins and the example is the defect.

## Template-only files

`README.md` (this file), [MANIFEST.md](MANIFEST.md) and [design-styles/_catalog.md](design-styles/_catalog.md)
never reach a generated repo; the eleven non-chosen `design-styles/*.md` packs are not emitted either.
