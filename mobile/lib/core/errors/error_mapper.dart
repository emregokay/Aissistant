import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show DriftWrappedException;
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/network/api_envelope.dart';
import 'package:planlayici/core/storage/storage_exception.dart';

/// The single source → [Failure] mapper.
abstract final class ErrorMapper {
  static Failure toFailure(Object error, StackTrace st) {
    if (error is Failure) return error;
    if (error is DioException) return _fromDio(error, st);
    if (error is FormatException || error is TypeError) {
      return ServerFailure(
        code: 'INVALID_RESPONSE',
        cause: error,
        stackTrace: st,
      );
    }
    if (error is StorageException || error is DriftWrappedException) {
      return CacheFailure(cause: error, stackTrace: st);
    }
    if (error is SocketException) {
      return NetworkFailure(cause: error, stackTrace: st);
    }
    if (error is TimeoutException) {
      return TimeoutFailure(cause: error, stackTrace: st);
    }
    return UnknownFailure(cause: error, stackTrace: st);
  }

  static Failure _fromDio(DioException e, StackTrace st) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return TimeoutFailure(cause: e, stackTrace: st);
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return NetworkFailure(cause: e, stackTrace: st);
      case DioExceptionType.badResponse:
        return _fromResponse(e, st);
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        final inner = e.error;
        if (inner is SocketException ||
            inner is HttpException ||
            inner is HandshakeException) {
          return NetworkFailure(cause: e, stackTrace: st);
        }
        if (inner is FormatException) {
          return ServerFailure(
            code: 'INVALID_RESPONSE',
            cause: e,
            stackTrace: st,
          );
        }
        return UnknownFailure(cause: e, stackTrace: st);
    }
  }

  static Failure _fromResponse(DioException e, StackTrace st) {
    final status = e.response?.statusCode ?? 0;
    final body = ApiErrorBody.tryParse(e.response?.data);
    final code = body?.code ?? 'HTTP_$status';
    switch (status) {
      case 401:
        return UnauthorizedFailure(code: code, cause: e, stackTrace: st);
      case 403:
        return ForbiddenFailure(code: code, cause: e, stackTrace: st);
      case 404:
        return NotFoundFailure(cause: e, stackTrace: st);
      case 400 || 422 when code == 'VALIDATION_ERROR':
        return ValidationFailure(
          body?.fields ?? const {},
          code: code,
          cause: e,
        );
      default:
        return ServerFailure(
          code: code,
          status: status,
          retryAfter: _retryAfter(e.response?.headers.value('retry-after')),
          cause: e,
          stackTrace: st,
        );
    }
  }

  static Duration? _retryAfter(String? value) {
    final seconds = int.tryParse(value ?? '');
    return seconds == null ? null : Duration(seconds: seconds);
  }
}
