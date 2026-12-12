import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/features/tasks/domain/entities/task.dart';
import 'package:planlayici/features/tasks/domain/entities/task_draft.dart';

/// Tasks, local-first: reads stream from the device, writes land locally and
/// are queued for sync.
abstract interface class TaskRepository {
  /// Alive tasks; re-emits on every local or synced change.
  Stream<List<Task>> watchAll();

  Future<Result<Task?>> find(String id);

  Future<Result<Task>> create(TaskDraft draft);

  Future<Result<void>> update(String id, TaskDraft draft);

  Future<Result<void>> setDone(String id, {required bool done});

  Future<Result<void>> delete(String id);

  /// Pull-to-refresh: push then pull now.
  Future<Result<void>> refresh();
}
