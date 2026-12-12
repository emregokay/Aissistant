import 'package:material_ui/material_ui.dart';

/// Transient feedback; errors use the error colour.
void showAppSnackBar(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  final colors = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? colors.error : null,
      ),
    );
}
