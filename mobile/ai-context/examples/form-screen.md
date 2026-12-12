# Example: Form Screen

Reference implementation of a create-`task` form: a Flutter-free form view model that owns values, touched set,
issues and the submit contract; a thin screen that owns controllers, focus, keyboard and scroll-to-first-error; a dependent
field that is hidden, not disabled; and server `ValidationFailure.fields` mapped onto fields. Rules are normative in
[../standards/forms-and-validation.md](../standards/forms-and-validation.md). Versions: freezed 4.0.2 (2026-09); the state library is pinned in [../architecture/state-management.md](../architecture/state-management.md).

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
// lib/features/tasks/presentation/models/task_form_state.dart
enum TaskKind { personal, business }

sealed class FormEffect { const FormEffect(); }
final class RevealIssues extends FormEffect { const RevealIssues(); }
final class Submitted extends FormEffect { const Submitted(this.created); final Task created; }

@freezed
sealed class TaskFormState with _$TaskFormState {
  const TaskFormState._();
  const factory TaskFormState({
    @Default('') String name,
    @Default('') String email,
    @Default(TaskKind.personal) TaskKind kind,
    @Default('') String companyName,                       // dependent: applies only when kind == business
    @Default(<String>{}) Set<String> touched, @Default(<String, FieldIssue>{}) Map<String, FieldIssue> issues,
    Failure? formFailure, FormEffect? effect,
    @Default(false) bool submitAttempted, @Default(false) bool isSubmitting, @Default(false) bool isDirty,
  }) = _TaskFormState;

  static const fieldOrder = ['name', 'email', 'kind', 'companyName']; // == visual order
  static const serverFieldMap = {'full_name': 'name', 'email_address': 'email', 'company': 'companyName'};

  bool get showsCompany => kind == .business;   bool get canSubmit => !isSubmitting;
  FieldIssue? issueFor(String f) => (touched.contains(f) || submitAttempted) ? issues[f] : null;
}
```

## 3. View model — `Cubit`

Same `TaskFormState` (§2) and the same `edit` / `blur` / `submit` methods; state changes go through `emit(…)` and the repository is constructor-injected.

```dart
@injectable
class TaskFormCubit extends Cubit<TaskFormState> {
  TaskFormCubit(this._repo) : super(const TaskFormState());
  final TaskRepository _repo;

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

## 4. Screen

```dart
// lib/features/tasks/presentation/screens/task_form_screen.dart
import 'package:material_ui/material_ui.dart';
// + package:planlayici/core/widgets/{app_button,app_error_view,app_scaffold,app_segmented_control,app_text_field}.dart

class TaskFormScreen extends StatefulWidget {       // wrapped in BlocProvider(create: (_) => getIt<TaskFormCubit>()) by the route
  const TaskFormScreen({super.key});
  @override
  State<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State<TaskFormScreen> {
  final _keys = {for (final f in TaskFormState.fieldOrder) f: GlobalKey()};
  final _focus = {for (final f in TaskFormState.fieldOrder) f: FocusNode()};
  final _controllers = {for (final f in ['name', 'email', 'companyName']) f: TextEditingController()};

  @override
  void initState() {
    super.initState();
    for (final MapEntry(:key, :value) in _focus.entries) value.addListener(() { if (!value.hasFocus) _vm.blur(key); }); // blur → touched
  }

  @override
  void dispose() { for (final c in _controllers.values) c.dispose(); for (final f in _focus.values) f.dispose(); super.dispose(); }

  TaskFormCubit get _vm => context.read<TaskFormCubit>();

  Future<void> _onEffect(FormEffect? effect) async {
    if (effect == null) return;
    _vm.consumeEffect();                                            // one-shot: never replays on rebuild
    switch (effect) {
      case RevealIssues():
        final issues = _currentState.issues;
        final field = TaskFormState.fieldOrder.firstWhereOrNull(issues.containsKey);
        final ctx = field == null ? null : _keys[field]?.currentContext;
        if (ctx == null || !mounted) return;
        await Scrollable.ensureVisible(ctx, alignment: 0.2, duration: AppMotion.enter(context), curve: Easing.standard);
        _focus[field]?.requestFocus();
      case Submitted(:final created):
        TextInput.finishAutofillContext(); if (!mounted) return;
        showAppSnackBar(context, context.l10n.taskCreated, variant: .success);
        TaskDetailRoute(id: created.id).go(context);
    }
  }
  Widget _field(BuildContext context, TaskFormState s, String f, {required String label, required TextInputType keyboard,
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

  Widget _buildForm(BuildContext context, TaskFormState s) {
    final l10n = context.l10n; final space = context.tokens.space;
    return PopScope(
      canPop: !s.isDirty && !s.isSubmitting,
      onPopInvokedWithResult: (didPop, _) async {                   // unsaved-changes guard
        if (didPop || s.isSubmitting) return;
        final discard = await confirmAppDialog(context, title: l10n.discardChangesTitle, message: l10n.discardChangesBody, confirmLabel: l10n.discard, destructive: true);
        if (discard && context.mounted) context.pop();
      },
      child: AppScaffold(
        appBar: AppBar(title: Text(l10n.createTask)),
        body: AbsorbPointer(
          absorbing: s.isSubmitting,
          child: ListView(padding: EdgeInsets.all(space.lg), children: [
            _field(context, s, 'name', label: l10n.fieldName, keyboard: .name, caps: .words,
                formatters: [LengthLimitingTextInputFormatter(80)]),
            SizedBox(height: space.md),
            _field(context, s, 'email', label: l10n.fieldEmail, keyboard: .emailAddress,
                formatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))]),
            SizedBox(height: space.md),
            AppSegmentedControl<TaskKind>(key: _keys['kind'], selected: s.kind, onChanged: _vm.setKind,
                segments: {for (final k in TaskKind.values) k: l10n.taskKind(k.name)}),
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

  TaskFormState get _currentState => _vm.state;

  @override
  Widget build(BuildContext context) => BlocConsumer<TaskFormCubit, TaskFormState>(
        listenWhen: (p, n) => p.effect != n.effect && n.effect != null,
        listener: (_, s) => _onEffect(s.effect),
        builder: _buildForm,
      );
}
```

Identity forms (sign-in, sign-up) additionally wrap the fields in `AutofillGroup` and pass `autofill:` hints; this CRUD form passes none on purpose ([../standards/forms-and-validation.md](../standards/forms-and-validation.md) §3).

## 5. Tests

```dart
// test/features/tasks/presentation/task_form_test.dart
test('no error before blur; error after blur; cleared when valid', () {
  final vm = buildTaskForm();                           // test helper: builds the view model over a FakeTaskRepository (examples/testing-recipes.md)
  vm.edit('email', 'not-an-email');  expect(vm.state.issueFor('email'), isNull);
  vm.blur('email');                  expect(vm.state.issueFor('email'), const ClientIssue(FieldError.invalidEmail));
  vm.edit('email', 'a@b.co');        expect(vm.state.issueFor('email'), isNull);
});

test('submit is droppable and maps server fields', () async {
  final repo = FakeTaskRepository.validationError({'email_address': ['Already registered'], 'tenant': ['Closed']});
  final vm = buildTaskForm(repo: repo)..edit('name', 'Ada')..edit('email', 'a@b.co');
  unawaited(vm.submit()); await vm.submit();                         // second call returns immediately
  expect(repo.createCalls, 1);
  expect(vm.state.issueFor('email'), const ServerIssue('Already registered'));
  expect(vm.state.formFailure, isA<ValidationFailure>());             // unmatched 'tenant' → form-level line
});

test('hidden dependent field is neither validated nor sent', () async {
  final repo = FakeTaskRepository();
  final vm = buildTaskForm(repo: repo)..edit('name', 'Ada')..edit('email', 'a@b.co')
    ..setKind(TaskKind.business)..edit('companyName', 'Acme')..setKind(TaskKind.personal);
  await vm.submit();
  expect(vm.state.issues, isEmpty);
  expect(repo.lastInput?.companyName, isNull);
});
// Widget test (same file): slow fake repository → after tapping Save and one pump, AppButton.loading == true, onPressed == null, find.text('Save') still matches.
```

See also: [../standards/forms-and-validation.md](../standards/forms-and-validation.md) · [../standards/error-handling.md](../standards/error-handling.md) · [../architecture/state-management.md](../architecture/state-management.md) · [../standards/notification-and-feedback.md](../standards/notification-and-feedback.md) · [../development/testing.md](../development/testing.md) · [feature-example.md](feature-example.md)
