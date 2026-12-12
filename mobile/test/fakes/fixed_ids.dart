import 'package:planlayici/core/utils/id_generator.dart';
import 'package:uuid/uuid.dart';

/// Real v7 ids, numbered v4 keys so tests can assert on them.
class FixedIds extends IdGenerator {
  var _keys = 0;

  @override
  String v7() => const Uuid().v7();

  @override
  String v4() => 'key-${++_keys}';
}
