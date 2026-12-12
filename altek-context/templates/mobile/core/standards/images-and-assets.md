# Images and Assets

Decoded bitmaps are the largest memory consumer in a Flutter app: a 4K photo decoded at source size costs
~30 MB, the same photo decoded to a 384 px slot ~330 KB. This doc fixes how images are loaded, sized, cached
and bundled so feeds never OOM on 2–3 GB Android devices and Hero transitions never flash.

## `AppImage` — the only network image widget

`lib/core/widgets/app_image.dart` wraps `CachedNetworkImage` (cached_network_image 4.0, 2026; flutter_cache_manager
3.4, 2026) and is the catalog's Image row ([standards/component-system.md](standards/component-system.md)).

```dart
// lib/core/widgets/app_image.dart — contract
class AppImage extends StatelessWidget {
  const AppImage({super.key, required this.url, this.width, this.height, this.fit = BoxFit.cover,
      this.radius, this.heroTag, this.fallback = AppImageFallback.generic, this.semanticLabel,
      this.fullResolution = false});

  /// Decode width in device pixels for a slot [logicalWidth] dp wide. BOTH Hero ends call this.
  static int decodeWidthFor(BuildContext context, double logicalWidth) =>
      (logicalWidth * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(1, 2048);

  @override
  Widget build(BuildContext context) {
    final slot = width ?? MediaQuery.sizeOf(context).width;
    return CachedNetworkImage(
      imageUrl: url,
      cacheManager: AppImageCache.manager,
      memCacheWidth: fullResolution ? null : decodeWidthFor(context, slot),
      fit: fit, width: width, height: height,
      fadeInDuration: AppMotion.enter(context),                 // `enter` token (300 ms), zero when animations are disabled
      placeholder: (_, __) => AppSkeleton.box(width: width, height: height),
      errorWidget: (_, __, ___) => fallback.build(context),
      imageBuilder: heroTag == null ? null : (_, provider) => Hero(tag: heroTag!, child: Image(image: provider, fit: fit)),
    );
  }
}
```

| Prop | Rule |
|---|---|
| `url` | https only; a non-https URL renders `fallback` and logs once ([standards/security-and-privacy.md](standards/security-and-privacy.md)) |
| `width` / `height` | the layout slot in dp; at least one is known for list items (`itemExtent` lists always know both) |
| `fullResolution` | opt-out for the zoom viewer only; still clamped to 2048 px by `decodeWidthFor(…, 2048)` |
| `semanticLabel` | an ARB key ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)) or `excludeFromSemantics: true` for decorative images |
| `heroTag` | unique per screen (`'order-cover-${order.id}'`); duplicate ids in one list are deduped before building |

HARD RULE: `Image.network(`, `NetworkImage(`, `CachedNetworkImage(` and `CachedNetworkImageProvider(` appear only in `lib/core/widgets/app_image.dart`; features render remote images through `AppImage`.

## Decode at display size

- Every decoded image is ≤ 2× its on-screen pixel size. `AppImage` enforces this via `memCacheWidth`
  (`ResizeImage` under the hood); `Image.asset`/`Image.file`/`Image.memory` call sites pass `cacheWidth` or
  `cacheHeight` (one dimension, aspect ratio preserved) computed with `AppImage.decodeWidthFor`.
- Hero bitmap reuse: the list card and the detail cover request the SAME decode width — the `ResizeImage` key
  (`provider + width`) is then a cache hit and the detail paints the card's bitmap during the flight. Different
  widths re-decode and show a placeholder mid-Hero. Share one `coverWidth(context)` helper on both ends.
HARD RULE: both ends of a `Hero` image (list card and detail) obtain their decode width from the same `AppImage.decodeWidthFor(context, <shared helper>)` call; a `heroTag` whose two ends resolve different `memCacheWidth` values fails review.

- `gaplessPlayback: true` whenever a provider can change under a mounted widget (avatar refresh, pagination
  re-key); fade-in uses `fadeInDuration` / `FadeInImage`, never an `Opacity` wrapper.
- Uploads are downscaled before leaving the device (`image_picker` 1.2.3, 2026: `maxWidth: 1920`,
  `imageQuality: 80`) — [standards/platform-integration.md](standards/platform-integration.md).

HARD RULE: no `Image.asset(`, `Image.file(` or `Image.memory(` without `cacheWidth:` or `cacheHeight:` outside `lib/core/widgets/`; CI gate: `grep -rnEz "Image\.(asset|file|memory)\([^;]*\)" lib/features | grep -v cache` returns 0 matches.

## Memory budget

| Setting | Value | Where |
|---|---|---|
| `imageCache.maximumSizeBytes` | 60 MB default; 50 MB when total RAM ≤ 3 GB (`device_info_plus` 13.3.0, 2026) | `AppImageCache.configure()` called from `bootstrap()` ([architecture/app-startup.md](architecture/app-startup.md)) |
| `imageCache.maximumSize` | 500 entries (framework default 1000) | same |
| Memory pressure | `didHaveMemoryPressure` → `imageCache..clear()..clearLiveImages()` | `AppLifecycle` observer ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) |
| Disk cache | `CacheManager(Config('{{PACKAGE_NAME}}_images', stalePeriod: Duration(days: 7), maxNrOfCacheObjects: 500))` honouring `Cache-Control` / `ETag` | `AppImageCache.manager` |
<!-- IF:auth.enabled -->
| User media on logout | `AppImageCache.manager.emptyCache()` is on the logout cleanup list | [standards/session-and-auth.md](standards/session-and-auth.md) |
<!-- /IF -->

Live images (with an active listener) are never evicted by the byte limit, so the budget bounds only idle
entries; a feed of 10 full-size photos without resizing is ~300 MB regardless of the cap. The frame and
memory budgets themselves are owned by [standards/performance-budgets.md](standards/performance-budgets.md).

## Placeholders and fallbacks

- Loading state is `AppSkeleton.box` in the exact slot (no layout shift,
  [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md)); error state is a
  branded `AppImageFallback` (`generic`, `avatar`, `cover`), never an empty `SizedBox`.
- Fallback assets stay resident: all call sites share ONE `ResizeImage(AssetImage(...), width: 600)` provider
  per fallback, and `AppImageFallback.keepResident()` (called once in `bootstrap()`) attaches a permanent
  `ImageStreamListener`. Full-width covers churn the LRU cache; `precacheImage` or a `keepAlive()` handle alone
  does not survive it, and a Hero may build the fallback up to 4× per tap.

```dart
// lib/core/widgets/app_image_fallback.dart
enum AppImageFallback {
  generic(AppAssets.fallbackGeneric), avatar(AppAssets.fallbackAvatar), cover(AppAssets.fallbackCover);
  const AppImageFallback(this.asset);
  final String asset;
  static final _providers = {for (final f in values) f: ResizeImage(AssetImage(f.asset), width: 600)};
  static final _listeners = <ImageStream>[];
  static void keepResident() {
    for (final p in _providers.values) {
      _listeners.add(p.resolve(ImageConfiguration.empty)..addListener(ImageStreamListener((_, __) {})));
    }
  }
  Widget build(BuildContext context) => Image(image: _providers[this]!, fit: BoxFit.cover, gaplessPlayback: true);
}
```

## Formats

| Use | Format | Rule |
|---|---|---|
| Photos, covers (bundled or served) | WebP (lossy q 80–85) | engine-native decoder; PNG only for alpha + sharp edges; JPEG only when the CDN cannot serve WebP |
| Animated | animated WebP | GIF forbidden in bundles (size); animations pause under `disableAnimations` |
| AVIF / HEIF | not without a plugin | no engine decoder; a plugin adds native binary size — request WebP from the CDN instead |
| Icons, logos, illustrations | SVG (≤ 20 KB each) | below |
| Server images | CDN resize params (`?w=`) when available | request ≤ 2× the slot in px; never download 4K for a 96 dp thumbnail |

## SVG

- `flutter_svg` (version unverified) via `SvgPicture.asset(AppAssets.logo, colorFilter: ColorFilter.mode(context.colors.onSurface, BlendMode.srcIn))`;
  monochrome SVGs are recolored with the theme, never shipped per color.
- Remote SVG only from the project's own CDN host allow-list; any other SVG URL renders the fallback.
- One `isSvgUrl(Uri)` helper in `app_image.dart` checks `uri.path.endsWith('.svg')` (query strings ignored);
  `AppImage` routes such URLs to `SvgPicture.network` with the same cache manager.
- Photos are never SVG; SVGs with embedded raster data or filters are rejected in review.

## Asset folders and naming

```
assets/
├── images/<domain>/<name>.webp         # snake_case, domain = feature or 'brand' | 'fallback' | 'onboarding'
│   ├── 2.0x/<name>.webp                # resolution variants, same file name
│   └── 3.0x/<name>.webp
├── icons/<name>.svg
├── textures/<name>.webp                # grain tiles (textureAsset) and pre-rendered backdrops (sp.* extras) a style pack declares
├── fonts/<Family>-<Weight>.ttf  +  fonts/LICENSE-<Family>.txt
└── shaders/<name>.frag                 # only when a style pack declares one
```

- `pubspec.yaml` lists directories (`- assets/images/brand/`), not files; the `2.0x`/`3.0x` folders are picked
  up automatically. Base (1×) images are sized for 1× dp; a cover for a 360 dp slot ships 360 / 720 / 1080 px.
- Paths are referenced only through `abstract final class AppAssets` (`lib/core/theme/app_assets.dart`) — one
  constant per asset; a string literal `'assets/…'` elsewhere fails review. A generator (flutter_gen,
  unverified) may produce the class; the rule is unchanged.
- Per-flavor icons and splash images live in native folders ([operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md)).
- Asset size budget: bundled images ≤ 4 MB total per flavor, checked by `--analyze-size` in CI
  ([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)).

## Fonts

- Faces named by `style.displayFont / bodyFont / monoFont` ([standards/design-tokens.md](standards/design-tokens.md))
  are bundled under `assets/fonts/` with `pubspec.yaml` `fonts:` entries; google_fonts 9.0.0 (2026) is allowed
  only with `GoogleFonts.config.allowRuntimeFetching = false` and the original file names, so it resolves locally.
- Ship ≤ 2 families and ≤ 4 weights total; variable fonts count as one file.
- Licenses are registered so they appear in `showLicensePage` / `AboutDialog`:

```dart
// lib/app/bootstrap.dart
LicenseRegistry.addLicense(() async* {
  yield LicenseEntryWithLineBreaks(['Inter'], await rootBundle.loadString('assets/fonts/LICENSE-Inter.txt'));
});
```

HARD RULE: the app makes zero font requests at runtime: `GoogleFonts.config.allowRuntimeFetching = false` is set in `bootstrap()` when google_fonts is present, and every bundled font family has a `LicenseRegistry.addLicense` entry.

## Icons

- One icon source: `material_symbols_icons` 4.x (date unverified), `Symbols.*`, sized through
  `IconThemeData(weight: 400, opticalSize: 24, fill: 0)` in the theme; filled state = `fill: 1`, never a second glyph.
- Static references only (`const Icon(Symbols.inventory_2)`); `SymbolsGet.get(name)` needs
  `--no-tree-shake-icons` and ships the whole font — forbidden.
- `Icons.adaptive.share / arrow_back / more` for platform-conventional glyphs; brand or product icons are SVGs
  under `assets/icons/`.

## Anti-patterns

| Violation | Greppable signal |
|---|---|
| Raw network image in a feature | `Image.network(`, `CachedNetworkImage(`, `NetworkImage(` outside `app_image.dart` |
| Unbounded decode | `Image.asset(` / `Image.file(` without `cacheWidth` / `cacheHeight` in `lib/features/` |
| Hero width mismatch | two `decodeWidthFor(` calls with different widths for one `heroTag` |
| Fade via opacity | `Opacity(` or `AnimatedOpacity(` wrapping an `Image` |
| Per-call cache manager | `CacheManager(` or `DefaultCacheManager()` outside `app_image.dart` |
| Literal asset path | `'assets/` outside `app_assets.dart` and `pubspec.yaml` |
| Runtime fonts | `GoogleFonts.` without `allowRuntimeFetching = false`; `fontFamily:` in features |
| Dynamic icon lookup | `SymbolsGet.get(`; `Icons.` beside `Symbols.` (except `Icons.adaptive.`) |
| Legacy formats | `.gif`, `.jpg` under `assets/images/`; `.png` without alpha |
| Oversized remote request | a CDN URL without `?w=` for a thumbnail slot when the CDN supports resizing |

See also: [standards/component-system.md](standards/component-system.md) · [standards/performance-budgets.md](standards/performance-budgets.md) · [standards/design-tokens.md](standards/design-tokens.md) · [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) · [architecture/app-startup.md](architecture/app-startup.md)
