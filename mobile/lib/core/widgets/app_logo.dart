import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_assets.dart';
import 'package:planlayici/core/theme/theme_context.dart';

/// The brand mark on its own: the coral "P" on a transparent square, no
/// tile, so it sits straight on the ground in light and dark. [large] heads
/// the sign-in screen. Decorative unless a [semanticLabel] is given.
class AppLogo extends StatelessWidget {
  const AppLogo({this.large = false, this.semanticLabel, super.key});
  final bool large;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final side = large ? tokens.logoLarge : tokens.logoSmall;
    final mark = Image.asset(
      AppAssets.logo,
      width: side,
      height: side,
      fit: BoxFit.contain,
      cacheWidth: (side * MediaQuery.devicePixelRatioOf(context)).round(),
    );
    final label = semanticLabel;
    return label == null
        ? ExcludeSemantics(child: mark)
        : Semantics(
            image: true,
            label: label,
            child: ExcludeSemantics(child: mark),
          );
  }
}
