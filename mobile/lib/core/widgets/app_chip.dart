import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';

/// One choice among many options, as wrapping chips.
class AppChoiceChips<T> extends StatelessWidget {
  const AppChoiceChips({
    required this.options,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: context.tokens.space.sm,
    runSpacing: context.tokens.space.sm,
    children: [
      for (final e in options.entries)
        ChoiceChip(
          label: Text(e.value),
          selected: e.key == selected,
          onSelected: (_) => onChanged(e.key),
        ),
    ],
  );
}
