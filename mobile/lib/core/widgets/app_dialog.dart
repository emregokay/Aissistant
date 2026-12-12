import 'package:material_ui/material_ui.dart';

/// Adaptive confirmation; resolves true when confirmed.
Future<bool> showAppConfirm(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
}) async {
  final result = await showAdaptiveDialog<bool>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      title: Text(title),
      content: Text(body),
      actions: [
        adaptiveAction(
          context: context,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel),
        ),
        adaptiveAction(
          context: context,
          onPressed: () => Navigator.of(context).pop(true),
          destructive: destructive,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// A dialog action that is Cupertino-styled on iOS.
Widget adaptiveAction({
  required BuildContext context,
  required VoidCallback onPressed,
  required Widget child,
  bool destructive = false,
}) {
  final color = destructive ? Theme.of(context).colorScheme.error : null;
  return TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(foregroundColor: color),
    child: child,
  );
}
