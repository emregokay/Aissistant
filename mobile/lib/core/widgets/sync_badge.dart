import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/theme/theme_context.dart';

/// Row marker: clock while pending, error icon when the server refused it.
class SyncBadge extends StatelessWidget {
  const SyncBadge({
    required this.status,
    required this.pendingLabel,
    required this.failedLabel,
    super.key,
  });

  final SyncStatus status;
  final String pendingLabel;
  final String failedLabel;

  @override
  Widget build(BuildContext context) => switch (status) {
    SyncStatus.synced => const SizedBox.shrink(),
    SyncStatus.pending => Tooltip(
      message: pendingLabel,
      child: Icon(
        Icons.schedule,
        size: context.tokens.iconSm,
        color: context.colors.onSurfaceVariant,
        semanticLabel: pendingLabel,
      ),
    ),
    SyncStatus.failed => Tooltip(
      message: failedLabel,
      child: Icon(
        Icons.error_outline,
        size: context.tokens.iconSm,
        color: context.colors.error,
        semanticLabel: failedLabel,
      ),
    ),
  };
}
