import 'package:lucide_icons_flutter/lucide_icons_600.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/life_area.dart';

/// A round completion toggle in an area's colour: a ring when open, filled
/// with a tick when done. A 48 dp target around a 24 dp mark.
class AppCheckCircle extends StatelessWidget {
  const AppCheckCircle({
    required this.value,
    required this.area,
    required this.semanticLabel,
    required this.onTap,
    super.key,
  });

  final bool value;
  final LifeArea area;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = tokens.areas.of(area);
    final size = tokens.iconMd;
    return Semantics(
      button: true,
      checked: value,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: tokens.minTapTarget / 2,
        child: SizedBox.square(
          dimension: tokens.minTapTarget,
          child: Center(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value ? color : null,
                border: value ? null : Border.all(color: color, width: 2),
              ),
              child: value
                  ? Icon(
                      LucideIcons600.check,
                      size: tokens.iconSm,
                      color: context.colors.surface,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
