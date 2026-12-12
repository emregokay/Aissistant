import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';

/// Grouped-cell text input: label above, no outline, caret focus.
class AppTextField extends StatelessWidget {
  const AppTextField({
    required this.label,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.errorText,
    this.obscureText = false,
    this.maxLines = 1,
    this.autofillHints,
    this.textInputAction,
    this.keyboardType,
    this.autofocus = false,
    super.key,
  });

  final String label;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? errorText;
  final bool obscureText;
  final int maxLines;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Padding(
    padding: context.tokens.pageInsets.add(
      EdgeInsets.symmetric(vertical: context.tokens.space.sm),
    ),
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      obscureText: obscureText,
      maxLines: maxLines,
      autofocus: autofocus,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        errorText: errorText,
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
    ),
  );
}
