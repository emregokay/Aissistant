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

/// Asks for one number (decimal comma or point) between [min] and [max];
/// null when cancelled.
Future<double?> showAppNumberPrompt(
  BuildContext context, {
  required String title,
  required String label,
  required String unit,
  required String confirmLabel,
  required String cancelLabel,
  required String invalidText,
  required double min,
  required double max,
  String? initial,
}) => showDialog<double>(
  context: context,
  builder: (context) => _NumberPrompt(
    title: title,
    label: label,
    unit: unit,
    confirmLabel: confirmLabel,
    cancelLabel: cancelLabel,
    invalidText: invalidText,
    min: min,
    max: max,
    initial: initial,
  ),
);

class _NumberPrompt extends StatefulWidget {
  const _NumberPrompt({
    required this.title,
    required this.label,
    required this.unit,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.invalidText,
    required this.min,
    required this.max,
    this.initial,
  });

  final String title;
  final String label;
  final String unit;
  final String confirmLabel;
  final String cancelLabel;
  final String invalidText;
  final double min;
  final double max;
  final String? initial;

  @override
  State<_NumberPrompt> createState() => _NumberPromptState();
}

class _NumberPromptState extends State<_NumberPrompt> {
  late final _controller = TextEditingController(text: widget.initial);
  bool _invalid = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final v = double.tryParse(_controller.text.trim().replaceAll(',', '.'));
    if (v == null || v < widget.min || v > widget.max) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(),
      onChanged: (_) {
        if (_invalid) setState(() => _invalid = false);
      },
      decoration: InputDecoration(
        labelText: widget.label,
        suffixText: widget.unit,
        errorText: _invalid ? widget.invalidText : null,
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
    ),
    actions: [
      adaptiveAction(
        context: context,
        onPressed: () => Navigator.of(context).pop(),
        child: Text(widget.cancelLabel),
      ),
      adaptiveAction(
        context: context,
        onPressed: _submit,
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}

/// A content sheet over the tab shell (drag handle, sheet radius) that opens
/// at [fraction] of the screen height and drags up to [maxFraction]. It has
/// its own snack bar layer, so an undo raised inside it shows above the
/// barrier. [builder] gets a context under that layer and the controller
/// its scroll view must use.
Future<void> showAppSheet(
  BuildContext context, {
  required ScrollableWidgetBuilder builder,
  double fraction = 0.5,
  double maxFraction = 0.9,
}) {
  final start = fraction.clamp(0.2, maxFraction);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: start,
      minChildSize: start * 0.6,
      maxChildSize: maxFraction,
      builder: (context, controller) => ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Builder(builder: (context) => builder(context, controller)),
        ),
      ),
    ),
  );
}
