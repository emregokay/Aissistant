# Example: Onboarding Flow

Reference implementation of the consumer first run: a 3-page value pager with Skip, the `OnboardingState` the router
guard listens to, a reusable permission-priming sheet used at the first notification-producing action, and delayed
sign-in through the per-action gate. Rules are normative in
[standards/onboarding-and-first-run.md](standards/onboarding-and-first-run.md); nothing here makes a network call.
Versions: flutter_riverpod 3.4.3 (2026-09) · flutter_bloc 9.1.1 (2025-05) · go_router 18.0.2 (2026-09) · permission_handler 13.0.2 (2026, date unverified).

## 1. Files

| File | Role |
|---|---|
| `lib/features/onboarding/domain/onboarding_state.dart` | `OnboardingState` (`ChangeNotifier`), the only writer of `StorageKeys.onboardingCompleted` — contract in the standard |
| `lib/features/onboarding/presentation/models/onboarding_page_ui_model.dart` | `const` page list |
| `lib/features/onboarding/presentation/providers/onboarding_providers.dart` | view model (riverpod) |
| `lib/features/onboarding/presentation/bloc/onboarding_cubit.dart` | view model (bloc) |
| `lib/features/onboarding/presentation/screens/onboarding_screen.dart` | `OnboardingScreen` — Onboarding screen type |
| `lib/core/platform/permission_priming.dart` | `PermissionPrimingSheet` + `primeAndRequest()` |
| `lib/features/follows/presentation/widgets/follow_button.dart` | delayed sign-in + notification priming at the first follow |
| `test/features/onboarding/onboarding_screen_test.dart`, `integration_test/first_run_test.dart` | tests |

## 2. Page model

```dart
// lib/features/onboarding/presentation/models/onboarding_page_ui_model.dart
final class OnboardingPageUiModel {
  const OnboardingPageUiModel({required this.title, required this.body, required this.asset});
  final String Function(AppLocalizations) title, body;   // resolved in build(), never stored as text
  final String asset;                                     // an AppAssets constant (assets/images/onboarding/<n>.webp, light + dark variants)
}

const onboardingPages = <OnboardingPageUiModel>[
  OnboardingPageUiModel(title: _t1, body: _b1, asset: AppAssets.onboarding1),
  OnboardingPageUiModel(title: _t2, body: _b2, asset: AppAssets.onboarding2),
  OnboardingPageUiModel(title: _t3, body: _b3, asset: AppAssets.onboarding3),
]; // exactly 3 — the standard caps the pager; paths live only in lib/core/theme/app_assets.dart
String _t1(AppLocalizations l) => l.onboarding1Title;  String _b1(AppLocalizations l) => l.onboarding1Body;
String _t2(AppLocalizations l) => l.onboarding2Title;  String _b2(AppLocalizations l) => l.onboarding2Body;
String _t3(AppLocalizations l) => l.onboarding3Title;  String _b3(AppLocalizations l) => l.onboarding3Body;
```

## 3. View model

```dart
// lib/features/onboarding/presentation/models/onboarding_view_state.dart
@freezed
sealed class OnboardingViewState with _$OnboardingViewState {
  const factory OnboardingViewState({@Default(0) int pageIndex, @Default(false) bool completing}) = _OnboardingViewState;
  const OnboardingViewState._();
  bool get isLast => pageIndex == onboardingPages.length - 1;
}
```

<!-- IF:mobile.state=riverpod -->
```dart
// lib/features/onboarding/presentation/providers/onboarding_providers.dart
@Riverpod(keepAlive: true)
OnboardingState onboardingState(Ref ref) => OnboardingState(ref.watch(prefsStoreProvider)); // router reads this

@riverpod
class OnboardingController extends _$OnboardingController {
  @override
  OnboardingViewState build() => const OnboardingViewState();

  void pageChanged(int index) => state = state.copyWith(pageIndex: index);

  Future<void> finish({required bool skipped}) async {
    if (state.completing) return;                                // one in-flight completion
    state = state.copyWith(completing: true);
    // with analytics enabled: ref.read(analyticsServiceProvider).track(TutorialCompleted(skipped: skipped, pageIndex: state.pageIndex));
    await ref.read(onboardingStateProvider).complete();          // guard refresh → HomeRoute now allowed
  }
}
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// lib/features/onboarding/presentation/bloc/onboarding_cubit.dart — route-scoped, provided by the route builder
@injectable
class OnboardingCubit extends Cubit<OnboardingViewState> {
  OnboardingCubit(this._onboarding) : super(const OnboardingViewState());
  final OnboardingState _onboarding;

  void pageChanged(int index) => emit(state.copyWith(pageIndex: index));

  Future<void> finish({required bool skipped}) async {
    if (state.completing) return;
    emit(state.copyWith(completing: true));
    // with analytics enabled: _analytics.track(TutorialCompleted(skipped: skipped, pageIndex: state.pageIndex));
    await _onboarding.complete();
    // no emit after the await: the route is replaced and this cubit closes
  }
}
```
<!-- /IF -->

## 4. Screen

```dart
// lib/features/onboarding/presentation/screens/onboarding_screen.dart
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/app/router/routes.dart';
import 'package:{{PACKAGE_NAME}}/core/widgets/app_button.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_assets.dart';
import 'package:{{PACKAGE_NAME}}/core/widgets/app_scaffold.dart';
import 'package:{{PACKAGE_NAME}}/core/widgets/app_image.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.replay = false});
  final bool replay;                     // Settings → "Show introduction": never writes the flag
  @override State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  @override void dispose() { _controller.dispose(); super.dispose(); }

  Future<void> _finish(BuildContext context, {required bool skipped}) async {
    if (widget.replay) return context.pop();
    await _vm(context).finish(skipped: skipped);
    if (context.mounted) const HomeRoute().go(context);   // as guest; no LoginRoute on this path
  }

  @override
  Widget build(BuildContext context) {
    final state = _watch(context);
    final l10n = AppLocalizations.of(context); final tokens = context.tokens;
    return AppScaffold(
      body: SafeArea(
        child: Column(children: [
          Align(alignment: .topEnd, child: AppButton(variant: .text,
            label: l10n.skip, onPressed: () => _finish(context, skipped: true))),   // Skip on EVERY page
          Expanded(child: PageView.builder(
            controller: _controller, itemCount: onboardingPages.length,
            onPageChanged: (i) => _vm(context).pageChanged(i),
            itemBuilder: (context, i) => _OnboardingPage(model: onboardingPages[i]),
          )),
          _PageIndicator(count: onboardingPages.length, index: state.pageIndex),
          Padding(
            padding: EdgeInsets.all(tokens.space.lg),
            child: AppButton(                                                  // variant .filled is the default
              label: state.isLast ? l10n.onboardingStartCta : l10n.next,      // CTA names the first real action
              loading: state.completing,
              onPressed: state.isLast
                  ? () => _finish(context, skipped: false)
                  : () => _controller.nextPage(duration: AppMotion.enter(context), curve: Easing.standard),
            ),
          ),
        ]),
      ),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({required this.model});
  final OnboardingPageUiModel model;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context); final text = context.text; final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.space.xl),
      child: Column(mainAxisAlignment: .center, children: [
        Expanded(child: Image.asset(model.asset, cacheWidth: AppImage.decodeWidthFor(context, 320), excludeFromSemantics: true)), // decorative; decode at slot size
        SizedBox(height: tokens.space.xl),
        Text(model.title(l10n), style: text.headlineMedium, textAlign: .center),
        SizedBox(height: tokens.space.sm),
        Text(model.body(l10n), style: text.bodyLarge, textAlign: .center, maxLines: 3),
      ]),
    );
  }
}
```

<!-- IF:mobile.state=riverpod -->
`_vm(context)` and `_watch(context)` are `ref.read(onboardingControllerProvider.notifier)` and
`ref.watch(onboardingControllerProvider)` in a `ConsumerStatefulWidget`; shown as helpers to keep the tree identical to the bloc variant.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
`_vm(context)` is `context.read<OnboardingCubit>()`, `_watch(context)` is `context.watch<OnboardingCubit>().state`;
the route builder wraps the screen in `BlocProvider(create: (_) => getIt<OnboardingCubit>())`.
<!-- /IF -->

Route and guard: `OnboardingRoute` is a top-level typed route outside the shell; `RouteGuard.onEnter` step 4 redirects
to it while `OnboardingState.completed` is `false` and lets the queued deep link through after `complete()`
([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)).

## 5. Permission priming sheet

```dart
// lib/core/platform/permission_priming.dart — one explainer, one OS prompt, then the OS state machine owns it
Future<bool> primeAndRequest(BuildContext context, {
  required PermissionService permissions,                                // injected by the caller (architecture/dependency-injection.md)
  required AppPermission permission, required String title, required String body, required String turnOnLabel,
}) async {
  if (await permissions.declinedWithin(permission, const Duration(days: 30))) return false;
  if (!context.mounted) return false;
  final accepted = await showAppSheet<bool>(
    context: context,
    builder: (_) => PermissionPrimingSheet(title: title, body: body, turnOnLabel: turnOnLabel),
  );
  if (accepted != true) { await permissions.markDeclined(permission); return false; }
  return switch (await permissions.request(permission)) {
    Granted() => true,                               // full, limited or provisional — the feature runs
    Blocked() => false,                              // permanently denied / restricted: PermissionService surfaces the "Open settings" row
    Denied() => false,                               // may be asked again from this screen on a later tap
  };
}
```

`PermissionPrimingSheet` is an `AppSheet` with a 48 dp icon, `title` (≤ 8 words), `body` (≤ 2 sentences), a filled
"Turn on" button and a text "Not now" button of equal height; the sheet is dismissible by swipe and back.
`PermissionService` (`request`, `markDeclined`, `declinedWithin`), `AppPermission` and the sealed `PermissionOutcome` (`Granted` / `Denied` / `Blocked`) are owned by
[standards/platform-integration.md](standards/platform-integration.md).

## 6. Delayed sign-in at the first identity action

```dart
// lib/features/follows/presentation/widgets/follow_button.dart — guest taps "Follow"
class FollowButton extends StatelessWidget {                // view model reached through _follows(context); note below
  const FollowButton({super.key, required this.topicId});
  final String topicId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppButton(variant: .tonal,
      label: l10n.follow,
      onPressed: () => AuthGate.require(                     // guest → sign-in sheet; signed-in → runs immediately
        context,
        reason: l10n.signInToFollow,                         // sheet title states why
        onSignedIn: () async {
          await _follows(context).follow(topicId);
          if (!context.mounted) return;
          if (_followCount(context) == 1) {                  // the first notification-producing action
            await primeAndRequest(context, permissions: _permissions(context),
                permission: AppPermission.notifications,
                title: l10n.notifPrimeTitle, body: l10n.notifPrimeBody, turnOnLabel: l10n.turnOn);
          }
        },
      ),
    );
  }
}
```

<!-- IF:mobile.state=riverpod -->
`FollowButton` is a `ConsumerWidget`: `_follows(context)` is `ref.read(followsControllerProvider.notifier)`, `_followCount(context)`
is `ref.read(followsControllerProvider).count`, `_permissions(context)` is `ref.read(permissionServiceProvider)`.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
`_follows(context)` is `context.read<FollowsCubit>()`, `_followCount(context)` is `context.read<FollowsCubit>().state.count`,
`_permissions(context)` is `getIt<PermissionService>()`.
<!-- /IF -->
<!-- IF:auth.enabled -->
`AuthGate.require` opens the sign-in sheet (passkey · Sign in with Apple · Google · e-mail code), replays `onSignedIn`
exactly once after `SessionManager.onSignedIn()`, and is a no-op wrapper when already signed in
([standards/session-and-auth.md](standards/session-and-auth.md)).
<!-- /IF -->
<!-- IF:mobile.push -->
A granted notification permission is followed by token registration inside `PushService`, never here
([standards/push-notifications.md](standards/push-notifications.md)).
<!-- /IF -->

## 7. Tests

```dart
// test/features/onboarding/onboarding_screen_test.dart
testWidgets('every page shows Skip and the pager has 3 pages', (tester) async {
  await pumpScreen(tester, const OnboardingScreen());        // test/helpers/pump_screen.dart (development/testing.md)
  for (var i = 0; i < onboardingPages.length; i++) {
    expect(find.text('Skip'), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await tester.pump(const Duration(milliseconds: 300));    // never pumpAndSettle with the page indicator animating
  }
  expect(find.byType(PageView), findsOneWidget);
  expect(onboardingPages.length, 3);
});

testWidgets('Skip completes onboarding once', (tester) async {
  final prefs = FakePrefsStore();
  await pumpScreen(tester, const OnboardingScreen(), scope: scopeWith(prefs));  // scopeWith: the DI override helper of examples/testing-recipes.md
  await tester.tap(find.text('Skip')); await tester.pump();
  await tester.tap(find.text('Skip')); await tester.pump();  // second tap while completing is ignored
  expect(prefs.writes(StorageKeys.onboardingCompleted), 1);
});
```

- Golden: `OnboardingScreen` page 1 and 3 at text scale 1.0 and 2.0, light and dark ([development/testing.md](development/testing.md)).
- Guard unit test: `completed == false` + deep link `/topics/42` → `OnboardingRoute`; after `complete()` → `/topics/42`.
- Patrol `integration_test/first_run_test.dart`: fresh install → pager → Skip → `HomeRoute` as guest; the fake `ApiClient` asserts zero requests; tap "Follow" → sign-in sheet visible → cancel → still on the same screen.

See also: [standards/onboarding-and-first-run.md](standards/onboarding-and-first-run.md) · [standards/consumer-ux-conventions.md](standards/consumer-ux-conventions.md) · [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [standards/platform-integration.md](standards/platform-integration.md) · [architecture/state-management.md](architecture/state-management.md)
