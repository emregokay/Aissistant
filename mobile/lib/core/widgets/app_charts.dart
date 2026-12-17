import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/life_area.dart';

// Goal charts. They take values and a life area, never a colour: an area
// names its pastel, no area means ink. Painted once, without an entrance
// animation (the screen's one motion moment stays the open area), and
// hidden from VoiceOver: the card around a chart says its numbers.

/// An open arc (the bottom left open) filled left to right by [segments],
/// each in its area's colour, over a neutral track of [total]. [child]
/// sits inside the arc, on its baseline.
class AppGauge extends StatelessWidget {
  const AppGauge({
    required this.segments,
    required this.total,
    required this.child,
    super.key,
  });

  final List<(LifeArea, num)> segments;
  final num total;
  final Widget child;

  /// The arc runs from 180° to 360° (a half circle).
  static const double _start = math.pi;
  static const double _sweep = math.pi;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final stroke = tokens.gaugeStroke;
    return LayoutBuilder(
      builder: (context, c) {
        final diameter = math.min(c.maxWidth, tokens.gaugeDiameter);
        final radius = (diameter - stroke) / 2;
        final fills = <_Arc>[];
        if (total > 0) {
          var from = 0.0;
          for (final (area, value) in segments) {
            if (value <= 0) continue;
            final to = math.min<double>(1, from + value / total);
            fills.add(_Arc(from, to, tokens.areas.of(area)));
            from = to;
          }
        }
        final arcHeight = radius + stroke;
        // The arc keeps its size; [child] sits on its baseline and may grow
        // the box downwards (large text) instead of overflowing it.
        return SizedBox(
          width: diameter,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                right: 0,
                height: arcHeight,
                child: ExcludeSemantics(
                  child: CustomPaint(
                    painter: _ArcPainter(
                      center: Offset(diameter / 2, radius + stroke / 2),
                      radius: radius,
                      start: _start,
                      sweep: _sweep,
                      stroke: stroke,
                      gap: tokens.chartGap,
                      track: tokens.chrome.chartTrack,
                      arcs: fills,
                      closed: false,
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: diameter,
                  minHeight: arcHeight,
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: stroke * 2),
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A full ring split into [target] equal segments; the first [done] are
/// filled in the area's colour. [child] sits in the middle.
class AppSegmentRing extends StatelessWidget {
  const AppSegmentRing({
    required this.area,
    required this.done,
    required this.target,
    required this.child,
    super.key,
  });

  final LifeArea area;
  final int done;
  final int target;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final size = tokens.segmentRing;
    final stroke = tokens.chartStroke;
    final n = math.max(1, math.max(target, done));
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: _ArcPainter(
                  center: Offset(size / 2, size / 2),
                  radius: (size - stroke) / 2,
                  start: -math.pi / 2,
                  sweep: 2 * math.pi,
                  stroke: stroke,
                  gap: tokens.chartGap,
                  track: null,
                  closed: true,
                  arcs: [
                    for (var i = 0; i < n; i++)
                      _Arc(
                        i / n,
                        (i + 1) / n,
                        i < done
                            ? tokens.areas.of(area)
                            : tokens.areas.tint(area),
                      ),
                  ],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Concentric progress rings for one area, outermost first; each value is
/// a share of its target (clamped to one full turn). Use [colorOf] for a
/// matching key dot.
class AppRings extends StatelessWidget {
  const AppRings({
    required this.area,
    required this.values,
    required this.child,
    super.key,
  });

  final LifeArea area;
  final List<double> values;
  final Widget child;

  /// The colour of ring [index] (0 = outermost).
  static Color colorOf(BuildContext context, LifeArea area, int index) {
    final strong = context.tokens.areas.of(area);
    return index == 0 ? strong : strong.withValues(alpha: 0.5);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final size = tokens.ringChart;
    final stroke = tokens.chartStroke;
    final track = tokens.areas.tint(area);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: _RingsPainter(
                  values: values,
                  colors: [
                    for (var i = 0; i < values.length; i++)
                      colorOf(context, area, i),
                  ],
                  track: track,
                  stroke: stroke,
                  gap: tokens.chartGap,
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// One column: [value] filled over a track of [capacity] (the goal or the
/// plan; 0 = no track). [emphasized] marks today.
final class AppColumn {
  const AppColumn({
    required this.label,
    required this.value,
    this.capacity = 0,
    this.emphasized = false,
  });
  final String label;
  final num value;
  final num capacity;
  final bool emphasized;
}

/// Columns over a shared scale with their labels below; filled in the
/// area's colour, or ink when [area] is null.
class AppColumnChart extends StatelessWidget {
  const AppColumnChart({required this.columns, this.area, super.key});

  final List<AppColumn> columns;
  final LifeArea? area;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final a = area;
    final muted = context.colors.onSurfaceVariant;
    final label = context.text.labelSmall;
    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: tokens.columnChartHeight,
            child: CustomPaint(
              painter: _ColumnsPainter(
                columns: columns,
                fill: a == null ? context.colors.onSurface : tokens.areas.of(a),
                track: a == null
                    ? tokens.chrome.chartTrack
                    : tokens.areas.tint(a),
                maxBar: tokens.space.lg,
              ),
            ),
          ),
          SizedBox(height: tokens.space.sm),
          Row(
            children: [
              for (final c in columns)
                Expanded(
                  child: Text(
                    c.label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: c.emphasized
                        ? label?.copyWith(
                            color: context.colors.onSurface,
                            fontWeight: FontWeight.w700,
                          )
                        : label?.copyWith(
                            color: muted,
                            fontWeight: FontWeight.w500,
                          ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A smooth line through [values] with a soft fill below and a dot on the
/// last one. [at] places each value along the width (0–1); evenly spaced
/// when null. Needs at least two values.
class AppLineChart extends StatelessWidget {
  const AppLineChart({
    required this.values,
    required this.area,
    this.at,
    super.key,
  });

  final List<double> values;
  final List<double>? at;
  final LifeArea area;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ExcludeSemantics(
      child: SizedBox(
        height: tokens.lineChartHeight,
        width: double.infinity,
        child: CustomPaint(
          painter: _LinePainter(
            values: values,
            at: at,
            color: tokens.areas.of(area),
            halo: context.style.surfaceOverlay,
            stroke: tokens.chartLine,
            dot: tokens.chartDot,
          ),
        ),
      ),
    );
  }
}

// ── painters ────────────────────────────────────────────────────────────

/// A span of an arc as shares (0–1) of its sweep.
final class _Arc {
  const _Arc(this.from, this.to, this.color);
  final double from;
  final double to;
  final Color color;
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({
    required this.center,
    required this.radius,
    required this.start,
    required this.sweep,
    required this.stroke,
    required this.gap,
    required this.track,
    required this.arcs,
    required this.closed,
  });

  final Offset center;
  final double radius;
  final double start;
  final double sweep;
  final double stroke;
  final double gap;
  final Color? track;
  final List<_Arc> arcs;

  /// A full ring: every arc keeps a gap on both ends.
  final bool closed;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final t = track;
    if (t != null) canvas.drawArc(rect, start, sweep, false, paint..color = t);
    // Round caps reach stroke/2 past an arc's end; pull the inner ends
    // back so neighbours keep a visible [gap].
    final trim = (gap + stroke) / 2 / radius;
    for (var i = 0; i < arcs.length; i++) {
      final a = arcs[i];
      var from = start + sweep * a.from;
      var to = start + sweep * a.to;
      if (closed || i > 0) from += trim;
      if (closed || i < arcs.length - 1) to -= trim;
      // Too short for its caps: a dot at the span's middle.
      if (to <= from) from = to = (from + to) / 2;
      canvas.drawArc(
        rect,
        from,
        math.max(to - from, 0.0001),
        false,
        paint..color = a.color,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcPainter o) =>
      o.radius != radius ||
      o.track != track ||
      o.arcs.length != arcs.length ||
      [
        for (var i = 0; i < arcs.length; i++)
          arcs[i].from != o.arcs[i].from ||
              arcs[i].to != o.arcs[i].to ||
              arcs[i].color != o.arcs[i].color,
      ].any((changed) => changed);
}

class _RingsPainter extends CustomPainter {
  _RingsPainter({
    required this.values,
    required this.colors,
    required this.track,
    required this.stroke,
    required this.gap,
  });

  final List<double> values;
  final List<Color> colors;
  final Color track;
  final double stroke;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < values.length; i++) {
      final r = size.shortestSide / 2 - stroke / 2 - i * (stroke + gap);
      if (r <= stroke / 2) break;
      canvas.drawCircle(center, r, paint..color = track);
      final v = values[i].clamp(0.0, 1.0);
      if (v <= 0) continue;
      final rect = Rect.fromCircle(center: center, radius: r);
      if (v >= 1) {
        canvas.drawCircle(center, r, paint..color = colors[i]);
      } else {
        canvas.drawArc(
          rect,
          -math.pi / 2,
          2 * math.pi * v,
          false,
          paint..color = colors[i],
        );
      }
    }
  }

  @override
  bool shouldRepaint(_RingsPainter o) =>
      o.track != track ||
      o.values.length != values.length ||
      [
        for (var i = 0; i < values.length; i++)
          o.values[i] != values[i] || o.colors[i] != colors[i],
      ].any((changed) => changed);
}

class _ColumnsPainter extends CustomPainter {
  _ColumnsPainter({
    required this.columns,
    required this.fill,
    required this.track,
    required this.maxBar,
  });

  final List<AppColumn> columns;
  final Color fill;
  final Color track;
  final double maxBar;

  @override
  void paint(Canvas canvas, Size size) {
    if (columns.isEmpty) return;
    final top = columns.fold<num>(
      0,
      (m, c) => math.max(m, math.max(c.value, c.capacity)),
    );
    final slot = size.width / columns.length;
    final w = math.min(slot * 0.42, maxBar);
    final scale = top <= 0 ? 0.0 : size.height / top;
    final r = Radius.circular(w / 2);

    RRect bar(double cx, double h) => RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - w / 2, size.height - h, w, h),
      r,
    );

    for (var i = 0; i < columns.length; i++) {
      final c = columns[i];
      final cx = slot * (i + 0.5);
      if (c.capacity > 0) {
        canvas.drawRRect(
          bar(cx, math.max(c.capacity * scale, w)),
          Paint()..color = track,
        );
      }
      if (c.value > 0) {
        canvas.drawRRect(
          bar(cx, math.max(c.value * scale, w)),
          Paint()..color = fill,
        );
      } else if (c.capacity <= 0) {
        // Nothing planned, nothing done: a dot keeps the day on the axis.
        canvas.drawCircle(
          Offset(cx, size.height - w / 2),
          w / 4,
          Paint()..color = track,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ColumnsPainter o) =>
      o.fill != fill ||
      o.track != track ||
      o.columns.length != columns.length ||
      [
        for (var i = 0; i < columns.length; i++)
          o.columns[i].value != columns[i].value ||
              o.columns[i].capacity != columns[i].capacity,
      ].any((changed) => changed);
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.values,
    required this.at,
    required this.color,
    required this.halo,
    required this.stroke,
    required this.dot,
  });

  final List<double> values;
  final List<double>? at;
  final Color color;
  final Color halo;
  final double stroke;
  final double dot;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final lo = values.reduce(math.min);
    final hi = values.reduce(math.max);
    // At least 1 unit of range, so a flat week does not look like a cliff.
    final range = math.max<double>(hi - lo, 1);
    final mid = (hi + lo) / 2;
    final pad = dot;
    final h = size.height - pad * 2;
    final w = size.width - pad * 2;
    final xs = at;
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(
          pad + w * (xs == null ? i / (values.length - 1) : xs[i]),
          pad + h * (0.5 - (values[i] - mid) / range),
        ),
    ];

    final line = _monotone(points);
    final area = Path.from(line)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas
      ..drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      )
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      )
      ..drawCircle(points.last, dot / 2 + stroke, Paint()..color = halo)
      ..drawCircle(points.last, dot / 2, Paint()..color = color);
  }

  /// A monotone cubic (Fritsch–Carlson) through [p]: smooth, and never
  /// overshoots a reading the way a plain spline does.
  static Path _monotone(List<Offset> p) {
    final n = p.length;
    final d = <double>[];
    for (var i = 0; i < n - 1; i++) {
      final w = p[i + 1].dx - p[i].dx;
      d.add(w > 0 ? (p[i + 1].dy - p[i].dy) / w : 0);
    }
    final m = <double>[d.first];
    for (var i = 1; i < n - 1; i++) {
      m.add(d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2);
    }
    m.add(d.last);
    for (var i = 0; i < n - 1; i++) {
      if (d[i] == 0) {
        m[i] = 0;
        m[i + 1] = 0;
        continue;
      }
      final a = m[i] / d[i];
      final b = m[i + 1] / d[i];
      final h = a * a + b * b;
      if (h > 9) {
        final t = 3 / math.sqrt(h);
        m[i] = t * a * d[i];
        m[i + 1] = t * b * d[i];
      }
    }
    final path = Path()..moveTo(p.first.dx, p.first.dy);
    for (var i = 0; i < n - 1; i++) {
      final h = (p[i + 1].dx - p[i].dx) / 3;
      if (h <= 0) {
        path.lineTo(p[i + 1].dx, p[i + 1].dy);
        continue;
      }
      path.cubicTo(
        p[i].dx + h,
        p[i].dy + m[i] * h,
        p[i + 1].dx - h,
        p[i + 1].dy - m[i + 1] * h,
        p[i + 1].dx,
        p[i + 1].dy,
      );
    }
    return path;
  }

  @override
  bool shouldRepaint(_LinePainter o) =>
      o.color != color ||
      o.halo != halo ||
      o.values.length != values.length ||
      o.at?.length != at?.length ||
      [
        for (var i = 0; i < values.length; i++)
          o.values[i] != values[i] || o.at?[i] != at?[i],
      ].any((changed) => changed);
}
