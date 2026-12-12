/// The only place that knows the wire envelope (backend response-format):
/// success `{ "data": … }`, error `{ "error": { code, message, details?,
/// requestId } }`.
final class ApiEnvelope {
  const ApiEnvelope(this.data);
  final Object? data;

  /// Throws [FormatException] on a contract violation; `ErrorMapper` maps it
  /// to `ServerFailure('INVALID_RESPONSE')`.
  static ApiEnvelope parse(Object? body) => switch (body) {
    {'data': final Object? data} => ApiEnvelope(data),
    _ => throw const FormatException('body is not an envelope'),
  };
}

/// The error body of a non-2xx answer.
final class ApiErrorBody {
  const ApiErrorBody({this.code, this.fields = const {}, this.requestId});
  final String? code;
  final String? requestId;

  /// `error.details.fieldErrors` (+ `formErrors` under the key `_form`).
  final Map<String, List<String>> fields;

  static ApiErrorBody? tryParse(Object? body) {
    if (body case {'error': final Map<String, Object?> e}) {
      final fields = <String, List<String>>{};
      if (e['details'] case {'fieldErrors': final Map<String, Object?> f}) {
        f.forEach((key, value) => fields[key] = _strings(value));
      }
      if (e['details'] case {'formErrors': final List<Object?> form}
          when form.isNotEmpty) {
        fields['_form'] = _strings(form);
      }
      return ApiErrorBody(
        code: e['code'] is String ? e['code']! as String : null,
        requestId: e['requestId'] is String ? e['requestId']! as String : null,
        fields: fields,
      );
    }
    return null;
  }

  static List<String> _strings(Object? value) =>
      value is List ? [for (final v in value) v.toString()] : const <String>[];
}
