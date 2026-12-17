import 'dart:math' as math;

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

/// A life area's badge: a rounded square in the area's colour, lit from the
/// top left, holding the area's white line glyph. [large] heads a sheet.
class AppAreaIcon extends StatelessWidget {
  const AppAreaIcon({required this.area, this.large = false, super.key});
  final LifeArea area;
  final bool large;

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
    final side = large ? tokens.areaBadgeLarge : tokens.iconCircle;
    final scale = side / tokens.iconCircle;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: tokens.areas.badge(area),
          borderRadius: BorderRadius.circular(tokens.areaBadgeRadius * scale),
          boxShadow: tokens.areas.badgeShadow(area),
        ),
        child: SizedBox.square(
          dimension: side,
          child: Center(
            child: IconTheme(
              data: IconThemeData(
                size: tokens.areaBadgeGlyph * scale,
                color: tokens.areas.onBadge,
              ),
              child: AppGlyphIcon(glyphOf(area), weight: 1.15),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small ring of an area's progress ([value] clamped to 0–1): the area's
/// strong tone faint as the track and solid as the fill from twelve o'clock.
class AppProgressRing extends StatelessWidget {
  const AppProgressRing({required this.value, required this.area, super.key});
  final double value;
  final LifeArea area;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: tokens.areaRing,
        child: CustomPaint(
          painter: _RingPainter(
            value: value.clamp(0, 1),
            track: tokens.areas.of(area).withValues(alpha: 0.16),
            fill: tokens.areas.of(area),
            stroke: tokens.areaRingStroke,
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.track,
    required this.fill,
    required this.stroke,
  });
  final double value;
  final Color track;
  final Color fill;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - stroke / 2;
    final c = size.center(Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, paint..color = track);
    if (value <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * value,
      false,
      paint..color = fill,
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.value != value ||
      o.track != track ||
      o.fill != fill ||
      o.stroke != stroke;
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
