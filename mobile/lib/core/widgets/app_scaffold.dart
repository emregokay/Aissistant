import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/widgets/app_card.dart';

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
  Widget build(BuildContext context) {
    // A pushed page gets a small centred title; a tab root the large one.
    final pushed = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    return AppBackdrop(
      child: Scaffold(
        appBar: title == null
            ? null
            : _GlassButtons(
                child: AppBar(
                  title: Text(title!),
                  actions: actions,
                  leading: leading,
                  centerTitle: pushed,
                  // The round back button sits on the page's side inset.
                  leadingWidth:
                      context.tokens.iconCircle + context.tokens.space.lg * 2,
                  titleTextStyle: pushed
                      ? context.text.titleMedium?.copyWith(
                          color: context.colors.onSurface,
                        )
                      : null,
                  actionsPadding: EdgeInsets.only(
                    right: context.tokens.space.lg,
                  ),
                ),
              ),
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
      ),
    );
  }
}

/// App bar buttons (back, actions) as round glass buttons.
class _GlassButtons extends StatelessWidget implements PreferredSizeWidget {
  const _GlassButtons({required this.child});
  final AppBar child;

  @override
  Size get preferredSize => child.preferredSize;

  @override
  Widget build(BuildContext context) {
    return IconButtonTheme(
      data: IconButtonThemeData(style: AppCircleButton.styleOf(context)),
      child: child,
    );
  }
}
