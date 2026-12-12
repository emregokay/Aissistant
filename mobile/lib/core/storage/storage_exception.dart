/// The only exception the storage wrappers throw; mapped to `CacheFailure`.
final class StorageException implements Exception {
  const StorageException(this.message, [this.cause]);
  final String message;
  final Object? cause;

  @override
  String toString() => 'StorageException: $message';
}
