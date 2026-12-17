import 'package:material_ui/material_ui.dart';

/// The one page frame: title bar, body, optional bottom bar and banner.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    required this.body,
    this.title,
    this.actions = const [],
    this.bottomBar,
    this.banner,
    this.leading,
    super.key,
  });

  final Widget body;
  final String? title;
  final List<Widget> actions;
  final Widget? bottomBar;
  final Widget? banner;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: title == null
        ? null
        : AppBar(title: Text(title!), actions: actions, leading: leading),
    body: banner == null
        ? body
        : Column(
            children: [
              banner!,
              Expanded(child: body),
            ],
          ),
    bottomNavigationBar: bottomBar,
    // The tab bar floats: content scrolls under it; screens end with
    // [AppBottomInset].
    extendBody: bottomBar != null,
  );
}
