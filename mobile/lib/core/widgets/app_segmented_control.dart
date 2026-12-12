import 'package:material_ui/material_ui.dart';

/// One choice among 2–4 options.
class AppSegmentedControl<T> extends StatelessWidget {
  const AppSegmentedControl({
    required this.segments,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final Map<T, String> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    showSelectedIcon: false,
    segments: [
      for (final e in segments.entries)
        ButtonSegment<T>(value: e.key, label: Text(e.value)),
    ],
    selected: {selected},
    onSelectionChanged: (s) => onChanged(s.first),
  );
}
