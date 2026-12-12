import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:planlayici/core/errors/failure.dart';

part 'login_state.freezed.dart';

@freezed
abstract class LoginState with _$LoginState {
  const factory LoginState({
    @Default('') String username,
    @Default('') String password,
    @Default(false) bool submitting,

    /// Field → error code (`required`).
    @Default(<String, String>{}) Map<String, String> fieldErrors,

    /// Shown under the form until the next edit; never auto-resent.
    Failure? failure,
  }) = _LoginState;
}
