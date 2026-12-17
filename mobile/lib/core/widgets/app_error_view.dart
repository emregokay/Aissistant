import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/widgets/app_button.dart';

/// A failed load with a retry; never rendered as an empty state.
class AppErrorView extends StatelessWidget {
  const AppErrorView({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
    super.key,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: context.tokens.blockInsets,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          LucideIcons500.circleAlert,
          size: context.tokens.iconLg,
          color: context.colors.error,
        ),
        SizedBox(height: context.tokens.space.md),
        Text(message, textAlign: TextAlign.center),
        AppButton(label: retryLabel, onPressed: onRetry),
      ],
    ),
  );
}
