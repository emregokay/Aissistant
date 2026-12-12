import 'package:clock/clock.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/errors/error_mapper.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/sync/sync_engine.dart';
import 'package:planlayici/core/sync/sync_state.dart';
import 'package:planlayici/core/utils/date_only.dart';
import 'package:planlayici/core/utils/id_generator.dart';
import 'package:planlayici/features/tasks/data/sources/task_local_source.dart';
import 'package:planlayici/features/tasks/domain/entities/task.dart';
import 'package:planlayici/features/tasks/domain/entities/task_area.dart';
import 'package:planlayici/features/tasks/domain/entities/task_draft.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';
import 'package:planlayici/features/tasks/domain/entities/task_status.dart';
import 'package:planlayici/features/tasks/domain/repositories/task_repository.dart';

@LazySingleton(as: TaskRepository)
class TaskRepositoryImpl implements TaskRepository {
  TaskRepositoryImpl(this._local, this._sync, this._ids);
  final TaskLocalSource _local;
  final SyncEngine _sync;
  final IdGenerator _ids;

  @override
  Stream<List<Task>> watchAll() => _local.watchAlive().map(
    (rows) => rows.map(_toEntity).toList(growable: false),
  );

  @override
  Future<Result<Task?>> find(String id) => _guard(() async {
    final row = await _local.find(id);
    return row == null || row.deletedAt != null ? null : _toEntity(row);
  });

  @override
  Future<Result<Task>> create(TaskDraft draft) {
    final invalid = _validate(draft);
    if (invalid != null) return Future.value(Err(invalid));
    return _guard(() async {
      final now = clock.now().toUtc();
      final row = _apply(
        TaskRow(
          id: _ids.v7(),
          version: 0,
          createdAt: now,
          updatedAt: now,
          syncStatus: .pending,
          title: '',
          area: '',
          priority: '',
          status: '',
        ),
        draft,
        now,
      );
      await _local.save(after: row);
      _sync.schedule();
      return _toEntity(row);
    });
  }

  @override
  Future<Result<void>> update(String id, TaskDraft draft) {
    final invalid = _validate(draft);
    if (invalid != null) return Future.value(Err(invalid));
    return _edit(id, (row, now) => _apply(row, draft, now));
  }

  @override
  Future<Result<void>> setDone(String id, {required bool done}) => _edit(
    id,
    (row, now) => row.copyWith(
      status: done ? _statusWire(.done) : _statusWire(.todo),
      completedAt: .new(done ? now : null),
      updatedAt: now,
    ),
  );

  @override
  Future<Result<void>> delete(String id) => _guard(() async {
    final row = await _local.find(id);
    if (row == null) return;
    await _local.delete(row, clock.now().toUtc());
    _sync.schedule();
  });

  @override
  Future<Result<void>> refresh() async {
    await _sync.sync(force: true);
    return switch (_sync.state.value) {
      SyncError(:final failure) => Err(failure),
      _ => const Ok(null),
    };
  }

  Future<Result<void>> _edit(
    String id,
    TaskRow Function(TaskRow row, DateTime now) change,
  ) async {
    final found = await _guard(() => _local.find(id));
    switch (found) {
      case Err(:final failure):
        return Err(failure);
      case Ok(value: final row) when row == null || row.deletedAt != null:
        return const Err(NotFoundFailure());
      case Ok(value: final row!):
        return await _guard(() async {
          final now = clock.now().toUtc();
          if (await _local.save(before: row, after: change(row, now))) {
            _sync.schedule();
          }
        });
    }
  }

  Future<Result<T>> _guard<T>(Future<T> Function() run) async {
    try {
      return Ok(await run());
    } on Object catch (e, s) {
      return Err(ErrorMapper.toFailure(e, s));
    }
  }

  static ValidationFailure? _validate(TaskDraft draft) {
    final title = draft.title.trim();
    if (title.isEmpty) {
      return const ValidationFailure({
        'title': ['required'],
      });
    }
    if (title.length > 200) {
      return const ValidationFailure({
        'title': ['tooLong'],
      });
    }
    return null;
  }

  static TaskRow _apply(TaskRow row, TaskDraft d, DateTime now) {
    final wasDone = row.status == _statusWire(.done);
    final isDone = d.status == TaskStatus.done;
    final note = d.note?.trim();
    return row.copyWith(
      title: d.title.trim(),
      area: d.area.name,
      priority: d.priority.name,
      status: _statusWire(d.status),
      dueDate: .new(d.dueDate == null ? null : DateOnly.toWire(d.dueDate!)),
      note: .new(note == null || note.isEmpty ? null : note),
      completedAt: .new(isDone ? (wasDone ? row.completedAt : now) : null),
      updatedAt: now,
    );
  }

  static Task _toEntity(TaskRow r) => Task(
    id: r.id,
    title: r.title,
    area: _byName(TaskArea.values, r.area, TaskArea.personal),
    priority: _byName(TaskPriority.values, r.priority, TaskPriority.medium),
    status: switch (r.status) {
      'in_progress' => TaskStatus.inProgress,
      'waiting' => TaskStatus.waiting,
      'done' => TaskStatus.done,
      _ => TaskStatus.todo,
    },
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    syncStatus: r.syncStatus,
    projectId: r.projectId,
    dueDate: r.dueDate == null ? null : DateOnly.fromWire(r.dueDate!),
    completedAt: r.completedAt,
    note: r.note,
  );

  static String _statusWire(TaskStatus s) => switch (s) {
    .todo => 'todo',
    .inProgress => 'in_progress',
    .waiting => 'waiting',
    .done => 'done',
  };

  static T _byName<T extends Enum>(List<T> values, String name, T fallback) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }
}
