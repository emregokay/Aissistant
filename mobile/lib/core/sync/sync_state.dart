import 'package:planlayici/core/errors/failure.dart';

/// What the sync engine is doing; the status UI renders it.
sealed class SyncState {
  const SyncState();
}

final class SyncIdle extends SyncState {
  const SyncIdle({this.lastSyncedAt, this.pending = 0, this.failed = 0});
  final DateTime? lastSyncedAt;
  final int pending;
  final int failed;
}

final class SyncRunning extends SyncState {
  const SyncRunning();
}

/// Not signed in (or signed out): nothing is sent.
final class SyncPaused extends SyncState {
  const SyncPaused();
}

final class SyncError extends SyncState {
  const SyncError(this.failure, {this.pending = 0});
  final Failure failure;
  final int pending;
}
