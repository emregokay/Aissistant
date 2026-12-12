# Platform Integration

Everything that crosses from Dart into the OS — permissions, plugins, platform channels, device hardware —
goes through one thin service per capability in `lib/core/platform/`, so features never import a plugin
directly. This doc owns the permission flow and `PermissionService`, the purpose-string table, the plugin
selection policy, the Pigeon-first channel policy and the device capability map.

## 1. Permission flow

`PermissionService` (`lib/core/platform/permission_service.dart`) wraps permission_handler 13.0.2 (2026)
and is the only file that imports it. Six plugin states collapse into three outcomes:

```dart
// lib/core/platform/permission_service.dart — contract
enum AppPermission { camera, photos, microphone, locationWhenInUse, notifications, bluetooth, contacts, health }

sealed class PermissionOutcome { const PermissionOutcome(); }
final class Granted extends PermissionOutcome { const Granted({this.limited = false}); final bool limited; } // granted · limited · provisional
final class Denied extends PermissionOutcome { const Denied(); }   // the user may be asked again from the same screen, never automatically
final class Blocked extends PermissionOutcome { const Blocked(); } // permanentlyDenied · restricted → Settings is the only way forward

abstract interface class PermissionService {
  Future<PermissionOutcome> status(AppPermission p);   // never prompts
  Future<PermissionOutcome> request(AppPermission p);  // exactly one OS prompt per call
  Future<bool> openSettings();                         // openAppSettings()
  Future<void> markDeclined(AppPermission p);          // "Not now" on the explainer → PrefsStore timestamp
  Future<bool> declinedWithin(AppPermission p, Duration d); // re-prime cadence (profile docs set the Duration)
}
```

| Step | Trigger | Rule |
|---|---|---|
| Check | screen `initState` or the action tap | `status()` only. Android reports `denied` for every ungranted permission; `Blocked` is knowable only after `request()` |
| Prime | outcome is not `Granted` and `StorageKeys.permissionPrimed(p)` is unset | one in-app explainer (`AppSheet` or inline card, ≤ 2 sentences naming feature + benefit) with "Allow" + "Not now"; shown before the FIRST OS prompt only |
| Request | user taps "Allow" on the explainer | `request()`; iOS prompts once per install, Android 13+ at most twice — the explainer carries the persuasion, not the OS dialog |
| `Granted(limited: true)` | iOS photos / provisional notifications | feature runs on the subset; a "Manage access" row opens Settings |
| `Denied` | user declined | feature degrades (manual entry, gallery instead of camera); the explainer may reappear only on the next explicit tap |
| `Blocked` | permanently denied / restricted | `AppEmptyState` `no-permission` variant with "Open Settings" → `openSettings()`; `status()` re-runs on `AppLifecycle.onResume` ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) |

HARD RULE: every OS permission is checked and requested through `PermissionService`; `Permission.*.request()`,
`Permission.*.status` or a plugin's own permission prompt never appears outside `lib/core/platform/`.

HARD RULE: no permission prompt fires during onboarding, splash or first launch; a prompt is triggered by the
user's tap on the feature that needs it, preceded by one explainer, and `request()` is never called in a loop.

<!-- IF:mobile.push -->
Notification permission has its own timing and provisional mode: [standards/push-notifications.md](standards/push-notifications.md).
<!-- /IF -->

## 2. Purpose strings

| Capability | iOS `Info.plist` key | Android manifest permission | Podfile macro |
|---|---|---|---|
| Camera | `NSCameraUsageDescription` | `CAMERA` | `PERMISSION_CAMERA` |
| Photos | `NSPhotoLibraryUsageDescription` (+ `NSPhotoLibraryAddUsageDescription` when saving) | `READ_MEDIA_IMAGES` (API 33+), `READ_EXTERNAL_STORAGE` ≤ 32 | `PERMISSION_PHOTOS` |
| Microphone | `NSMicrophoneUsageDescription` | `RECORD_AUDIO` | `PERMISSION_MICROPHONE` |
| Location | `NSLocationWhenInUseUsageDescription` (`…AlwaysAndWhenInUse…` only with background location) | `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION` | `PERMISSION_LOCATION` |
| Notifications | — | `POST_NOTIFICATIONS` (API 33+) | `PERMISSION_NOTIFICATIONS` |
| Biometrics | `NSFaceIDUsageDescription` | `USE_BIOMETRIC` | — (local_auth) |
| Bluetooth | `NSBluetoothAlwaysUsageDescription` | `BLUETOOTH_SCAN` (`neverForLocation`), `BLUETOOTH_CONNECT` (API 31+) | `PERMISSION_BLUETOOTH` |
| Contacts | `NSContactsUsageDescription` | `READ_CONTACTS` | `PERMISSION_CONTACTS` |
| Health | `NSHealthShareUsageDescription` (+ `NSHealthUpdateUsageDescription` when writing) + HealthKit entitlement | `android.permission.health.READ_<TYPE>` per data type (Health Connect) | — (plugin-managed) |
| Tracking (ATT) | `NSUserTrackingUsageDescription` | — | `PERMISSION_APP_TRACKING_TRANSPARENCY` — policy in [standards/security-and-privacy.md](standards/security-and-privacy.md) |

- Every string is ≥ 10 words, names the feature and the benefit ("Scan the barcode on a shipment label to
  attach it to the order") and is localized through `InfoPlist.strings` for each supported locale.
- Only used macros are `1` in the Podfile `post_install`; every other `PERMISSION_*` is `0` — unused purpose
  strings trigger App Review questions and ship dead permission code. Exact file edits are owned by
  [operations/platform-config.md](operations/platform-config.md).

## 3. Plugin selection policy

| Criterion | Threshold |
|---|---|
| Publisher | `flutter.dev`, `fluttercommunity.dev`, `firebase.google.com` or another verified publisher; otherwise an audited fork pinned to a commit |
| Freshness | ≥ 1 release in the last 12 months; resolves against Flutter 3.47.6 (2026-10) / Dart 3.13.5 (2026-10) in CI |
| Health | pub score ≥ 130/160; federated implementation for both iOS and Android |
| Footprint | ≤ 2 MB added per platform, else justified in the PR with an `--analyze-size` diff ([standards/performance-budgets.md](standards/performance-budgets.md)) |
| Privacy | ships its own `PrivacyInfo.xcprivacy` when it touches required-reason APIs; its data types land in `docs/data-inventory.md` |
| One per capability | exactly one package per row below; a replacement is a migration PR, never two side by side |
| Dead list | `isar`, `uni_links`, `firebase_dynamic_links` (shut down 2025-08-25), `flutter_jailbreak_detection` (~2023), `dartz` |

| Capability | Package | Wrapper and rule |
|---|---|---|
| Share | share_plus 13.3.1 (2026) | `AppShare.share(text, uri)`; one canonical https link per shared object, built by the same resolver as deep links |
| External URL | url_launcher 6.3.3 (2026) | `ExternalLinks.open(uri)`: scheme allowlist `https` · `mailto` · `tel`; `LaunchMode.externalApplication`; Android `<queries>` lists every scheme; on iOS a custom-scheme launch shows a system dialog whose Cancel is indistinguishable from failure — prefer the https universal link of the target app |
| Device / app info | device_info_plus 13.3.0 (2026) · package_info_plus 10.2.2 (2026) | read once in bootstrap into `AppEnv`/identity headers; raw ids never leave the device ([standards/security-and-privacy.md](standards/security-and-privacy.md)) |
| Paths | path_provider 2.1.6 (2026) | documents = user-visible data · support = app data · temporary = re-creatable caches; keys in [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) |
| Review prompt | in_app_review (version unverified) | `requestReview()` only from a success moment behind a quota gate; never from a button |
| Haptics | `HapticFeedback` via `AppHaptics` | vocabulary in [standards/motion-and-haptics.md](standards/motion-and-haptics.md) |

## 4. Platform channels

HARD RULE: app-specific native code is a Pigeon 29.0.6 (2026-10) API defined in `pigeons/<feature>.dart`; a
hand-written `MethodChannel` is allowed for ≤ 2 methods per feature, named `{{APP_ID}}/<feature>`, and never
for a stream, a struct or anything the server renders.

```dart
// pigeons/screen_security.dart — dart run pigeon --input pigeons/screen_security.dart; generated files are committed
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(PigeonOptions(
  dartOut: 'lib/core/platform/pigeon/screen_security.g.dart',
  kotlinOut: 'android/app/src/main/kotlin/com/example/app/ScreenSecurity.g.kt', // {{APP_ID}} as a path
  kotlinOptions: KotlinOptions(package: '{{APP_ID}}'),
  swiftOut: 'ios/Runner/ScreenSecurity.g.swift',
))
@HostApi()
abstract class ScreenSecurityApi {
  void setSecure(bool enabled);
}
```

- Core Pigeon host APIs: `ScreenSecurityApi` (FLAG_SECURE — [standards/security-and-privacy.md](standards/security-and-privacy.md)),
  `StartupApi.fullyDrawn()` ([operations/platform-config.md](operations/platform-config.md)), `PowerStateHostApi`
  (power-save + thermal state — [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)); one file each under `pigeons/`.
- Handlers run on the platform main thread unless the channel is created with a background `TaskQueue`; a
  handler that does I/O returns through `@async`.
- Every `PlatformException.code` a bridge can raise is an enum on the Dart side and mapped in
  `core/errors/error_mapper.dart` to a `Failure` ([standards/error-handling.md](standards/error-handling.md)); unknown codes map to `UnknownFailure`.
- Dart-side tests inject a fake `*HostApi`; the generated `.g.dart` is never hand-edited.
<!-- IF:mobile.native_code -->
- A background isolate that touches a plugin calls `BackgroundIsolateBinaryMessenger.ensureInitialized(rootIsolateToken)` first.
- `dart:ffi` + ffigen 23.0.0 (2026-10) for C libraries only; jnigen 0.15.0 (~2026-09) / jni 1.0.0 (~2026-09) only when a
  large Java/Kotlin SDK must be called directly. Pin these exactly (no caret) and upgrade them in an isolated PR —
  minor releases remove public APIs.
- `@EventChannelApi` (Swift/Kotlin generators) for native streams; the Dart side exposes a `Stream<T>` that is
  cancelled when its owner is disposed.
- Native sources live beside the generated files (`android/app/src/main/kotlin/…`, `ios/Runner/…`); one Kotlin
  and one Swift class per Pigeon API, registered in `MainActivity` / `AppDelegate`.
<!-- /IF -->

## 5. Device capability map

Each capability has one service in `lib/core/platform/`, requests its permission through `PermissionService`,
and exposes typed results — never plugin types — to repositories and view models.
<!-- IF:mobile.device.camera -->
- **Camera / photos** — image_picker 1.2.3 (2026): `pickImage(source, maxWidth: 1920, maxHeight: 1920,
  imageQuality: 80, requestFullMetadata: false)` (strips EXIF location); the `camera` plugin only for a custom
  viewfinder. Picks are copied under `getApplicationSupportDirectory()/captures/` before upload and the temp
  file is deleted. Decode and upload budgets: [standards/images-and-assets.md](standards/images-and-assets.md).
<!-- /IF -->
<!-- IF:mobile.device.location -->
- **Location** — geolocator (version unverified) behind `LocationService`: when-in-use only;
  `getLastKnownPosition()` then `getCurrentPosition(LocationAccuracy.low)` unless the feature needs ≤ 50 m;
  a fix older than 15 min is refreshed on `onResume`. Background location needs product sign-off, the
  `Always` purpose string and a store declaration ([operations/store-compliance.md](operations/store-compliance.md)).
  Coordinates are rounded to 2 decimals (~1.1 km) before any header or analytics parameter.
<!-- /IF -->
<!-- IF:mobile.device.biometrics -->
- **Biometrics** — local_auth 3.0.2 (2026): Android `FlutterFragmentActivity` + `USE_BIOMETRIC`, iOS
  `NSFaceIDUsageDescription`. The result unwraps a Keystore/Keychain-protected secret, never a bare `bool`;
  strong-class, fallback and re-prompt policy: [standards/security-and-privacy.md](standards/security-and-privacy.md).
<!-- /IF -->
<!-- IF:mobile.device.scanner -->
- **Barcode / QR** — mobile_scanner 7.4.2 (2026): `MobileScannerController(formats: [...], detectionSpeed:
  DetectionSpeed.noDuplicates)`, started on route enter and disposed on exit; first decode → `AppHaptics.success`
  + `stop()`; torch toggle visible; a manual-entry field is always present. Decoded text is untrusted input and
  is validated like a deep link before use.
<!-- /IF -->
<!-- IF:mobile.device.bluetooth -->
- **Bluetooth LE** — flutter_blue_plus (version unverified) behind `BleService`: scan windows ≤ 15 s with a
  service-UUID filter, `BLUETOOTH_SCAN` declared `neverForLocation`, connection state as a `Stream` with
  reconnect/backoff; never started from `build()`.
<!-- /IF -->
<!-- IF:mobile.device.nfc -->
- **NFC** — nfc_manager (version unverified) behind `NfcService`: one session per user tap, auto-stopped after
  60 s (iOS limit); `NFCReaderUsageDescription` + reader-session entitlement; Android `<uses-feature
  android:name="android.hardware.nfc" android:required="false"/>`; tag payloads are untrusted input.
<!-- /IF -->
<!-- IF:mobile.device.contacts -->
- **Contacts** — flutter_contacts (version unverified) behind `ContactsService`: read-only, one picked contact at a time
  (`openExternalPick()`), never a bulk read or upload; typed `ContactPick(name, phone?)`; purpose string "Pick a contact to share with — your address book never leaves the device".
<!-- /IF -->
<!-- IF:mobile.device.health -->
- **Health** — health (version unverified) behind `HealthService`: minimum data types, read windows ≤ 30 days, HealthKit +
  Health Connect declared per type; health data is MASVS L2 — never in logs, analytics or push payloads
  ([standards/security-and-privacy.md](standards/security-and-privacy.md)); purpose string "Read your step count to show daily progress — stored only on this device".
<!-- /IF -->
<!-- IF:mobile.device.files -->
- **Files** — file_picker (version unverified) + path_provider 2.1.6 (2026): Android returns SAF URIs —
  copy into the support directory, never persist a `content://` URI; files > 10 MB are read with
  `withReadStream`, never into memory; a size check precedes every read.
<!-- /IF -->

WebView hardening (JS off by default, https host allow-list, never for OAuth) is owned by [standards/security-and-privacy.md](standards/security-and-privacy.md);
features use `AppWebView` only. Connectivity, lifecycle and background work: [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md).

## Anti-patterns

- `import 'package:permission_handler/…'`, `import 'package:image_picker/…'` or any plugin import under `lib/features/`.
- `Permission.camera.request()` in a widget; `await p.request()` inside a `while` or retry loop.
- `requestPermission(` / `request()` called from `bootstrap()`, a splash, or an onboarding page.
- `MethodChannel('channel1')` · a channel with > 2 methods · a hand-written `EventChannel` where `@EventChannelApi` exists.
- `PERMISSION_*=1` for a permission the app does not use; a purpose string shorter than 10 words.
- `launchUrl(Uri.parse(untrusted))` without `ExternalLinks`; `canLaunchUrl` as the only guard for https.
- `ffigen: ^` / `jnigen: ^` caret ranges; editing a `.g.dart` or `.g.swift` file by hand.

See also: [standards/security-and-privacy.md](standards/security-and-privacy.md) · [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) · [standards/error-handling.md](standards/error-handling.md) · [operations/platform-config.md](operations/platform-config.md) · [operations/store-compliance.md](operations/store-compliance.md)
