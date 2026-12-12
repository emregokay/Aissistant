import 'package:material_ui/material_ui.dart';

/// Pull-to-refresh around a screen's one scroll view.
class AppRefresh extends StatelessWidget {
  const AppRefresh({required this.onRefresh, required this.child, super.key});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      RefreshIndicator.adaptive(onRefresh: onRefresh, child: child);
}
