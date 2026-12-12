# Internationalization and Formatting

Every user-facing string is an ARB key compiled by `gen-l10n` into `AppLocalizations`; every date, number
and currency goes through one `AppFormat` module. This keeps copy reviewable, plural-safe and out of
widgets, and makes the primary locale `{{PRIMARY_LOCALE}}` a configuration value rather than a code path.

## Mode: `{{I18N_MODE}}` — chosen once, never mixed

| | Mode A `single-language` | Mode B `multi-language` (`i18n.multi`) |
|---|---|---|
| ARB files | ONE: `app_{{PRIMARY_LOCALE}}.arb` (also the template) | template `app_en.arb` + one `app_<locale>.arb` per shipped locale |
| `supportedLocales` | `[Locale('{{PRIMARY_LOCALE}}')]` | `AppLocalizations.supportedLocales` |
| Locale switcher | none | Settings → Language, persisted (`StorageKeys.locale`) |
| Formatting locale | constant `{{PRIMARY_LOCALE}}` | active `Localizations.localeOf(context)` |
| Why gen-l10n in Mode A | generated Dart, zero runtime JSON; ICU plurals; a Mode A → B migration adds ARB files only | — |

HARD RULE: the modes never mix — a Mode A project has exactly one ARB file and no locale switcher; a Mode B project has zero hardcoded fallbacks (`?? 'Some text'`) and every ARB file carries every key. `flutter gen-l10n` with a non-empty `untranslated-messages-file` fails CI for release locales.

## gen-l10n workflow

| Artifact | Content |
|---|---|
| `pubspec.yaml` | `flutter_localizations: sdk: flutter`, `intl: any` (resolves to the SDK-pinned intl 0.20.3, 2026-07), `flutter: generate: true` |
| `l10n.yaml` | below; explicit output, no synthetic package |
| `lib/core/l10n/arb/` | ARB sources, committed |
| `lib/core/l10n/generated/` | `app_localizations*.dart`, committed, excluded from coverage and lints ([standards/coding-style.md](standards/coding-style.md)) |
| `tool/l10n_check.sh` | runs `flutter gen-l10n`, fails on untranslated keys, unused keys and the literal grep below |

```yaml
# l10n.yaml
arb-dir: lib/core/l10n/arb
template-arb-file: app_en.arb            # Mode A: app_{{PRIMARY_LOCALE}}.arb
output-dir: lib/core/l10n/generated
output-localization-file: app_localizations.dart
output-class: AppLocalizations
synthetic-package: false
nullable-getter: false
untranslated-messages-file: build/l10n/untranslated.json
use-escaping: true
```

slang 4.19.2 (2026-09) is the only accepted alternative, as a project-wide replacement decided at project start — never beside gen-l10n.

## ARB conventions

```json
{
  "@@locale": "en",
  "ordersTitle": "Orders",
  "@ordersTitle": { "description": "App bar title of the orders list" },
  "ordersCount": "{count, plural, =0{No orders} =1{1 order} other{{count} orders}}",
  "@ordersCount": { "placeholders": { "count": { "type": "int" } } },
  "orderShippedOn": "Shipped {date}",
  "@orderShippedOn": { "placeholders": { "date": { "type": "DateTime", "format": "yMMMd" } } },
  "orderStatusLabel": "{status, select, draft{Draft} paid{Paid} shipped{Shipped} other{Unknown}}",
  "@orderStatusLabel": { "placeholders": { "status": { "type": "String" } } },
  "errorNetwork": "No connection. Check your network and try again."
}
```

| Rule | Detail |
|---|---|
| Key naming | lowerCamelCase, `<feature><Noun>` (`ordersTitle`, `profileSaveButton`); errors `error<Name>` — the template ARB seeds the 11 `Failure.messageKey` keys `errorNetwork`, `errorTimeout`, `errorSessionExpired`, `errorForbidden`, `errorNotFound`, `errorValidation`, `errorServer`, `errorConflict`, `errorTooManyRequests`, `errorStorage`, `errorUnexpected` ([standards/error-handling.md](standards/error-handling.md)); validation `validation<Rule>`; shared actions `action<Verb>` (`actionSave`, `actionCancel`, `actionRetry`) |
| Seeded shared keys | besides the `error*` keys, the template ARB seeds the keys other docs and examples call: `actionRetry`, `discardChangesTitle`, `discardChangesBody`, `discard`, `shared`, `accessChanged`, `signInToSave` — a consumer example or doc that names another shared key adds it to the template ARB in the same change |
| Metadata | every template key has `@key.description`; every placeholder has `type` (`int`, `num`, `String`, `DateTime`) and `format`/`example` where applicable |
| Plurals | `=0`, `=1`, `other` minimum in the template; locales with more categories (`few`, `many`) add them in their file |
| Enums | never rendered raw: an ICU `select` key or a `switch` on the sealed/enum type returning `l10n.*` |
| Sentences | one key = one complete sentence; never assemble a sentence from fragments (`l10n.save + ' ' + name`); the same text in ≥ 3 screens → one shared `action*` key |
| Length | the template string fits the target slot at text scale 2.0 in the longest shipped locale; verify in the golden at scale 2.0 ([standards/accessibility.md](standards/accessibility.md)) |
<!-- IF:mobile.profile=consumer -->
- Consumer onboarding and priming keys seeded in the template ARB: `onboardingStartCta`, `skip`, `next`, `notifPrimeTitle`, `notifPrimeBody`, `turnOn`, `signInToFollow` ([examples/onboarding-flow.md](examples/onboarding-flow.md)).
<!-- /IF -->

## Access in code

```dart
// lib/core/l10n/l10n.dart
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/l10n/generated/app_localizations.dart';

extension L10nX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this); // non-nullable: nullable-getter: false
}

// a widget
Text(context.l10n.ordersCount(state.items.length));
```

- `MaterialApp.router(localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: …)`
  is configured once in `lib/app/app.dart`.
- View models and repositories never hold a `BuildContext` or an `AppLocalizations`; anything they produce for
  display is a KEY (`Failure.messageKey`) resolved in the widget. Semantics labels, tooltips, `hintText`,
  `semanticLabel` on `AppImage` and `AppSnackBar` messages are ARB keys too; only log text and analytics event
  names stay literal.
- The outgoing `Accept-Language` header carries the active locale through the identity interceptor
  ([standards/networking.md](standards/networking.md)); server-localized field texts are shown verbatim only
  next to their field ([standards/forms-and-validation.md](standards/forms-and-validation.md)).

HARD RULE: no user-facing string literal in `lib/features/` or `lib/core/widgets/`. CI gate: `grep -rnE "Text\(\s*'|Text\(\s*\"|label:\s*'|hintText:\s*'|title:\s*Text\('|tooltip:\s*'|semanticLabel:\s*'" lib/features lib/core/widgets` returns 0 lines; `Text(` takes `context.l10n.*`, a formatter result or model data only.

## Formatting — `AppFormat` (`lib/core/utils/formatters.dart`)

```dart
abstract final class AppFormat {
  static String date(DateTime utc, Locale l) => DateFormat.yMMMd(l.toLanguageTag()).format(utc.toLocal());
  static String dateTime(DateTime utc, Locale l) => DateFormat.yMMMd(l.toLanguageTag()).add_Hm().format(utc.toLocal());
  static String number(num v, Locale l) => NumberFormat.decimalPattern(l.toLanguageTag()).format(v);
  static String compact(num v, Locale l) => NumberFormat.compact(locale: l.toLanguageTag()).format(v); // 1500 → 1.5K / 1,5 B
  static String money(num v, String currency, Locale l) =>
      NumberFormat.simpleCurrency(locale: l.toLanguageTag(), name: currency).format(v);
  static String percent(double ratio, Locale l) => NumberFormat.percentPattern(l.toLanguageTag()).format(ratio);
}
```

- Wire dates are UTC ([standards/models-and-serialization.md](standards/models-and-serialization.md)); `.toLocal()` happens only here. Relative time ("3 minutes ago") is a plural ARB key fed by a `Duration`.
- Currency comes from the entity (`currency: 'TRY'`), never from the locale; the locale decides symbol
  placement and separators only. File sizes and distances pair a formatter with a unit key (`unitKb`, `unitKm`).
- The `Locale` argument is `Localizations.localeOf(context)`; a widget never passes a literal locale.

HARD RULE: `DateFormat(`, `NumberFormat(`, `toStringAsFixed(`, `padLeft(2, '0')` and `'$day.$month'`-style date assembly appear only in `lib/core/utils/formatters.dart`.

## Casing and comparison — the locale-insensitive trap

Dart's `String.toUpperCase()` / `toLowerCase()` use default Unicode mappings: `'istanbul'.toUpperCase()` → `ISTANBUL` (dotless I, wrong for Turkish);
`'I'.toLowerCase()` → `i` (should be `ı`). This also breaks case-insensitive e-mail/username comparison and title-casing of names.

```dart
// lib/core/utils/extensions/string_casing.dart
extension StringCasingX on String {
  String sentenceCase(Locale l) => toBeginningOfSentenceCase(this, l.languageCode) ?? this; // intl helper
  String upper(Locale l) => switch (l.languageCode) {
        'tr' || 'az' => replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase(),
        _ => toUpperCase(),
      };
  String lower(Locale l) => switch (l.languageCode) {
        'tr' || 'az' => replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase(),
        _ => toLowerCase(),
      };
}
```

- Prefer not casing at all: ARB text is already in its final case (sentence case everywhere, [standards/design-craft.md](standards/design-craft.md)).
  Identifiers (e-mail, username, slugs, storage and analytics keys) are compared with `lower(const Locale('en'))` — ASCII rules, deterministic across devices.
- Sorting: `String.compareTo` is code-point order (`Ç` after `z`); sort server-side or with a locale-aware comparator; never sort user-visible lists with bare `compareTo`.

HARD RULE: `.toUpperCase()` and `.toLowerCase()` appear only inside `lib/core/utils/extensions/string_casing.dart`; every other call site uses `upper(locale)` / `lower(locale)` / `sentenceCase(locale)`.

<!-- IF:i18n.multi -->
## Locale negotiation and in-app override

```dart
// lib/app/app.dart
MaterialApp.router(
  locale: localeOverride,                        // null = follow device
  supportedLocales: AppLocalizations.supportedLocales,
  localeResolutionCallback: (device, supported) =>
      supported.firstWhereOrNull((l) => l == device) ??
      supported.firstWhereOrNull((l) => l.languageCode == device?.languageCode) ?? // tr_TR → tr
      const Locale('{{PRIMARY_LOCALE}}'),
);
```

- The override lives in one view model persisted under `StorageKeys.locale`
  ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)), read during `bootstrap()`
  so the first frame already renders in the chosen locale.
<!-- IF:mobile.state=riverpod -->
- `@riverpod class LocaleController extends _$LocaleController { Locale? build() => ref.read(prefsStoreProvider).localeOverride; … }`; `app.dart` watches it.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
- `LocaleCubit extends Cubit<Locale?>` provided above `MaterialApp.router`; `app.dart` rebuilds from its state.
<!-- /IF -->
- Changing the locale rebuilds `MaterialApp` with the new `locale`, invalidates locale-dependent caches and
  sends the preference to the server when a session exists; no app restart, no navigator reset. Every shipped
  locale is also declared natively (`CFBundleLocalizations`) — [operations/platform-config.md](operations/platform-config.md).

## RTL

- Layout uses directional types only: `EdgeInsetsDirectional`, `AlignmentDirectional`, `PositionedDirectional`,
  `BorderRadiusDirectional`, `TextAlign.start/end`; directional icons (chevrons, back, progress) use
  `Icons.adaptive.*` or `matchTextDirection: true`. Every catalog widget golden also runs under
  `Directionality(textDirection: TextDirection.rtl)` when any shipped locale is RTL ([development/testing.md](development/testing.md)).

HARD RULE: when a shipped locale is RTL, `EdgeInsets.only(left:`, `EdgeInsets.only(right:`, `Alignment.centerLeft`, `Alignment.centerRight`, `TextAlign.left`, `TextAlign.right` appear nowhere under `lib/features/` or `lib/core/widgets/`.
<!-- /IF -->

## Anti-patterns

| Violation | Greppable signal |
|---|---|
| Raw literal reaching the screen | `Text('`, `hintText: '`, `tooltip: '` in `lib/features/` |
| Sentence assembly | `l10n.` followed by `+ ' '`; `'${l10n.` inside another string |
| Mode mixing | second `app_*.arb` in a Mode A project; `?? '` fallback text in Mode B |
| Formatting outside the module | `DateFormat(` / `NumberFormat(` / `toStringAsFixed(` outside `formatters.dart` |
| Locale-insensitive casing | `.toUpperCase()` / `.toLowerCase()` outside `string_casing.dart` |
| View model holds UI text | `String message = '` in a view-model file; `AppLocalizations` imported outside `presentation/` |
| Runtime translation loader beside gen-l10n | `.tr(` extension calls; `assets/translations/*.json`; `Locale('en')` passed to a formatter inside a widget |

See also: [standards/error-handling.md](standards/error-handling.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/accessibility.md](standards/accessibility.md) · [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/networking.md](standards/networking.md) · [development/testing.md](development/testing.md)
