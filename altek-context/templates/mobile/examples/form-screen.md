# Example: Form Screen

Reference implementation of a create-`{{RESOURCE}}` form: a Flutter-free form view model that owns values, touched set,
issues and the submit contract; a thin screen that owns controllers, focus, keyboard and scroll-to-first-error; a dependent
field that is hidden, not disabled; and server `ValidationFailure.fields` mapped onto fields. Rules are normative in
[standards/forms-and-validation.md](standards/forms-and-validation.md). Versions: freezed 4.0.2 (2026-09); the state library is pinned in [architecture/state-management.md](architecture/state-management.md).

## 1. Validators and field errors

```dart
// lib/core/utils/validators.dart — pure, Flutter-free, unit-tested
enum FieldError { required, invalidEmail, tooShort }

abstract final class Validators {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
  static FieldError? required(String v) => v.trim().isEmpty ? .required : null;
  static FieldError? email(String v) => required(v) ?? (_email.hasMatch(v.trim()) ? null : .invalidEmail);
  static FieldError? minLength(String v, int min) => v.trim().length < min ? .tooShort : null;
}

// lib/core/utils/field_error_l10n.dart — the ONLY place a FieldError becomes text
extension FieldErrorL10n on FieldError {
  String message(AppLocalizations l10n) => switch (this) {
        .required => l10n.validationRequired, .invalidEmail => l10n.validationInvalidEmail, .tooShort => l10n.validationTooShort,
      };
}
```

## 2. Form state

```dart
// lib/features/{{RESOURCES}}/presentation/models/{{RESOURCE}}_form_state.dart
enum {{RESOURCE_CLASS}}Kind { personal, business }

sealed class FormEffect { const FormEffect(); }
final class RevealIssues extends FormEffect { const RevealIssues(); }
final class Submitted extends FormEffect { const Submitted(this.created); final {{RESOURCE_CLASS}} created; }

@freezed
sealed class {{RESOURCE_CLASS}}FormState with _${{RESOURCE_CLASS}}FormState {
  const {{RESOURCE_CLASS}}FormState._();
  const factory {{RESOURCE_CLASS}}FormState({
    @Default('') String name,
    @Default('') String email,
    @Default({{RESOURCE_CLASS}}Kind.personal) {{RESOURCE_CLASS}}Kind kind,
    @Default('') String companyName,                       // dependent: applies only when kind == business
    @Default(<String>{}) Set<String> touched, @Default(<String, FieldIssue>{}) Map<String, FieldIssue> issues,
    Failure? formFailure, FormEffect? effect,
    @Default(false) bool submitAttempted, @Default(false) bool isSubmitting, @Default(false) bool isDirty,
  }) = _{{RESOURCE_CLASS}}FormState;

  static const fieldOrder = ['name', 'email', 'kind', 'companyName']; // == visual order
  static const serverFieldMap = {'full_name': 'name', 'email_address': 'email', 'company': 'companyName'};

  bool get showsCompany => kind == .business;   bool get canSubmit => !isSubmitting;
  FieldIssue? issueFor(String f) => (touched.contains(f) || submitAttempted) ? issues[f] : null;
}
```

<!-- IF:mobile.state=riverpod -->
## 3. View model — `Notifier`

```dart
// lib/features/{{RESOURCES}}/presentation/providers/{{RESOURCE}}_form_provider.dart
@riverpod
class {{RESOURCE_CLASS}}Form extends _${{RESOURCE_CLASS}}Form {
  @override
  {{RESOURCE_CLASS}}FormState build() => const {{RESOURCE_CLASS}}FormState();

  void edit(String field, String value) {
    final s = switch (field) {
      'name' => state.copyWith(name: value), 'email' => state.copyWith(email: value),
      'companyName' => state.copyWith(companyName: value), _ => state,
    };
    state = _validate(s.copyWith(isDirty: true, formFailure: null), clearServerIssueOf: field);
  }

  void setKind({{RESOURCE_CLASS}}Kind kind) => state = _validate(state.copyWith(kind: kind, isDirty: true, companyName: kind == .business ? state.companyName : ''));

  void blur(String field) => state = state.copyWith(touched: {...state.touched, field});

  Future<void> submit() async {
    if (state.isSubmitting) return;                                 // one in-flight: droppable
    final validated = _validate(state.copyWith(submitAttempted: true));
    if (validated.issues.isNotEmpty) { state = validated.copyWith(effect: const RevealIssues()); return; }
    state = validated.copyWith(isSubmitting: true, formFailure: null);
    final result = await ref.read({{RESOURCE}}RepositoryProvider).create(_toInput(state));
    if (!ref.mounted) return;
    state = switch (result) {
      Ok(:final value) => state.copyWith(isSubmitting: false, isDirty: false, effect: Submitted(value)),
      Err(failure: ValidationFailure(:final fields)) => _applyServerIssues(fields).copyWith(effect: const RevealIssues()),
      Err(:final failure) => state.copyWith(isSubmitting: false, formFailure: failure),
    };
  }

  void consumeEffect() => state = state.copyWith(effect: null);

  {{RESOURCE_CLASS}}FormState _validate({{RESOURCE_CLASS}}FormState s, {String? clearServerIssueOf}) {
    final issues = <String, FieldIssue>{
      for (final e in s.issues.entries) if (e.value is ServerIssue && e.key != clearServerIssueOf) e.key: e.value,
    };
    void check(String f, FieldError? err) { if (err != null && issues[f] is! ServerIssue) issues[f] = ClientIssue(err); }
    check('name', Validators.minLength(s.name, 2));
    check('email', Validators.email(s.email));
    if (s.showsCompany) check('companyName', Validators.required(s.companyName)); // hidden field: not validated
    return s.copyWith(issues: issues);
  }

  {{RESOURCE_CLASS}}FormState _applyServerIssues(Map<String, List<String>> fields) {   // every entry rendered: field or form line
    final issues = {...state.issues}; final unmatched = <String>[];
    for (final MapEntry(:key, :value) in fields.entries) {
      final f = {{RESOURCE_CLASS}}FormState.serverFieldMap[key] ?? ({{RESOURCE_CLASS}}FormState.fieldOrder.contains(key) ? key : null);
      f == null ? unmatched.addAll(value) : issues[f] = ServerIssue(value.first);
    }
    return state.copyWith(isSubmitting: false, issues: issues, touched: {...state.touched, ...issues.keys},
        formFailure: unmatched.isEmpty ? null : ValidationFailure({'_form': unmatched}));
  }

  Create{{RESOURCE_CLASS}}Input _toInput({{RESOURCE_CLASS}}FormState s) => Create{{RESOURCE_CLASS}}Input(name: s.name.trim(), email: s.email.trim(),
      kind: s.kind, companyName: s.showsCompany ? s.companyName.trim() : null);   // hidden field omitted from the payload
}
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
## 3. View model — `Cubit`

Same `{{RESOURCE_CLASS}}FormState` (§2) and the same `edit` / `blur` / `submit` methods; state changes go through `emit(…)` and the repository is constructor-injected.

```dart
@injectable
class {{RESOURCE_CLASS}}FormCubit extends Cubit<{{RESOURCE_CLASS}}FormState> {
  {{RESOURCE_CLASS}}FormCubit(this._repo) : super(const {{RESOURCE_CLASS}}FormState());
  final {{RESOURCE_CLASS}}Repository _repo;

  Future<void> submit() async {
    if (state.isSubmitting) return;                                 // one in-flight: droppable
    final validated = _validate(state.copyWith(submitAttempted: true));
    if (validated.issues.isNotEmpty) return emit(validated.copyWith(effect: const RevealIssues()));
    emit(validated.copyWith(isSubmitting: true, formFailure: null));
    final result = await _repo.create(_toInput(state));
    if (isClosed) return;                                           // bloc 9 throws on emit after close
    emit(switch (result) {
      Ok(:final value) => state.copyWith(isSubmitting: false, isDirty: false, effect: Submitted(value)),
      Err(failure: ValidationFailure(:final fields)) => _applyServerIssues(fields).copyWith(effect: const RevealIssues()),
      Err(:final failure) => state.copyWith(isSubmitting: false, formFailure: failure),
    });
  }
}
```
<!-- /IF -->

## 4. Screen

```dart
// lib/features/{{RESOURCES}}/presentation/screens/{{RESOURCE}}_form_screen.dart
import 'package:material_ui/material_ui.dart';
// + package:{{PACKAGE_NAME}}/core/widgets/{app_button,app_error_view,app_scaffold,app_segmented_control,app_text_field}.dart

<!-- IF:mobile.state=riverpod -->
class {{RESOURCE_CLASS}}FormScreen extends ConsumerStatefulWidget {
  const {{RESOURCE_CLASS}}FormScreen({super.key});
  @override
  ConsumerState<{{RESOURCE_CLASS}}FormScreen> createState() => _{{RESOURCE_CLASS}}FormScreenState();
}

class _{{RESOURCE_CLASS}}FormScreenState extends ConsumerState<{{RESOURCE_CLASS}}FormScreen> {
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
class {{RESOURCE_CLASS}}FormScreen extends StatefulWidget {       // wrapped in BlocProvider(create: (_) => getIt<{{RESOURCE_CLASS}}FormCubit>()) by the route
  const {{RESOURCE_CLASS}}FormScreen({super.key});
  @override
  State<{{RESOURCE_CLASS}}FormScreen> createState() => _{{RESOURCE_CLASS}}FormScreenState();
}

class _{{RESOURCE_CLASS}}FormScreenState extends State<{{RESOURCE_CLASS}}FormScreen> {
<!-- /IF -->
  final _keys = {for (final f in {{RESOURCE_CLASS}}FormState.fieldOrder) f: GlobalKey()};
  final _focus = {for (final f in {{RESOURCE_CLASS}}FormState.fieldOrder) f: FocusNode()};
  final _controllers = {for (final f in ['name', 'email', 'companyName']) f: TextEditingController()};

  @override
  void initState() {
    super.initState();
    for (final MapEntry(:key, :value) in _focus.entries) value.addListener(() { if (!value.hasFocus) _vm.blur(key); }); // blur → touched
  }

  @override
  void dispose() { for (final c in _controllers.values) c.dispose(); for (final f in _focus.values) f.dispose(); super.dispose(); }

<!-- IF:mobile.state=riverpod -->
  {{RESOURCE_CLASS}}Form get _vm => ref.read({{RESOURCE}}FormProvider.notifier);
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
  {{RESOURCE_CLASS}}FormCubit get _vm => context.read<{{RESOURCE_CLASS}}FormCubit>();
<!-- /IF -->

  Future<void> _onEffect(FormEffect? effect) async {
    if (effect == null) return;
    _vm.consumeEffect();                                            // one-shot: never replays on rebuild
    switch (effect) {
      case RevealIssues():
        final issues = _currentState.issues;
        final field = {{RESOURCE_CLASS}}FormState.fieldOrder.firstWhereOrNull(issues.containsKey);
        final ctx = field == null ? null : _keys[field]?.currentContext;
        if (ctx == null || !mounted) return;
        await Scrollable.ensureVisible(ctx, alignment: 0.2, duration: AppMotion.enter(context), curve: Easing.standard);
        _focus[field]?.requestFocus();
      case Submitted(:final created):
        TextInput.finishAutofillContext(); if (!mounted) return;
        showAppSnackBar(context, context.l10n.{{RESOURCE}}Created, variant: .success);
        {{RESOURCE_CLASS}}DetailRoute(id: created.id).go(context);
    }
  }
  Widget _field(BuildContext context, {{RESOURCE_CLASS}}FormState s, String f, {required String label, required TextInputType keyboard,
      TextInputAction action = .next, List<String>? autofill, List<TextInputFormatter>? formatters, TextCapitalization caps = .none}) {
    final l10n = context.l10n;
    return AppTextField(
      key: _keys[f], controller: _controllers[f], focusNode: _focus[f], label: label,
      keyboardType: keyboard, textInputAction: action, autofillHints: autofill, inputFormatters: formatters,
      textCapitalization: caps, autocorrect: keyboard != .emailAddress,
      errorText: switch (s.issueFor(f)) { ClientIssue(:final error) => error.message(l10n), ServerIssue(:final text) => text, null => null },
      onChanged: (v) => _vm.edit(f, v),
      onSubmitted: (_) => action == .done ? _vm.submit() : FocusScope.of(context).nextFocus(),
    );
  }

  Widget _buildForm(BuildContext context, {{RESOURCE_CLASS}}FormState s) {
    final l10n = context.l10n; final space = context.tokens.space;
    return PopScope(
      canPop: !s.isDirty && !s.isSubmitting,
      onPopInvokedWithResult: (didPop, _) async {                   // unsaved-changes guard
        if (didPop || s.isSubmitting) return;
        final discard = await confirmAppDialog(context, title: l10n.discardChangesTitle, message: l10n.discardChangesBody, confirmLabel: l10n.discard, destructive: true);
        if (discard && context.mounted) context.pop();
      },
      child: AppScaffold(
        appBar: AppBar(title: Text(l10n.create{{RESOURCE_CLASS}})),
        body: AbsorbPointer(
          absorbing: s.isSubmitting,
          child: ListView(padding: EdgeInsets.all(space.lg), children: [
            _field(context, s, 'name', label: l10n.fieldName, keyboard: .name, caps: .words,
                formatters: [LengthLimitingTextInputFormatter(80)]),
            SizedBox(height: space.md),
            _field(context, s, 'email', label: l10n.fieldEmail, keyboard: .emailAddress,
                formatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))]),
            SizedBox(height: space.md),
            AppSegmentedControl<{{RESOURCE_CLASS}}Kind>(key: _keys['kind'], selected: s.kind, onChanged: _vm.setKind,
                segments: {for (final k in {{RESOURCE_CLASS}}Kind.values) k: l10n.{{RESOURCE}}Kind(k.name)}),
            AnimatedSize(                                            // dependent field: built only when it applies
              duration: AppMotion.state(context), curve: Easing.standard,
              child: s.showsCompany
                  ? Padding(padding: EdgeInsets.only(top: space.md),
                      child: _field(context, s, 'companyName', label: l10n.fieldCompany, keyboard: .name, action: .done, caps: .words))
                  : const SizedBox.shrink(),
            ),
            if (s.formFailure case final f?) ...[SizedBox(height: space.md), AppErrorView.compact(failure: f)],
            SizedBox(height: space.xl), AppButton(label: l10n.save, loading: s.isSubmitting, onPressed: s.canSubmit ? _vm.submit : null, expand: true),
          ]),
        ),
      ),
    );
  }

<!-- IF:mobile.state=riverpod -->
  {{RESOURCE_CLASS}}FormState get _currentState => ref.read({{RESOURCE}}FormProvider);

  @override
  Widget build(BuildContext context) {
    ref.listen({{RESOURCE}}FormProvider.select((s) => s.effect), (_, effect) => _onEffect(effect));
    return _buildForm(context, ref.watch({{RESOURCE}}FormProvider));
  }
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
  {{RESOURCE_CLASS}}FormState get _currentState => _vm.state;

  @override
  Widget build(BuildContext context) => BlocConsumer<{{RESOURCE_CLASS}}FormCubit, {{RESOURCE_CLASS}}FormState>(
        listenWhen: (p, n) => p.effect != n.effect && n.effect != null,
        listener: (_, s) => _onEffect(s.effect),
        builder: _buildForm,
      );
<!-- /IF -->
}
```

Identity forms (sign-in, sign-up) additionally wrap the fields in `AutofillGroup` and pass `autofill:` hints; this CRUD form passes none on purpose ([standards/forms-and-validation.md](standards/forms-and-validation.md) §3).

## 5. Tests

```dart
// test/features/{{RESOURCES}}/presentation/{{RESOURCE}}_form_test.dart
test('no error before blur; error after blur; cleared when valid', () {
  final vm = build{{RESOURCE_CLASS}}Form();                           // test helper: builds the view model over a Fake{{RESOURCE_CLASS}}Repository (examples/testing-recipes.md)
  vm.edit('email', 'not-an-email');  expect(vm.state.issueFor('email'), isNull);
  vm.blur('email');                  expect(vm.state.issueFor('email'), const ClientIssue(FieldError.invalidEmail));
  vm.edit('email', 'a@b.co');        expect(vm.state.issueFor('email'), isNull);
});

test('submit is droppable and maps server fields', () async {
  final repo = Fake{{RESOURCE_CLASS}}Repository.validationError({'email_address': ['Already registered'], 'tenant': ['Closed']});
  final vm = build{{RESOURCE_CLASS}}Form(repo: repo)..edit('name', 'Ada')..edit('email', 'a@b.co');
  unawaited(vm.submit()); await vm.submit();                         // second call returns immediately
  expect(repo.createCalls, 1);
  expect(vm.state.issueFor('email'), const ServerIssue('Already registered'));
  expect(vm.state.formFailure, isA<ValidationFailure>());             // unmatched 'tenant' → form-level line
});

test('hidden dependent field is neither validated nor sent', () async {
  final repo = Fake{{RESOURCE_CLASS}}Repository();
  final vm = build{{RESOURCE_CLASS}}Form(repo: repo)..edit('name', 'Ada')..edit('email', 'a@b.co')
    ..setKind({{RESOURCE_CLASS}}Kind.business)..edit('companyName', 'Acme')..setKind({{RESOURCE_CLASS}}Kind.personal);
  await vm.submit();
  expect(vm.state.issues, isEmpty);
  expect(repo.lastInput?.companyName, isNull);
});
// Widget test (same file): slow fake repository → after tapping Save and one pump, AppButton.loading == true, onPressed == null, find.text('Save') still matches.
```

See also: [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/error-handling.md](standards/error-handling.md) · [architecture/state-management.md](architecture/state-management.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md) · [development/testing.md](development/testing.md) · [examples/feature-example.md](examples/feature-example.md)
