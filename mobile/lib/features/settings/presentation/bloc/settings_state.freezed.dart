// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'settings_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$SettingsState {

 AuthState get auth; SyncState get sync; DateTime? get lastSyncedAt; int get pending; int get failed; int get conflicts; bool get signingOut; ThemeMode get themeMode;
/// Create a copy of SettingsState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SettingsStateCopyWith<SettingsState> get copyWith => _$SettingsStateCopyWithImpl<SettingsState>(this as SettingsState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as SettingsState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SettingsState&&(identical(other.auth, _this.auth) || other.auth == _this.auth)&&(identical(other.sync, _this.sync) || other.sync == _this.sync)&&(identical(other.lastSyncedAt, _this.lastSyncedAt) || other.lastSyncedAt == _this.lastSyncedAt)&&(identical(other.pending, _this.pending) || other.pending == _this.pending)&&(identical(other.failed, _this.failed) || other.failed == _this.failed)&&(identical(other.conflicts, _this.conflicts) || other.conflicts == _this.conflicts)&&(identical(other.signingOut, _this.signingOut) || other.signingOut == _this.signingOut)&&(identical(other.themeMode, _this.themeMode) || other.themeMode == _this.themeMode));
}


@override
int get hashCode {
  final _this = this as SettingsState;
  return Object.hash(runtimeType,_this.auth,_this.sync,_this.lastSyncedAt,_this.pending,_this.failed,_this.conflicts,_this.signingOut,_this.themeMode);
}

@override
String toString() {
  final _this = this as SettingsState;
  return 'SettingsState(auth: ${_this.auth}, sync: ${_this.sync}, lastSyncedAt: ${_this.lastSyncedAt}, pending: ${_this.pending}, failed: ${_this.failed}, conflicts: ${_this.conflicts}, signingOut: ${_this.signingOut}, themeMode: ${_this.themeMode})';
}


}

/// @nodoc
abstract mixin class $SettingsStateCopyWith<$Res>  {
  factory $SettingsStateCopyWith(SettingsState value, $Res Function(SettingsState) _then) = _$SettingsStateCopyWithImpl;
@useResult
$Res call({
 AuthState auth, SyncState sync, DateTime? lastSyncedAt, int pending, int failed, int conflicts, bool signingOut, ThemeMode themeMode
});




}
/// @nodoc
class _$SettingsStateCopyWithImpl<$Res>
    implements $SettingsStateCopyWith<$Res> {
  _$SettingsStateCopyWithImpl(this._self, this._then);

  final SettingsState _self;
  final $Res Function(SettingsState) _then;

/// Create a copy of SettingsState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? auth = null,Object? sync = null,Object? lastSyncedAt = freezed,Object? pending = null,Object? failed = null,Object? conflicts = null,Object? signingOut = null,Object? themeMode = null,}) {
  return _then(SettingsState(
auth: null == auth ? _self.auth : auth // ignore: cast_nullable_to_non_nullable
as AuthState,sync: null == sync ? _self.sync : sync // ignore: cast_nullable_to_non_nullable
as SyncState,lastSyncedAt: freezed == lastSyncedAt ? _self.lastSyncedAt : lastSyncedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,pending: null == pending ? _self.pending : pending // ignore: cast_nullable_to_non_nullable
as int,failed: null == failed ? _self.failed : failed // ignore: cast_nullable_to_non_nullable
as int,conflicts: null == conflicts ? _self.conflicts : conflicts // ignore: cast_nullable_to_non_nullable
as int,signingOut: null == signingOut ? _self.signingOut : signingOut // ignore: cast_nullable_to_non_nullable
as bool,themeMode: null == themeMode ? _self.themeMode : themeMode // ignore: cast_nullable_to_non_nullable
as ThemeMode,
  ));
}

}


/// Adds pattern-matching-related methods to [SettingsState].
extension SettingsStatePatterns on SettingsState {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SettingsState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SettingsState() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SettingsState value)  $default,){
final _that = this;
switch (_that) {
case _SettingsState():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SettingsState value)?  $default,){
final _that = this;
switch (_that) {
case _SettingsState() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( AuthState auth,  SyncState sync,  DateTime? lastSyncedAt,  int pending,  int failed,  int conflicts,  bool signingOut,  ThemeMode themeMode)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SettingsState() when $default != null:
return $default(_that.auth,_that.sync,_that.lastSyncedAt,_that.pending,_that.failed,_that.conflicts,_that.signingOut,_that.themeMode);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( AuthState auth,  SyncState sync,  DateTime? lastSyncedAt,  int pending,  int failed,  int conflicts,  bool signingOut,  ThemeMode themeMode)  $default,) {final _that = this;
switch (_that) {
case _SettingsState():
return $default(_that.auth,_that.sync,_that.lastSyncedAt,_that.pending,_that.failed,_that.conflicts,_that.signingOut,_that.themeMode);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( AuthState auth,  SyncState sync,  DateTime? lastSyncedAt,  int pending,  int failed,  int conflicts,  bool signingOut,  ThemeMode themeMode)?  $default,) {final _that = this;
switch (_that) {
case _SettingsState() when $default != null:
return $default(_that.auth,_that.sync,_that.lastSyncedAt,_that.pending,_that.failed,_that.conflicts,_that.signingOut,_that.themeMode);case _:
  return null;

}
}

}

/// @nodoc


class _SettingsState implements SettingsState {
  const _SettingsState({required this.auth, required this.sync, this.lastSyncedAt, this.pending = 0, this.failed = 0, this.conflicts = 0, this.signingOut = false, this.themeMode = ThemeMode.system});
  

@override final  AuthState auth;
@override final  SyncState sync;
@override final  DateTime? lastSyncedAt;
@override@JsonKey() final  int pending;
@override@JsonKey() final  int failed;
@override@JsonKey() final  int conflicts;
@override@JsonKey() final  bool signingOut;
@override@JsonKey() final  ThemeMode themeMode;

/// Create a copy of SettingsState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SettingsStateCopyWith<_SettingsState> get copyWith => __$SettingsStateCopyWithImpl<_SettingsState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SettingsState&&(identical(other.auth, auth) || other.auth == auth)&&(identical(other.sync, sync) || other.sync == sync)&&(identical(other.lastSyncedAt, lastSyncedAt) || other.lastSyncedAt == lastSyncedAt)&&(identical(other.pending, pending) || other.pending == pending)&&(identical(other.failed, failed) || other.failed == failed)&&(identical(other.conflicts, conflicts) || other.conflicts == conflicts)&&(identical(other.signingOut, signingOut) || other.signingOut == signingOut)&&(identical(other.themeMode, themeMode) || other.themeMode == themeMode));
}


@override
int get hashCode {
    return Object.hash(runtimeType,auth,sync,lastSyncedAt,pending,failed,conflicts,signingOut,themeMode);
}

@override
String toString() {
    return 'SettingsState(auth: $auth, sync: $sync, lastSyncedAt: $lastSyncedAt, pending: $pending, failed: $failed, conflicts: $conflicts, signingOut: $signingOut, themeMode: $themeMode)';
}


}

/// @nodoc
abstract mixin class _$SettingsStateCopyWith<$Res> implements $SettingsStateCopyWith<$Res> {
  factory _$SettingsStateCopyWith(_SettingsState value, $Res Function(_SettingsState) _then) = __$SettingsStateCopyWithImpl;
@override @useResult
$Res call({
 AuthState auth, SyncState sync, DateTime? lastSyncedAt, int pending, int failed, int conflicts, bool signingOut, ThemeMode themeMode
});




}
/// @nodoc
class __$SettingsStateCopyWithImpl<$Res>
    implements _$SettingsStateCopyWith<$Res> {
  __$SettingsStateCopyWithImpl(this._self, this._then);

  final _SettingsState _self;
  final $Res Function(_SettingsState) _then;

/// Create a copy of SettingsState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? auth = null,Object? sync = null,Object? lastSyncedAt = freezed,Object? pending = null,Object? failed = null,Object? conflicts = null,Object? signingOut = null,Object? themeMode = null,}) {
  return _then(_SettingsState(
auth: null == auth ? _self.auth : auth // ignore: cast_nullable_to_non_nullable
as AuthState,sync: null == sync ? _self.sync : sync // ignore: cast_nullable_to_non_nullable
as SyncState,lastSyncedAt: freezed == lastSyncedAt ? _self.lastSyncedAt : lastSyncedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,pending: null == pending ? _self.pending : pending // ignore: cast_nullable_to_non_nullable
as int,failed: null == failed ? _self.failed : failed // ignore: cast_nullable_to_non_nullable
as int,conflicts: null == conflicts ? _self.conflicts : conflicts // ignore: cast_nullable_to_non_nullable
as int,signingOut: null == signingOut ? _self.signingOut : signingOut // ignore: cast_nullable_to_non_nullable
as bool,themeMode: null == themeMode ? _self.themeMode : themeMode // ignore: cast_nullable_to_non_nullable
as ThemeMode,
  ));
}


}

// dart format on
