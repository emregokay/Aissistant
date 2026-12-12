import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

/// Ids made on the device: UUID v7 for records, v4 for idempotency keys and
/// request ids (contracts.md §Ids).
@lazySingleton
class IdGenerator {
  IdGenerator();
  static const _uuid = Uuid();

  String v7() => _uuid.v7();
  String v4() => _uuid.v4();
}
