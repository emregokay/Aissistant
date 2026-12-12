import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';

/// No data yet — never used for an error.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    required this.icon,
    required this.title,
    this.body,
    this.action,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: context.tokens.blockInsets.add(context.tokens.sectionGap),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: context.tokens.iconLg,
          color: context.colors.onSurfaceVariant,
        ),
        SizedBox(height: context.tokens.space.md),
        Text(
          title,
          style: context.text.titleMedium,
          textAlign: TextAlign.center,
        ),
        if (body != null) ...[
          SizedBox(height: context.tokens.space.sm),
          Text(
            body!,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
        if (action != null) ...[
          SizedBox(height: context.tokens.space.lg),
          action!,
        ],
      ],
    ),
  );
}
