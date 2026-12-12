# Localization

Player-facing text and locale-dependent assets: the Unity Localization package, locales, String and Asset
Tables, keys, Smart Strings, fonts and fallbacks, culture-safe code and localization tests. Screen layout
and binding belong to [standards/ui.md](standards/ui.md); text size and contrast floors to
[standards/accessibility.md](standards/accessibility.md).

## 1. Package and versions

| Item | 6000.3 LTS (template default) | Later line |
|---|---|---|
| `com.unity.localization` | 1.5.13 (2026-09-03), the released line of 6000.0, 6000.3 and 6000.6 | 2.0.0 (changelog 2026-08-27): requires Addressables ≥ 4.0.1, "the version the Editor provides"; not on the package registry on 2026-09-28 |
| Smart Strings API | `UnityEngine.Localization.SmartFormat` | `Unity.SmartStrings` (the vendored SmartFormat namespace is obsolete) |
| Table loading | Addressables (package dependency) | Addressables ≥ 4.0.1 |
| UI Toolkit text | Advanced Text Generator (ATG) opt-in | ATG default from 6.5 |
| TextMeshPro | inside `com.unity.ugui` (merged in 2.0.0, 2023-03-08) | same |

- Pin `1.5.13` exactly. Moving to 2.0 is a planned migration with the editor line that provides it
  (Smart String namespaces, Addressables floor) — never a patch bump.
<!-- IF:unity.addressables -->
- The package creates its own Addressables groups for locales and tables; the group and label rules of
  [standards/addressables-and-content.md](standards/addressables-and-content.md) apply to them.
<!-- /IF -->

## 2. Locales and startup

- PROJECT_MAP.md records the shipped locales and the source locale (the language text is authored in);
  every other locale falls back to the source locale through `Locale` fallback metadata.
- Locale selectors, in order: Command Line → Player Pref → System Locale → Specific Locale (the source
  locale). The in-game language option writes the Player Pref selector's key, one of the device
  preferences [standards/save-system.md](standards/save-system.md) allows in `PlayerPrefs`.
- Boot awaits `LocalizationSettings.InitializationOperation` before the first localized screen.
  `WaitForCompletion()` on any localization handle is forbidden: it blocks the main thread and is not
  supported on the Web platform.
- Tables used by the first screen and the HUD are flagged Preload; others load through `LocalizedString`
  asynchronously. Synchronous `GetLocalizedString(...)` is allowed only for preloaded tables.
- A runtime locale change refreshes text through `LocalizedString.StringChanged` or
  `LocalizeStringEvent`; code never caches a translated string across
  `LocalizationSettings.SelectedLocaleChanged`.

## 3. Tables and keys

| Table collection | Holds | Key example |
|---|---|---|
| `UI` | menus, HUD, settings, prompts | `menu.settings.title` |
| `Dialog` | spoken lines, subtitles, barks | `npc.guard.greeting_01` |
| `Items` | Def names and descriptions | `item.iron_sword.name` |
| `LocalizedAssets` (Asset Table) | per-locale sprites, audio, voice-over | `logo.main` |

HARD RULE: no player-facing literal string in code, prefabs, scenes or ScriptableObjects — visible text
comes from a String Table entry through `LocalizedString` (uGUI: `LocalizeStringEvent`; UI Toolkit: a
`LocalizedString` bound to the element or exposed by the ViewModel); development-only debug overlays are
exempt.

- Keys are English, lowercase and dot-separated, matching `^[a-z0-9_]+(\.[a-z0-9_]+){1,4}$`
  (`<area>.<element>[.<detail>]`).
- A key is an identity: it never changes after its first translation. A new meaning gets a new key and
  the old one is deleted, so translators see the change.
- Def text keys embed the Def's stable `id` (`item.<id>.name`); Defs hold `LocalizedString` fields
  ([standards/scriptable-object-data.md](standards/scriptable-object-data.md)).
- Entries shown in fixed-width UI (buttons, tabs, HUD labels) carry `Comment` metadata with the context
  and the character limit.
- Locale-specific assets (text in images, voice-over) come from Asset Tables (`LocalizedSprite`,
  `LocalizedAudioClip`, `LocalizedTexture`); code never branches on a locale code.

## 4. Smart Strings and formatting

HARD RULE: a player-facing sentence is one table entry with its values as Smart String arguments —
concatenating fragments (word order and grammar differ between languages) and `count == 1 ?` plural
branches are forbidden.

- Plurals use the plural formatter (`{0:plural:{} coin|{} coins}`), which applies each locale's plural
  rules.
- Numbers, dates and currency are formatted by Smart String arguments with the selected locale
  (`{0:N0}`, `{0:d}`) — never by `ToString()` on the thread's current culture.
- Only entries with arguments are marked Smart (`IsSmart`); plain entries stay literal, so a `{` in them
  is safe.
- Player-supplied text (names, chat) is passed as an argument, never used as a format string.

## 5. Fonts and text rendering

| UI system | Font assets | Fallback chain |
|---|---|---|
| uGUI + TextMeshPro | static atlas pre-baked with every character of every shipped locale for fixed UI text; dynamic atlas for player-entered text | primary font asset → fallback font assets per script (Latin Extended, Cyrillic, CJK) |
| UI Toolkit | ATG enabled project-wide on 6000.3 whenever this doc applies; dynamic font assets only (ATG does not support static ones) | one UI Toolkit Text Settings asset per `PanelSettings`; local fallback lists take precedence over the global list |

- Fonts cover every character of every shipped locale (XAG 101): an Editor test collects the characters
  of all String Tables per locale and fails on a glyph missing from the font chain (TMP:
  `TMP_FontAsset.HasCharacters(text, out missing)`).
- Casing and accented letters are covered explicitly — for example Turkish `ç ğ ı İ ö ş ü`, German `ß`,
  Polish `ł`. All-caps text is authored in the table per locale; render-time case transforms (TMP
  `UpperCase`, `SmallCaps`) are not used on localized text, because they apply one casing rule to every
  language.
- RTL and complex-shaping scripts (Arabic, Hebrew, Thai, Indic) render only through UI Toolkit with ATG
  (HarfBuzz and ICU shaping); TextMeshPro has no complex-script shaping. The screen decision is recorded
  in [standards/ui.md](standards/ui.md).

## 6. Culture-safe code

Under `tr-TR`, `"i".ToUpper()` returns `"İ"` (U+0130) and `"I".ToLower()` returns `"ı"` (U+0131);
under `de-DE` and `tr-TR`, `1.5f.ToString()` returns `"1,5"`. The current culture can follow the
player's OS.

HARD RULE: machine-read strings — ids, keys, file names, save data, network payloads, command-line
arguments — never pass through culture-sensitive APIs: use `ToUpperInvariant()`/`ToLowerInvariant()`,
`StringComparison.Ordinal`/`OrdinalIgnoreCase`, and `CultureInfo.InvariantCulture` for every `Parse`,
`TryParse`, `ToString` and `string.Format` of such values.

- Display text is the opposite case: it uses the selected locale through Smart Strings (§4); one string
  never serves both purposes.
- `string.StartsWith`, `EndsWith`, `IndexOf(string)` and `string.Compare` are culture-sensitive by
  default — always pass a `StringComparison`.
- Where the .NET analyzers are loaded, rules CA1304, CA1305, CA1309, CA1310 and CA1311 are errors
  (analyzer setup: [standards/csharp-style.md](standards/csharp-style.md)).

## 7. Translation workflow and tests

- Translations move through XLIFF or CSV export and import (the Google Sheets extension is optional);
  the String Table assets in git are the source of truth, and each translation round lands as one
  import PR.
- Pseudo-localization: a Pseudo-Locale with Expander (≥ 30 % growth, kit heuristic), Accenter and
  Encapsulator. UI tests render every screen in it and fail on overflow or truncation (TMP
  `isTextOverflowing`); text shown without the Encapsulator brackets is a hard-coded string.
- Coverage test (Editor, per PR): fails when a shipped locale has an empty entry, or when an entry's
  `{…}` argument count differs from the source locale's.
- Each release candidate: every screen reviewed in every shipped locale and in the pseudo-locale;
  release builds show the fallback locale for a missing entry — never a key or an empty label.

## Anti-patterns

- `.text = "`, `.SetText("` or `new Label("` with a literal — a `LocalizedString`.
- `+ " " +` building a sentence; `count == 1 ?` plural branches — one Smart String entry.
- `.ToUpper()`, `.ToLower()`, `string.Compare(a, b)`, `float.Parse(s)` without a culture or comparison —
  invariant culture and ordinal comparison.
- `WaitForCompletion()` on localization handles; synchronous `GetLocalizedString` on a table that is not
  preloaded — `LocalizedString` bindings or await.
- `if (… .Identifier.Code == "de")` — Asset Tables or Smart String arguments.
- `string.Format(playerName, …)` or a player name inside the format — pass it as an argument.
- `"com.unity.textmeshpro"` in the manifest — TMP ships in `com.unity.ugui` ([standards/ui.md](standards/ui.md)).
- A static TMP font asset for player-entered text; a font chain missing a shipped locale's glyphs —
  dynamic atlas, coverage test.
- TMP `FontStyles.UpperCase` on localized text — casing authored in the table.

## Sources

- [Localization 1.5 changelog](https://docs.unity3d.com/Packages/com.unity.localization@1.5/changelog/CHANGELOG.html) · [Localization 2.0 changelog and manual](https://docs.unity3d.com/Packages/com.unity.localization@2.0/changelog/CHANGELOG.html)
- [Unity 6000.3 released packages](https://docs.unity3d.com/6000.3/Documentation/Manual/pack-safe.html) · [What's new in Unity 6.3](https://docs.unity3d.com/6000.3/Documentation/Manual/WhatsNewUnity63.html)
- [Enable and use the Advanced Text Generator](https://docs.unity3d.com/6000.3/Documentation/Manual/ui-systems/enable-and-use-atg.html) · [Panel Settings properties](https://docs.unity3d.com/6000.3/Documentation/Manual/UIE-Runtime-Panel-Settings.html)
- [uGUI 2.7 changelog (TextMeshPro merged in 2.0.0)](https://docs.unity3d.com/Packages/com.unity.ugui@2.7/changelog/CHANGELOG.html) · [Xbox Accessibility Guidelines (XAG 101)](https://learn.microsoft.com/en-us/gaming/accessibility/guidelines)

See also: [standards/ui.md](standards/ui.md) · [standards/accessibility.md](standards/accessibility.md) ·
[standards/scriptable-object-data.md](standards/scriptable-object-data.md) ·
[standards/save-system.md](standards/save-system.md) ·
[architecture/folder-structure.md](architecture/folder-structure.md) ·
[standards/csharp-style.md](standards/csharp-style.md)
