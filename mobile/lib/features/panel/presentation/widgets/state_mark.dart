import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';

/// The printed state vocabulary of a block or task: open ring, filled (ok
/// or done), half (did something else), struck (skipped). A 48 dp target
/// when tappable.
enum MarkState { open, done, other, skipped }

class StateMark extends StatelessWidget {
  const StateMark({
    required this.state,
    required this.color,
    required this.label,
    this.onTap,
    super.key,
  });

  final MarkState state;

  /// The area colour the mark is drawn in.
  final Color color;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final size = context.tokens.iconMd - 2;
    final mark = CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(
        state,
        color,
        context.colors.onSurfaceVariant,
        context.style.surface2,
      ),
    );
    return Semantics(
      label: label,
      button: onTap != null,
      checked: state == MarkState.done,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: context.tokens.minTapTarget,
        child: onTap == null
            ? Center(child: mark)
            : InkResponse(
                onTap: onTap,
                radius: context.tokens.minTapTarget / 2,
                child: Center(child: mark),
              ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.state, this.color, this.muted, this.ground);
  final MarkState state;
  final Color color;
  final Color muted;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 1.5;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    switch (state) {
      case MarkState.open:
        canvas.drawCircle(c, r, stroke..color = color);
      case MarkState.done:
        canvas.drawCircle(c, r + 1, Paint()..color = color);
        final tick = Path()
          ..moveTo(c.dx - r * 0.42, c.dy + r * 0.02)
          ..lineTo(c.dx - r * 0.1, c.dy + r * 0.34)
          ..lineTo(c.dx + r * 0.46, c.dy - r * 0.3);
        canvas.drawPath(
          tick,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = ground,
        );
      case MarkState.other:
        canvas
          ..drawCircle(c, r, stroke..color = color)
          ..drawArc(
            Rect.fromCircle(center: c, radius: r),
            -1.5708,
            3.1416,
            true,
            Paint()..color = color,
          );
      case MarkState.skipped:
        canvas
          ..drawCircle(c, r, stroke..color = muted)
          ..drawLine(
            Offset(c.dx - r, c.dy),
            Offset(c.dx + r, c.dy),
            stroke..color = muted,
          );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter o) =>
      o.state != state || o.color != color || o.ground != ground;
}
