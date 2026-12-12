# Forms and Validation

A form is a view model that owns values, validation and submission, plus a screen that owns controllers, focus
and keyboard. The view model is Flutter-free and unit-tested; the screen is thin. This doc owns form state
ownership, validation timing, input configuration, scroll-to-first-error, the submit contract, server error
mapping, dependent fields and drafts.

## 1. Ownership

| Concern | Owner | Artifact |
|---|---|---|
| Field values, touched set, field issues, form-level issue, submit status, dirty flag | view model | ONE `freezed` `XxxFormState` ([architecture/state-management.md](architecture/state-management.md)) |
| Validation functions | `lib/core/utils/validators.dart` | pure `FieldError? Function(String value)`; `FieldError` is an enum resolved to ARB text in the UI |
| `TextEditingController`, `FocusNode`, field `GlobalKey`s | screen `State` | created in `initState`, disposed in `dispose`; `onChanged` forwards to `vm.edit(field, value)` |
| Field widget | catalog | `AppTextField` (wraps `TextField`, label + helper + error + counter) — raw `TextField(`/`TextFormField(` in `features/` is forbidden ([standards/component-system.md](standards/component-system.md)) |
| Pick lists, toggles, dates | catalog | `AppSegmentedControl`, `AppChip`, `Switch.adaptive`, `showAppSheet` picker, `showDatePicker` |

```dart
sealed class FieldIssue { const FieldIssue(); }
final class ClientIssue extends FieldIssue { const ClientIssue(this.error); final FieldError error; }   // enum → l10n
final class ServerIssue extends FieldIssue { const ServerIssue(this.text); final String text; }         // server-localized, verbatim

@freezed
sealed class {{RESOURCE_CLASS}}FormState with _${{RESOURCE_CLASS}}FormState {
  const {{RESOURCE_CLASS}}FormState._();
  const factory {{RESOURCE_CLASS}}FormState({
    @Default('') String name, @Default('') String email,
    @Default(<String>{}) Set<String> touched, @Default(<String, FieldIssue>{}) Map<String, FieldIssue> issues,
    Failure? formFailure, @Default(false) bool submitAttempted, @Default(false) bool isSubmitting, @Default(false) bool isDirty,
  }) = _{{RESOURCE_CLASS}}FormState;
  FieldIssue? issueFor(String field) => (touched.contains(field) || submitAttempted) ? issues[field] : null;
  bool get canSubmit => !isSubmitting;
}
```

HARD RULE: form values, the touched set, field issues and submit status live in the view model's single
`XxxFormState`; `GlobalKey<FormState>`, `Form(`, `TextFormField.validator:` and a `setState` field holding an input
value are forbidden under `features/`.

## 2. Validation timing

| Event | Behaviour |
|---|---|
| Typing before first blur | no error shown; the value is validated silently so `canSubmit` can be computed |
| Blur (`FocusNode` loses focus) | `vm.blur(field)`: field joins `touched`; its issue becomes visible |
| Typing after the field is touched | re-validate on every change; the error disappears the moment the value is valid; a `ServerIssue` is cleared on the first change |
| Submit tap | `submitAttempted = true`, all fields validated and visible, first invalid field scrolled into view and focused (§4); no request leaves while any `ClientIssue` exists |
| Async check (uniqueness, code lookup) | on blur plus a 400 ms debounce while typing after the first blur; 16 dp `CircularProgressIndicator.adaptive` as suffix; success silent; request-id guard drops stale answers; the server re-validates on submit regardless |

HARD RULE: a field shows no error before its first blur or the first submit attempt; once shown, the error is
re-evaluated on every change and cleared as soon as the value is valid — a form that paints red while the user
types the first character is a defect.

Validators return `FieldError?` and never text: `FieldError.required`, `.invalidEmail`, `.tooShort(min)` resolve through one
`extension FieldErrorL10n on FieldError { String message(AppLocalizations l10n) }` — no raw strings ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)).

## 3. Input configuration

Every `AppTextField` sets `keyboardType`, `textInputAction` and, on identity forms, `autofillHints` from this table.
Identity forms (sign-in, sign-up, 2FA, password change, checkout address) sit inside one `AutofillGroup` and call
`TextInput.finishAutofillContext()` after a successful submit so the OS offers to save credentials.

| Field | `keyboardType` | `autofillHints` | `inputFormatters` | Other |
|---|---|---|---|---|
| Email | `.emailAddress` | `[AutofillHints.email]` (identity forms) / `null` | `FilteringTextInputFormatter.deny(RegExp(r'\s'))` | `autocorrect: false`, `textCapitalization: .none` |
| Password (current / new) | `.visiblePassword` | `[AutofillHints.password]` / `[AutofillHints.newPassword]` | — | `obscureText`, `enableSuggestions: false`, `autocorrect: false` ([standards/security-and-privacy.md](standards/security-and-privacy.md)) |
| One-time code | `.number` | `[AutofillHints.oneTimeCode]` | `digitsOnly`, `LengthLimitingTextInputFormatter(6)` | Android SMS Retriever via plugin only when product requires |
| Phone | `.phone` | `[AutofillHints.telephoneNumber]` (identity) | `PhoneFormatter` (`core/utils/formatters.dart`) | `textInputAction: .next` |
| Person / company name | `.name` | `[AutofillHints.name]` (identity) | `LengthLimitingTextInputFormatter(80)` | `textCapitalization: .words` |
| Amount / currency | `.numberWithOptions(decimal: true)` | `null` | `DecimalFormatter(scale: 2)` | locale separators via `intl` |
| Search | `.text` | `null` | — | `textInputAction: .search`, `autocorrect: false`, 300 ms debounce in the view model |
| Notes / multiline | `.multiline` | `null` | `LengthLimitingTextInputFormatter(2000)` | `textInputAction: .newline`, `minLines: 3`, `maxLines: 8`, counter shown |
| URL / slug / code | `.url` / `.text` | `null` | slug: `FilteringTextInputFormatter.allow(RegExp('[a-z0-9-]'))` | `autocorrect: false`, `enableSuggestions: false` |

- `textInputAction`: `.next` on every field but the last; the last is `.done` (or `.send`/`.search`); `onSubmitted` of a `.next` field calls `FocusScope.of(context).nextFocus()`; `.done` calls `vm.submit()`.
- Formatting happens only in `inputFormatters`; never rewrite `controller.text` inside `onChanged` (cursor jumps, IME breaks).
- Non-identity CRUD fields pass `autofillHints: null`; a hint on a "name" filter field invites wrong autofill.
- Keyboard insets, `scrollPadding` and `resizeToAvoidBottomInset`: [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md).

## 4. Scroll to first error

Field order is one `const List<String> fieldOrder` in the screen that matches the visual order; each field widget
carries `GlobalKey` from a `Map<String, GlobalKey>` built once in `initState`.

```dart
Future<void> _revealFirstIssue({{RESOURCE_CLASS}}FormState s) async {
  final field = fieldOrder.firstWhereOrNull((f) => s.issues.containsKey(f));
  final ctx = field == null ? null : _keys[field]?.currentContext;
  if (ctx == null || !mounted) return;
  await Scrollable.ensureVisible(ctx, alignment: 0.2, duration: AppMotion.enter(context), curve: Easing.standard);
  _focus[field]?.requestFocus();
}
```

Triggered by the one-shot `revealIssues` effect the view model emits from `submit()`, consumed by the screen's listener
([architecture/state-management.md](architecture/state-management.md) §Side effects).

## 5. Submit contract

| Step | Rule |
|---|---|
| Guard | `submit()` returns immediately when `isSubmitting` (droppable); then `submitAttempted = true`, full validation, abort with `revealIssues` when any issue |
| Pending | `isSubmitting = true` in the same synchronous turn as the request start; `AppButton(loading: true)` is non-tappable, label unchanged; fields keep their values under `AbsorbPointer`; keyboard dismissed with `FocusManager.instance.primaryFocus?.unfocus()`; `PopScope(canPop: false)` while pending ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)) |
| `Ok` | `isSubmitting = false`, `isDirty = false`, draft deleted (§8), `AppHaptics.success()`, one-shot `submitted(entity)` effect — the screen pops or navigates and the caller shows `showAppSnackBar(…, variant: .success)` ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)) |
| `Err(ValidationFailure)` | field mapping (§6), button back to idle, `revealIssues` |
| `Err(other)` | `formFailure = failure`, button idle, `showAppSnackBar(context, failure.message(l10n), variant: .error)`; `NetworkFailure` keeps the form intact for a retry |
| Terminal | every path ends in `isSubmitting = false` within the request timeout ([standards/error-handling.md](standards/error-handling.md)) |

HARD RULE: submit is one in-flight per form: `submit()` returns while `isSubmitting` is true; the `AppButton` is
`loading: true` and non-tappable from the first frame of the request to its terminal transition; its label never
changes to "Saving…".

## 6. Server validation errors

`ValidationFailure.fields` (`Map<String, List<String>>`, texts server-localized via `Accept-Language`) is mapped by one
`const Map<String, String> serverFieldMap = {'email_address': 'email', 'full_name': 'name'}` per form.

```dart
case Err(failure: ValidationFailure(:final fields)):
  final issues = {...state.issues};
  final unmatched = <String>[];
  for (final MapEntry(:key, :value) in fields.entries) {
    final field = serverFieldMap[key] ?? (fieldOrder.contains(key) ? key : null);
    field == null ? unmatched.addAll(value) : issues[field] = ServerIssue(value.first);
  }
  state = state.copyWith(issues: issues, touched: {...state.touched, ...issues.keys},
      formFailure: unmatched.isEmpty ? null : ValidationFailure({'_form': unmatched}), isSubmitting: false);
```

HARD RULE: every entry of `ValidationFailure.fields` is rendered — next to its field through `serverFieldMap`, or in
the form-level error line (`AppErrorView.compact` above the submit button) when unmatched; a server field error is
never dropped and never shown only as a snackbar.

## 7. Dependent fields and fixed vocabularies

- A field that applies only to some values of another (company name for `role == business`, "other" text for a
  pick list) is not built while it does not apply — `if (state.showsCompany) AppTextField(...)` inside `AnimatedSize`
  (`duration: AppMotion.state(context)`) — never `enabled: false` with a helper text explaining why.
- A hidden field is skipped by validation and omitted from the payload; it keeps its value unless its meaning depends
  on the controlling field, in which case `edit(controlling)` resets it.
- A value from a fixed set (status, country, unit) is a pick list with human labels (`AppSegmentedControl` ≤ 4 options,
  `showAppSheet` list beyond), never free text with valid keys listed in the helper. A stored value not in the list
  renders as "(not on the list)" and is never silently dropped.

HARD RULE: a field that does not apply to the current value of another field is not built (hidden), not disabled; a
hidden field is excluded from validation and from the submitted payload.

## 8. Drafts and unsaved changes

| Rule | Value |
|---|---|
| Scope | forms with ≥ 5 fields, multi-step flows, or attachments; never sign-in / payment / OTP |
| Store | `PrefsStore` typed JSON under `StorageKeys.draft<Form>` ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)); user-scoped, wiped on logout |
| Save | 800 ms after the last change, on `AppLifecycleState.paused`, and on pop; only when `isDirty` |
| Restore | silently on open when the draft is < 7 days old; `isDirty = true`; "Draft restored · Discard" inline action |
| Delete | on successful submit and on explicit discard |
| Unsaved guard | `PopScope(canPop: !isDirty)` → `confirmAppDialog(title: "Discard changes?", confirmLabel: "Discard", destructive: true)` ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)); a form with a draft needs no guard — the draft IS the guard |

HARD RULE: a draft never persists secret fields (`password`, `otp`, card or bank data) and is deleted on successful
submit; a form is either explicit-submit or autosave on the same field, never both.

<!-- IF:mobile.profile=enterprise -->
Long sectioned forms, attachment queues and audit fields extend this contract in
[standards/data-capture-and-forms-at-scale.md](standards/data-capture-and-forms-at-scale.md).
<!-- /IF -->

## Anti-patterns

- `GlobalKey<FormState>`, `_formKey.currentState!.validate()`, `TextFormField(validator:` in `features/`.
- `TextField(` / `TextFormField(` directly in a feature screen instead of `AppTextField`.
- `setState(() => _email = v)` — a field value outside the view model.
- `onPressed: _loading ? null : () async { setState(() => _loading = true); ...` — submit state in the widget.
- `Text(isSubmitting ? 'Saving…' : 'Save')` — label swap on the submit button.
- `enabled: !state.isBusiness` on a dependent field — hide it.
- `return 'Email is invalid';` from a validator — return `FieldError`.
- `showAppSnackBar(context, failure.message(l10n), variant: .error)` for a `ValidationFailure` that names a field.
- `controller.text = formatted` inside `onChanged`.
- `autofillHints: [AutofillHints.name]` on a search or filter field; `obscureText: true` without `enableSuggestions: false`.
- A `.multiline` field with `textInputAction: .done` (the keyboard loses its newline key).

See also: [architecture/state-management.md](architecture/state-management.md) · [standards/error-handling.md](standards/error-handling.md) · [standards/component-system.md](standards/component-system.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md) · [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/form-screen.md](examples/form-screen.md)
