import 'package:freezed_annotation/freezed_annotation.dart';

part 'session_bundle.freezed.dart';
part 'session_bundle.g.dart';

/// `POST /auth/login` and `/auth/refresh` answer (contracts.md §Endpoints).
@freezed
abstract class SessionBundle with _$SessionBundle {
  const factory SessionBundle({
    required SessionUser user,
    required String accessToken,
    required String refreshToken,
    required DateTime accessTokenExpiresAt,
  }) = _SessionBundle;

  factory SessionBundle.fromJson(Map<String, Object?> json) =>
      _$SessionBundleFromJson(json);
}

/// The signed-in user as the server returns it.
@freezed
abstract class SessionUser with _$SessionUser {
  const factory SessionUser({
    required String id,
    required String username,
    String? displayName,
  }) = _SessionUser;

  factory SessionUser.fromJson(Map<String, Object?> json) =>
      _$SessionUserFromJson(json);
}
