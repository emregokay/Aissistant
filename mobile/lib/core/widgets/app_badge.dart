import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';

enum AppBadgeTone { neutral, primary, warning, danger }

/// Small label pill (priority, overdue).
class AppBadge extends StatelessWidget {
  const AppBadge({
    required this.label,
    this.tone = AppBadgeTone.neutral,
    super.key,
  });

  final String label;
  final AppBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = switch (tone) {
      AppBadgeTone.neutral => c.onSurfaceVariant,
      AppBadgeTone.primary => c.primary,
      AppBadgeTone.warning => context.tokens.warning,
      AppBadgeTone.danger => c.error,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: fg, width: context.style.borderWidth * 2),
        borderRadius: BorderRadius.circular(context.style.radiusSm),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.tokens.space.sm,
          vertical: context.tokens.space.xs / 2,
        ),
        child: Text(label, style: context.text.labelSmall?.copyWith(color: fg)),
      ),
    );
  }
}
