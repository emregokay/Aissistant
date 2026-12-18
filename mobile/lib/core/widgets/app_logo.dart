import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_assets.dart';
import 'package:planlayici/core/theme/theme_context.dart';

/// The brand mark as an app-icon tile: the logo's own off-white square with
/// rounded corners and the card shadow, so it reads the same on the light
/// and the dark ground. [large] heads the sign-in screen. Decorative unless
/// a [semanticLabel] is given.
class AppLogo extends StatelessWidget {
  const AppLogo({this.large = false, this.semanticLabel, super.key});
  final bool large;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final side = large ? tokens.logoLarge : tokens.logoSmall;
    final radius = BorderRadius.circular(side * tokens.logoCornerRatio);
    final tile = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: context.style.shadow3,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Image.asset(
          AppAssets.logo,
          width: side,
          height: side,
          fit: BoxFit.cover,
          cacheWidth: (side * MediaQuery.devicePixelRatioOf(context)).round(),
        ),
      ),
    );
    final label = semanticLabel;
    return label == null
        ? ExcludeSemantics(child: tile)
        : Semantics(
            image: true,
            label: label,
            child: ExcludeSemantics(child: tile),
          );
  }
}
