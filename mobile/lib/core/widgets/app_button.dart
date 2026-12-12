import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';

enum AppButtonVariant { primary, text, destructive }

/// Buttons: one `primary` per screen; `text` is the default action style.
class AppButton extends StatelessWidget {
  const AppButton({
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.text,
    this.loading = false,
    super.key,
  });

  const AppButton.primary({
    required this.label,
    required this.onPressed,
    this.loading = false,
    super.key,
  }) : variant = AppButtonVariant.primary;

  const AppButton.destructive({
    required this.label,
    required this.onPressed,
    super.key,
  }) : variant = AppButtonVariant.destructive,
       loading = false;

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? SizedBox.square(
            dimension: context.tokens.iconSm,
            child: const CircularProgressIndicator.adaptive(strokeWidth: 2),
          )
        : Text(label);
    final action = loading ? null : onPressed;
    return switch (variant) {
      AppButtonVariant.primary => FilledButton(onPressed: action, child: child),
      AppButtonVariant.text => TextButton(onPressed: action, child: child),
      AppButtonVariant.destructive => TextButton(
        onPressed: action,
        style: TextButton.styleFrom(foregroundColor: context.colors.error),
        child: child,
      ),
    };
  }
}
