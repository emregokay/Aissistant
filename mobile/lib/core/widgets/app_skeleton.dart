import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_motion.dart';

/// Shows [child] once loaded; while loading, nothing for
/// `AppMotion.skeletonDelay` (fast local reads never flash), then a spinner.
class AppSkeleton extends StatefulWidget {
  const AppSkeleton({required this.loading, required this.child, super.key});

  final bool loading;
  final Widget child;

  @override
  State<AppSkeleton> createState() => _AppSkeletonState();
}

class _AppSkeletonState extends State<AppSkeleton> {
  Timer? _timer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(AppMotion.skeletonDelay, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.loading) return widget.child;
    if (!_visible) return const SizedBox.shrink();
    return const Center(child: CircularProgressIndicator.adaptive());
  }
}
