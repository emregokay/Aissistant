# Accessibility

The accessibility floor every release meets: text size and contrast (Xbox Accessibility Guidelines v3.2
numbers), remappable input, subtitles, colour-vision and high-contrast modes, motion safety, the screen reader
API and the Game Accessibility Guidelines (GAG) tier the project claims. Not here: theme tokens and focus
([standards/ui.md](standards/ui.md)) and rebinding mechanics ([standards/input.md](standards/input.md)).

## 1. Tier

| GAG tier | Kit status |
|---|---|
| Basic | mandatory for every release: the items below plus §2–§8 |
| Intermediate, Advanced | claimed per project in [PROJECT_MAP.md](PROJECT_MAP.md) (default: Basic); every item of the claimed tier on the GAG full list is a ticket, shipped or waived with a reason before release |

GAG Basic items the kit enforces: remappable controls and a sensitivity option (§4), a haptics toggle (§4),
no flicker or repetitive patterns (§6), self-paced text prompts (§4), simple language (§2) and large,
well-spaced touch targets (§4).

## 2. Text

| Item | Console | PC / VR | Mobile |
|---|---|---|---|
| Minimum default text size | 26 px @1080p (52 px @4K) | 18 px @1080p (36 px @4K) | 18 px @100 DPI, scaling linearly |
| "Large" text (the 3:1 contrast row of §3) | ≥ 52 px @1080p | ≥ 36 px @1080p | ≥ 36 px @100 DPI |
| Text-size option | up to 200 % | up to 200 % | up to 200 % |

HARD RULE: no text is below its platform's floor — measured on a 1920×1080 capture of the running game, or
at 100 DPI on mobile — and every screen stays usable at 200 % text size: no clipped, truncated or
overlapping text.

- Sizes come only from the theme's type scale ([standards/ui.md](standards/ui.md)); the text-size option
  multiplies that scale in 25 % steps from 100 % to 200 %.
- Body text blocks: ≤ 80 characters per line (40 for CJK), line spacing ≥ 1.5, paragraph spacing ≥ 2× the line
  spacing, letter spacing ≥ 0.12 em, word spacing ≥ 0.16 em.
- At least one sans-serif font option. Text is never baked into textures — logos excepted.
- Tutorial and prompt text carries one instruction per prompt and defines a game term on its first use.

<!-- IF:unity.localization -->
- Every shipped locale's font chain covers its characters (XAG 101); the glyph test lives in
  [standards/localization.md](standards/localization.md).
<!-- /IF -->
<!-- IF:unity.platform.steam or unity.steam -->
- Steam Deck (1280×800): the PC floor scales to ≈ 13 px, above the Deck Verified text criterion owned by
  [platforms/steam.md](platforms/steam.md).
<!-- /IF -->

## 3. Colour and contrast

| Element against its background | Minimum contrast ratio |
|---|---|
| Standard text and essential UI elements | 4.5:1 |
| Large text (§2) and inactive text | 3:1 |
| Any text or essential element in high-contrast mode | 7:1 |

HARD RULE: every text and essential UI element meets the table in every theme variant — `ContrastTests`
(EditMode) computes the luminance contrast ratio of each text/background token pair and fails below it.

HARD RULE: no essential information is carried by colour alone or by sound alone — each colour-coded state
also has a shape, icon, pattern or label, and each essential sound has a visual cue.

- Required theme variants (token sets per [standards/ui.md](standards/ui.md)): high contrast, protanopia,
  deuteranopia and tritanopia palettes. Gameplay colour codes (team, rarity, hazard) read the same palette
  data, so one theme swap recolours both UI and gameplay markers.

## 4. Input, motor and timing

HARD RULE: every action the player performs is remappable per control scheme from the first public build, and
every screen is fully operable with the device that plays the game — no mouse-only screen on a controller
platform, no screen that needs a second device.

- Mechanics — interactive rebinding, persistence, sensitivity and invert-Y overrides:
  [standards/input.md](standards/input.md) §6.
- Every hold input offers a toggle alternative, and every rapid-repeat input a hold alternative.
- Sensitivity per axis (camera, aim, cursor); a haptics option: off, or intensity 0–100 %.
- Timed inputs (quick-time events, combo windows) offer an extended window (2×, kit heuristic) or
  auto-complete; text prompts, tutorials and dialogue advance on player input, never on a timer alone.

<!-- IF:unity.platform.mobile -->
- Touch targets are ≥ 44×44 pt on iOS and ≥ 48×48 dp on Android (platform guidelines), ≥ 8 dp apart, and
  never a gesture-only action without a button alternative.
<!-- /IF -->

## 5. Subtitles, captions and audio

HARD RULE: every line of speech has subtitles, on by default, showing the speaker's name; subtitle text
follows the §2 floors and text-size option.

- At most 2 subtitle lines show at once (kit heuristic); a subtitle background plate is on by default so the
  §3 contrast holds over any scene.
- Captions for essential non-speech sounds (an off-screen threat, an alarm) are an option; the visual cue
  of §3 exists either way.
- Separate volume for master, music, effects and voice (0–100 % each) and a mono-audio option, applied
  through `IAudioService`.

## 6. Motion and photosensitivity

HARD RULE: no effect flashes more than 3 times in any 1-second window (the WCAG 2.3.1 threshold), and no
flicker or repetitive high-contrast pattern ships (GAG Basic).

- Options: camera shake 0–100 %, flash intensity 0–100 %, motion blur on/off; first-person games add head
  bob on/off and a field-of-view slider.

## 7. Screen reader

| Platform | Native reader reached through `AssistiveSupport` |
|---|---|
| Android 8.0+ (API 26) | TalkBack |
| iOS | VoiceOver |
| macOS | VoiceOver (added in 6.3) |
| Windows | Narrator (added in 6.3) |

- On those platforms, menus, settings, pause and dialogs expose an `AccessibilityHierarchy` while a screen
  reader is active: one `AccessibilityNode` per interactive element, in visual reading order, with a role and
  a localized label (and the current value for sliders and toggles).
- The hierarchy is rebuilt when a screen opens or its element set changes; tests drive the reader state with
  the 6.3 `screenReaderStatusOverride` instead of an OS reader.

```csharp
using UnityEngine.Accessibility;

// UI assembly: every screen root implements it; the UI layer calls it when the screen opens,
// when its element set changes, and only while a screen reader is active.
public interface IAccessibleScreen
{
    void BuildNodes(AccessibilityHierarchy hierarchy); // one AccessibilityNode per interactive element
}
```

<!-- IF:unity.platform.console -->
- Console narration APIs and accessibility certification checks are under NDA — engine-side notes live in
  [platforms/console-notes.md](platforms/console-notes.md).
<!-- /IF -->

## 8. Settings and verification

| Option | Values | Default |
|---|---|---|
| Text size | 100–200 % in 25 % steps | 100 % |
| Font | project font, sans-serif | project font |
| Subtitles; speaker names; background plate | on / off each | on |
| Captions for essential sounds | on / off | off |
| Colour-vision mode | off, protanopia, deuteranopia, tritanopia | off |
| High contrast | on / off | off |
| Camera shake; flash intensity | 0–100 % | 100 % |
| Hold actions | hold / toggle, per action | hold |
| Timed inputs | standard / extended (2×) / auto-complete | standard |
| Haptics | off, 0–100 % | 100 % |
| Volume: master, music, effects, voice; mono audio | 0–100 % each; on / off | project mix; off |
| Screen reader (§7 platforms) | follow the OS / on / off | follow the OS |

- The options are reachable from the title screen and the pause menu, apply without a restart, and persist in
  `settings.device.json` ([standards/save-system.md](standards/save-system.md)). The first launch asks for
  text size and subtitles before the first cutscene or tutorial.
- Release checklist, on each platform's reference device: every screen at 200 % text size, in high contrast
  and in each colour-vision mode; a pass of every screen with the gameplay device only; a screen reader pass
  on the §7 platforms; subtitles on at first launch.

## Anti-patterns

- A text size or colour typed into a screen instead of a theme token — the theme scale and palette (ui.md).
- `color = Color.red` as the only sign of an error or danger state — add an icon, shape or label.
- A binding path such as `"<Keyboard>/space"` hard-coded outside the actions asset — rebindable action.
- Subtitles off by default, or no speaker name — on, with the name.
- Text baked into a texture (tutorial image, sign) — a localized text element over the art.
- A hold-only action, or a quick-time event with no extended or auto-complete option.
- Camera shake or full-screen flashes without the 0–100 % option.
- An `AccessibilityNode` without a role or with an unlocalized label.

## Sources

- Game Accessibility Guidelines — full list — https://gameaccessibilityguidelines.com/full-list/
- Microsoft — Xbox Accessibility Guidelines v3.2 — https://learn.microsoft.com/en-us/gaming/accessibility/guidelines
- Microsoft — XAG 101 Text display — https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/101
- Unity Script Reference — Accessibility.AssistiveSupport — https://docs.unity3d.com/6000.3/Documentation/ScriptReference/Accessibility.AssistiveSupport.html
- New in Unity 6.3 (Windows and macOS screen readers) — https://docs.unity3d.com/6000.3/Documentation/Manual/WhatsNewUnity63.html
- Steamworks — Steam Deck compatibility review — https://partner.steamgames.com/doc/steamdeck/compat

See also: [standards/ui.md](standards/ui.md) · [standards/input.md](standards/input.md) ·
[standards/save-system.md](standards/save-system.md) ·
[development/feature-checklist.md](development/feature-checklist.md) ·
[development/testing.md](development/testing.md)
