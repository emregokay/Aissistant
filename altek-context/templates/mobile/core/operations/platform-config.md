# Platform Config (Android and iOS)

Native configuration the app's behaviour depends on: SDK levels, Gradle and Xcode settings, manifests, purpose
strings, deep-link claims, privacy manifest, entitlements and where each value is changed. This doc owns the
native config tables; the policies behind them (security, permissions flow, deep-link handling, flavors) are
linked to their owners.

## 1. Where to change what

| Change | Android | iOS | Dart owner |
|---|---|---|---|
| New permission | `<uses-permission>` + `<uses-feature android:required="false">` for hardware | `NS…UsageDescription` (localized) + privacy manifest when a data type is collected | `PermissionService` ([standards/platform-integration.md](standards/platform-integration.md)) |
| New deep-link path | `<data android:pathPrefix>` in the `autoVerify` filter (§3) | nothing in the app; AASA on the server (§6) | route + allowlist ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)) |
| New scheme the app opens | `<queries>` intent for the scheme | `LSApplicationQueriesSchemes` | `url_launcher` allowlist in `core/platform/` |
| New SDK with native code | 16 KB alignment check; `proguard-rules.pro` keeps only when R8 strips reflection | `PrivacyInfo.xcprivacy` of the SDK present; SwiftPM package or CocoaPods fallback | plugin policy ([standards/platform-integration.md](standards/platform-integration.md)) |
| App id / name / icon per flavor | `productFlavors`, `src/<flavor>/res` | `<flavor>.xcconfig`, asset catalog | [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) |
| Version | `flutter.versionName` / `flutter.versionCode` (never literals) | `$(FLUTTER_BUILD_NAME)` / `$(FLUTTER_BUILD_NUMBER)`; `MARKETING_VERSION` in `project.pbxproj` is overridden — never edit it | [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) |

## 2. Android build (`android/app/build.gradle.kts`, Kotlin DSL)

| Setting | Value | Why |
|---|---|---|
| `namespace` / `applicationId` | `{{APP_ID}}` | flavor suffixes added by product flavors |
| `minSdk` | `{{MIN_ANDROID_SDK}}` (Flutter 3.47 floor 24 (2026-08); enterprise profile 26) | the Flutter Gradle plugin rejects < 24; secure storage needs ≥ 23 |
| `compileSdk` / `targetSdk` | `{{TARGET_ANDROID_SDK}}` (36) | Play requires 36 for new apps/updates since 2026-08-31 ([operations/store-compliance.md](operations/store-compliance.md)) |
| Toolchain | AGP 9.1.0 · Gradle 9.3.1 · Kotlin 2.4.0 built-in · Java 17 (Flutter 3.47 verified set, 2026-08) | never apply `org.jetbrains.kotlin.android` manually with AGP ≥ 9 (build failure) |
| `MainActivity` | `class MainActivity : FlutterFragmentActivity()` | `local_auth` 3.0.2 (2026) and biometric prompts need a `FragmentActivity` |
| `release` build type | `isMinifyEnabled = true`, `isShrinkResources = true`, `proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")`, `signingConfig = signingConfigs.getByName("release")` | R8 + resource shrink; keys from `key.properties` ([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)) |
| `ndk.abiFilters` | Flutter default (arm64-v8a, armeabi-v7a, x86_64) in `defaultConfig` | AAB splits per ABI; never inside flavors |
| `packaging { jniLibs.useLegacyPackaging = false }` | default | 16 KB page-size alignment (AGP ≥ 8.5.1, NDK ≥ r28 plugins) |
| R8 keeps | `proguard-rules.pro` has only rules for reflection the app itself uses | a keep for a plugin is a bug report to the plugin; `-dontobfuscate` is forbidden |

```kotlin
android {
    namespace = "{{APP_ID}}"
    compileSdk = {{TARGET_ANDROID_SDK}}
    defaultConfig { applicationId = "{{APP_ID}}"; minSdk = {{MIN_ANDROID_SDK}}; targetSdk = {{TARGET_ANDROID_SDK}}
        versionCode = flutter.versionCode; versionName = flutter.versionName }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    buildTypes { release { isMinifyEnabled = true; isShrinkResources = true
        proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro") } }
}
```

## 3. Android manifest (`android/app/src/main/AndroidManifest.xml`)

| Element | Value | Rule |
|---|---|---|
| `<application>` | `android:enableOnBackInvokedCallback="true"`, `android:allowBackup="false"`, `android:networkSecurityConfig="@xml/network_security_config"`, `android:label="@string/app_name"` | Android 16 predictive back; no backups of prefs/DB; cleartext off |
| Never on `<application>` | `windowOptOutEdgeToEdgeEnforcement`, `io.flutter.embedding.android.EnableImpeller=false`, `android:debuggable="true"`, `android:usesCleartextTraffic="true"` | API 36 ignores the edge-to-edge opt-out; Impeller is the renderer |
| `MainActivity` | `android:exported="true"`, `android:launchMode="singleTop"`, `android:windowSoftInputMode="adjustResize"`, `android:theme="@style/LaunchTheme"`; no `android:screenOrientation` | orientation policy: [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) |
| Splash | `values-v31/styles.xml` `LaunchTheme` with `windowSplashScreenBackground` + `windowSplashScreenAnimatedIcon`; `NormalTheme` after launch | brand mark only; `reportFullyDrawn()` is called from `MainActivity` through the Pigeon `StartupApi.fullyDrawn()` after the first meaningful frame ([standards/performance-budgets.md](standards/performance-budgets.md)) |
| `flutter_deeplinking_enabled` meta-data | absent (default `true`) — set `false` only when `app_links` 7.2.2 (2026-10) owns the URI stream | decision owned by [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md); both on = double handling |
| Permissions | only those a shipped feature uses; `INTERNET` from plugin merge; `<uses-feature android:required="false">` for camera/NFC/BLE | API 36: `BODY_SENSORS` → `android.permission.health.READ_HEART_RATE`; `SCHEDULE_EXACT_ALARM` only for alarm/calendar apps; typed `FOREGROUND_SERVICE_*` |
| `<queries>` | `VIEW` for `https`; each custom scheme the app launches | package visibility for `url_launcher` 6.3.3 `canLaunchUrl` |
| Analytics meta-data | `firebase_analytics_collection_enabled=false` and `google_analytics_automatic_screen_reporting_enabled=false` when Firebase is present | runtime enable after consent and router-observer screen tracking (owned by the analytics doc) |
<!-- IF:mobile.push -->
| Push | meta-data `com.google.firebase.messaging.default_notification_channel_id` = `transactional`; `ScheduledNotificationReceiver` + `ScheduledNotificationBootReceiver` and `RECEIVE_BOOT_COMPLETED` for `zonedSchedule` | channel ids and scheduling rules: [standards/push-notifications.md](standards/push-notifications.md) |
<!-- /IF -->

```xml
<!-- App Links: explicit paths only; the bare host would route privacy/support pages into the app -->
<intent-filter android:autoVerify="true">
  <action android:name="android.intent.action.VIEW" />
  <category android:name="android.intent.category.DEFAULT" />
  <category android:name="android.intent.category.BROWSABLE" />
  <data android:scheme="https" android:host="{{DEEP_LINK_HOST}}" android:pathPrefix="/{{RESOURCES}}/" />
</intent-filter>
```

- `https://{{DEEP_LINK_HOST}}/.well-known/assetlinks.json` lists `{{APP_ID}}` with the SHA-256 of the **Play App
  Signing** certificate (plus the upload and debug certificates for internal/dev builds), served as
  `application/json` with HTTP 200 and no redirect; a key change breaks verification until the file is updated.
  Verify: `adb shell pm get-app-links {{APP_ID}}` → `verified`.
- `res/xml/network_security_config.xml`: `<base-config cleartextTrafficPermitted="false">`; `<pin-set
  expiration="YYYY-MM-DD">` with ≥ 2 SPKI pins for native SDK traffic; `<debug-overrides>` only. Pin policy and
  the Dart-side pinning that this file does NOT cover: [standards/security-and-privacy.md](standards/security-and-privacy.md).
- `FLAG_SECURE`: implemented once in `MainActivity` as the Pigeon `ScreenSecurityApi` host
  (`window.setFlags(FLAG_SECURE, FLAG_SECURE)` / `clearFlags`); never set in `onCreate` for the whole app.

HARD RULE: the release manifest has `android:enableOnBackInvokedCallback="true"` and `android:allowBackup="false"`,
and contains no `android:screenOrientation`, no `windowOptOutEdgeToEdgeEnforcement`, no `EnableImpeller=false`
and no `usesCleartextTraffic="true"`; `tool/check_manifest.sh` greps the merged manifest in CI.

HARD RULE: App Links filters and the AASA list explicit path prefixes, never the bare host; `assetlinks.json`
carries the Play App Signing SHA-256 and is re-verified on every signing-key change.

## 4. iOS project (`ios/Runner.xcodeproj`, `ios/Flutter/*.xcconfig`)

| Setting | Value | Why |
|---|---|---|
| Toolchain | Xcode 26 + iOS 26 SDK (App Store requirement since 2026-04-28) | uploads with an older SDK are rejected (ITMS-90725) |
| `IPHONEOS_DEPLOYMENT_TARGET` | `{{MIN_IOS}}` (Flutter 3.47 floor 15.0) | set in the project and inherited by every package/pod |
| Dependencies | Swift Package Manager (Flutter default since 3.44, 2026-05); `flutter config --enable-swift-package-manager` | CocoaPods only as the automatic fallback for plugins without `Package.swift`; trunk read-only 2026-12-02 |
| Lifecycle | `UIApplicationSceneManifest` → `UISceneDelegateClassName = FlutterSceneDelegate` (default since Flutter 3.41, 2026-02) | mandatory with Xcode 27; every plugin touching `UIApplicationDelegate` must be scene-aware |
| `TARGETED_DEVICE_FAMILY` | `1,2` when `mobile.tablet`, else `1` | iPad listing requires iPad screenshots; orientations unlocked on iPad |
| Launch | `LaunchScreen.storyboard` with the brand mark on `systemBackground` | no text, no version; Dart splash gate: [architecture/app-startup.md](architecture/app-startup.md) |
| `DEBUG_INFORMATION_FORMAT` | `dwarf-with-dsym` for Release/Profile | dSYM upload: [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) |
| `ExportOptions.plist` | `method = app-store-connect`, `uploadSymbols = true`, `manageAppVersionAndBuildNumber = false` | CI owns the build number |

## 5. `Info.plist`

| Key | Value / rule |
|---|---|
| `CFBundleDisplayName`, `CFBundleIdentifier` | `$(APP_DISPLAY_NAME)`, `$(PRODUCT_BUNDLE_IDENTIFIER)` from xcconfig; never literals |
| `CFBundleLocalizations`, `CFBundleDevelopmentRegion` | every supported locale; `{{PRIMARY_LOCALE}}` ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)) |
| `NSAppTransportSecurity` | absent, or without `NSAllowsArbitraryLoads` in every flavor; dev uses https through a tunnel instead of an ATS exception |
| `FlutterDeepLinkingEnabled` | absent (`true`) unless `app_links` owns URIs — same decision as the Android meta-data |
| `UISupportedInterfaceOrientations` | all four on iPad; portrait + both landscapes on iPhone; per-route locks only in Dart |
| `ITSAppUsesNonExemptEncryption` | `false` for HTTPS/OS-crypto-only apps; policy: [operations/store-compliance.md](operations/store-compliance.md) |
| `UIBackgroundModes` | `remote-notification` only when push exists; `fetch`/`processing` + `BGTaskSchedulerPermittedIdentifiers` only when background work exists ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) |
| `LSApplicationQueriesSchemes` | schemes the app checks with `canLaunchUrl`; https links never need an entry |
| `FIREBASE_ANALYTICS_COLLECTION_ENABLED` · `FirebaseAutomaticScreenReportingEnabled` | both `NO` when Firebase is present (consent gate enables collection; the router observer reports screens) |
| `CADisableMinimumFrameDurationOnPhone` | `true` to unlock 120 Hz on ProMotion iPhones (unverified for Flutter 3.47); motion budgets assume it ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)) |

| Purpose string | Needed when | Copy rule |
|---|---|---|
| `NSCameraUsageDescription` | `mobile.device.camera` / `scanner` | ≤ 2 sentences, names the user benefit ("to scan order barcodes"), never "required by the app" |
| `NSPhotoLibraryUsageDescription` / `NSPhotoLibraryAddUsageDescription` | picking / saving images | separate strings; no library string when only the camera is used |
| `NSLocationWhenInUseUsageDescription` (+ `…AlwaysAndWhenInUse…`) | `mobile.device.location` | "Always" string only when background location is a shipped feature |
| `NSFaceIDUsageDescription` | `auth.biometric` / `mobile.device.biometrics` | mentions unlocking the app, not "security" |
| `NSBluetoothAlwaysUsageDescription` · `NFCReaderUsageDescription` · `NSContactsUsageDescription` · `NSHealthShareUsageDescription` | the matching `mobile.device.*` capability | present iff the capability ships |
| `NSUserTrackingUsageDescription` | an SDK tracks across apps (ATT) | absent otherwise ([standards/security-and-privacy.md](standards/security-and-privacy.md)) |
| `NSUserNotificationsUsageDescription` | — | does not exist; notification permission has no plist string |

- Strings are localized in `ios/Runner/<locale>.lproj/InfoPlist.strings` for every `CFBundleLocalizations` entry.
- `permission_handler` 13.0.2 (2026): enable only the `PERMISSION_*` flags for permissions in use (Podfile macros
  under CocoaPods; the SwiftPM equivalent is unverified) so unused permission code is compiled out.

HARD RULE: every permission the app requests has a localized purpose string in every supported locale, and no
purpose string exists for a permission the app does not request; `tool/check_plist.sh` diffs
`Info.plist` keys against `PermissionService`'s permission list in CI.

## 6. Entitlements, associated domains, privacy manifest

| Entitlement (`Runner/Runner.entitlements`) | When | Value |
|---|---|---|
| `com.apple.developer.associated-domains` | `mobile.deep_links` | `applinks:{{DEEP_LINK_HOST}}`, `webcredentials:{{DEEP_LINK_HOST}}` (password/passkey autofill); the Associated Domains capability must be ON for the App ID in the developer portal (manual step) |
| `aps-environment` | `mobile.push` | `development` in Debug, `production` in Release via xcconfig |
| `com.apple.developer.applesignin` | Sign in with Apple | `Default`; capability enabled per flavor App ID |
| `keychain-access-groups` | always | default group only; shared groups need a documented reason |
<!-- IF:mobile.push -->
With the UIScene lifecycle `AppDelegate` sets `UNUserNotificationCenter.current().delegate` explicitly in
`application(_:didFinishLaunchingWithOptions:)`; APNs key, FCM wiring and the payload contract: [standards/push-notifications.md](standards/push-notifications.md).
<!-- /IF -->

- AASA at `https://{{DEEP_LINK_HOST}}/.well-known/apple-app-site-association` (no extension, `application/json`,
  no redirects): `appIDs: ["<TEAMID>.{{APP_ID}}"]`, `components` with explicit path patterns (`/{{RESOURCES}}/*`),
  and the `webcredentials` block. Apple fetches through its CDN: a change needs reinstall; dev builds use
  `applinks:{{DEEP_LINK_HOST}}?mode=developer`. Verify: Settings → Developer → Universal Links diagnostics.

```xml
<!-- ios/Runner/PrivacyInfo.xcprivacy — ONE file, referenced by the Runner target; never a duplicate at ios/ -->
<key>NSPrivacyTracking</key><false/>
<key>NSPrivacyAccessedAPITypes</key><array>
  <dict><key>NSPrivacyAccessedAPIType</key><string>NSPrivacyAccessedAPICategoryUserDefaults</string>
        <key>NSPrivacyAccessedAPITypeReasons</key><array><string>CA92.1</string></array></dict>
  <dict><key>NSPrivacyAccessedAPIType</key><string>NSPrivacyAccessedAPICategoryFileTimestamp</string>
        <key>NSPrivacyAccessedAPITypeReasons</key><array><string>C617.1</string></array></dict>
  <dict><key>NSPrivacyAccessedAPIType</key><string>NSPrivacyAccessedAPICategorySystemBootTime</string>
        <key>NSPrivacyAccessedAPITypeReasons</key><array><string>35F9.1</string></array></dict>
</array>
<key>NSPrivacyCollectedDataTypes</key><array><!-- generated from docs/data-inventory.md --></array>
```

- Each plugin on Apple's third-party SDK list ships its own manifest; the app's file covers the app's own API use.
  `xcodebuild -exportArchive` produces the aggregated privacy report that must show no undeclared category.

HARD RULE: exactly one `PrivacyInfo.xcprivacy` exists, at `ios/Runner/`, in the Runner target's resources, with
`NSPrivacyTracking` consistent with ATT use and every required-reason API the app itself calls; the iOS build
fails when the file is missing (ITMS-91053).

<!-- IF:mobile.platform.web or mobile.platform.desktop -->
## 7. Web and desktop targets

Out of the mobile template's scope: add the platform folder on demand (`flutter create --platforms=web|macos|windows|linux .`),
keep platform code behind the same `lib/core/platform/` services, and use `package:web` + `dart:js_interop` only — never `dart:html`.
<!-- /IF -->

## Anti-patterns

- `android:screenOrientation="portrait"`, `windowOptOutEdgeToEdgeEnforcement`, `EnableImpeller` meta-data `false`.
- `id("org.jetbrains.kotlin.android")` with AGP 9; `minSdk = 21`; `versionCode = 87` as a literal.
- `-dontobfuscate` or `-keep class ** { *; }` in `proguard-rules.pro`; `window.setFlags(FLAG_SECURE…)` in `onCreate`.
- An App Links `<data>` without `pathPrefix`/`path`; `assetlinks.json` with only the upload-key fingerprint.
- `NSAllowsArbitraryLoads`, a purpose string for an unused permission, `NSUserTrackingUsageDescription` without ATT.
- `MARKETING_VERSION` or `CURRENT_PROJECT_VERSION` edited by hand; `CFBundleDisplayName` as a literal string.
- Two `PrivacyInfo.xcprivacy` files; an empty `NSPrivacyCollectedDataTypes` while analytics ships.
- `flutter_deeplinking_enabled=false` together with no `app_links` handler (links silently dropped).

See also: [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) · [operations/store-compliance.md](operations/store-compliance.md) · [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) · [standards/platform-integration.md](standards/platform-integration.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)
