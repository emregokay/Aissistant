import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/core/widgets/app_glyph.dart';

/// The ground of every screen: warm off-white (graphite in dark) with three
/// soft colour blobs painted behind the content. Painted, never blurred.
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens.chrome;
    return CustomPaint(
      painter: _BlobPainter(
        ground: context.style.surface1,
        peach: c.blobPeach,
        rose: c.blobRose,
        blue: c.blobBlue,
      ),
      child: RepaintBoundary(child: child),
    );
  }
}

class _BlobPainter extends CustomPainter {
  _BlobPainter({
    required this.ground,
    required this.peach,
    required this.rose,
    required this.blue,
  });
  final Color ground;
  final Color peach;
  final Color rose;
  final Color blue;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    final w = size.width;
    void blob(Offset c, double r, Color color) {
      final rect = Rect.fromCircle(center: c, radius: r);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color,
              color.withValues(alpha: color.a * 0.45),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.5, 1],
          ).createShader(rect),
      );
    }

    blob(Offset(w * 0.05, w * 0.02), w * 0.9, peach);
    blob(Offset(w * 0.98, w * 0.3), w * 0.75, rose);
    blob(Offset(w * 0.9, w * 1.15), w * 0.85, blue);
  }

  @override
  bool shouldRepaint(_BlobPainter o) =>
      o.ground != ground ||
      o.peach != peach ||
      o.rose != rose ||
      o.blue != blue;
}

/// A glass card: translucent white (graphite in dark), large radius, a light
/// hairline edge and a wide soft shadow.
class AppCard extends StatelessWidget {
  const AppCard({required this.child, this.onTap, super.key});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final radius = style.cardRadius;
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: radius, boxShadow: style.shadow3),
      child: Material(
        color: style.surface2,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: context.tokens.chrome.cardEdge),
        ),
        child: onTap == null ? child : InkWell(onTap: onTap, child: child),
      ),
    );
  }
}

/// A life area's duotone glyph in its soft pastel circle.
class AppAreaIcon extends StatelessWidget {
  const AppAreaIcon({required this.area, super.key});
  final LifeArea area;

  static AppGlyph glyphOf(LifeArea a) => switch (a) {
    LifeArea.work => AppGlyph.work,
    LifeArea.course => AppGlyph.course,
    LifeArea.gym => AppGlyph.gym,
    LifeArea.nutrition => AppGlyph.nutrition,
    LifeArea.personal => AppGlyph.personal,
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.areas.tint(area),
          shape: BoxShape.circle,
        ),
        child: SizedBox.square(
          dimension: tokens.iconCircle,
          child: Center(
            child: IconTheme(
              data: IconThemeData(
                size: tokens.areaGlyph,
                color: tokens.areas.of(area),
              ),
              child: AppGlyphIcon(glyphOf(area), duotone: true),
            ),
          ),
        ),
      ),
    );
  }
}

/// A thin progress bar in an area's pastel; [value] is clamped to 0–1.
class AppProgressBar extends StatelessWidget {
  const AppProgressBar({required this.value, required this.area, super.key});
  final double value;
  final LifeArea area;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = BorderRadius.circular(tokens.progressHeight);
    return ExcludeSemantics(
      child: SizedBox(
        height: tokens.progressHeight,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.areas.tint(area),
            borderRadius: radius,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: value.clamp(0, 1),
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.areas.of(area),
                  borderRadius: radius,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A round glass icon button (44 pt) for a screen's own actions; app bar
/// buttons share [styleOf].
class AppCircleButton extends StatelessWidget {
  const AppCircleButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    super.key,
  });
  final IconData icon;

  /// Tooltip and VoiceOver label.
  final String label;
  final VoidCallback onPressed;

  static ButtonStyle styleOf(BuildContext context) {
    final tokens = context.tokens;
    return IconButton.styleFrom(
      backgroundColor: context.style.surface2,
      foregroundColor: context.colors.onSurface,
      fixedSize: Size.square(tokens.iconCircle),
      iconSize: tokens.iconGlyph,
      shape: CircleBorder(side: BorderSide(color: tokens.chrome.cardEdge)),
    );
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    style: styleOf(context),
    icon: Icon(icon),
  );
}
