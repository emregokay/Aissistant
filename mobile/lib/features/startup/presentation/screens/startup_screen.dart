import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/widgets/widgets.dart';

/// Splash gate: resolves the session once; the router guard then leaves.
class StartupScreen extends StatefulWidget {
  const StartupScreen({required this.onStart, super.key});

  final Future<void> Function() onStart;

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.onStart());
  }

  @override
  Widget build(BuildContext context) =>
      const AppScaffold(body: Center(child: FlutterLogo()));
}
