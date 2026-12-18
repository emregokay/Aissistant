import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/auth/session_manager.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/features/auth/presentation/bloc/login_state.dart';

/// Username + password sign-in. On success the session state flips and the
/// router guard leaves the login route. In a dev build (dev key configured)
/// the form is a mock: the button signs in through the key, fields unread.
@injectable
class LoginCubit extends Cubit<LoginState> {
  LoginCubit(this._session) : super(const LoginState());
  final SessionManager _session;

  void setUsername(String v) =>
      emit(state.copyWith(username: v, failure: null, fieldErrors: const {}));

  void setPassword(String v) =>
      emit(state.copyWith(password: v, failure: null, fieldErrors: const {}));

  Future<void> submit() async {
    if (state.submitting) return;
    if (_session.devSignInAvailable) {
      // Dev build: a mock form, the button lets the owner straight in.
      emit(
        state.copyWith(submitting: true, failure: null, fieldErrors: const {}),
      );
      await _session.signInWithDevKey();
      if (isClosed) return;
      emit(state.copyWith(submitting: false));
      return;
    }
    final errors = {
      if (state.username.trim().isEmpty) 'username': 'required',
      if (state.password.isEmpty) 'password': 'required',
    };
    if (errors.isNotEmpty) {
      emit(state.copyWith(fieldErrors: errors));
      return;
    }
    emit(state.copyWith(submitting: true, failure: null));
    final result = await _session.signIn(
      username: state.username.trim(),
      password: state.password,
    );
    if (isClosed) return;
    emit(
      state.copyWith(
        submitting: false,
        failure: result is Err<void> ? result.failure : null,
      ),
    );
  }
}
