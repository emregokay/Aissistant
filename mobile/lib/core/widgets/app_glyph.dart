import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The app's own icon set, drawn in code on a 24-unit grid.
///
/// Two styles: [AppGlyphIcon.duotone] (a soft base shape under a solid key
/// shape, with real cut-outs) for selected tabs and area icons, and the
/// line style (1.7-unit rounded strokes) for idle tabs.
enum AppGlyph {
  week,
  tasks,
  today,
  gym,
  more,
  work,
  course,
  nutrition,
  personal,
}

/// Paints an [AppGlyph] in the ambient [IconTheme] colour and size, like
/// [Icon]; it takes no colour of its own.
class AppGlyphIcon extends StatelessWidget {
  const AppGlyphIcon(
    this.glyph, {
    this.duotone = false,
    this.weight = 1,
    super.key,
  });

  final AppGlyph glyph;
  final bool duotone;

  /// Line-style stroke multiplier (1 = the 1.7-unit tab weight).
  final double weight;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = theme.size ?? 24;
    final color = theme.color ?? Theme.of(context).colorScheme.onSurface;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _GlyphPainter(
            _Spec.of(glyph),
            color,
            duotone: duotone,
            weight: weight,
          ),
        ),
      ),
    );
  }
}

const double _line = 1.7;

/// Share of the colour the soft base shape keeps.
const double _soft = 0.36;

final class _Op {
  _Op.fill(this.path, {this.clipOut}) : width = 0;
  _Op.stroke(this.path, {this.width = _line, this.clipOut});

  final Path path;
  final double width;

  /// Area this op never paints into (keeps a gap around a key shape).
  final Path? clipOut;
}

final class _Spec {
  _Spec({
    required this.base,
    required this.key,
    required this.outline,
    this.cuts = const [],
  });

  /// Soft layer of the duotone style.
  final List<_Op> base;

  /// Solid layer of the duotone style.
  final List<_Op> key;

  /// Cleared out of the solid layer (a tick in a card, a gap round a clasp).
  final List<_Op> cuts;

  /// The line style.
  final List<_Op> outline;

  static final Map<AppGlyph, _Spec> _cache = {};

  static _Spec of(AppGlyph g) => _cache.putIfAbsent(g, () => _build(g));

  static _Spec _build(AppGlyph g) => switch (g) {
    AppGlyph.week => _week(),
    AppGlyph.tasks => _tasks(),
    AppGlyph.today => _today(),
    AppGlyph.gym => _gym(),
    AppGlyph.more => _more(),
    AppGlyph.work => _work(),
    AppGlyph.course => _course(),
    AppGlyph.nutrition => _nutrition(),
    AppGlyph.personal => _personal(),
  };
}

// ---------------------------------------------------------------- geometry

Path _rr(double x, double y, double w, double h, double r) => Path()
  ..addRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
  );

Path _circle(double cx, double cy, double r) =>
    Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));

Path _poly(List<Offset> pts, {bool close = false}) {
  final p = Path()..moveTo(pts.first.dx, pts.first.dy);
  for (final o in pts.skip(1)) {
    p.lineTo(o.dx, o.dy);
  }
  if (close) p.close();
  return p;
}

Path _join(List<Path> paths) {
  final p = Path();
  for (final q in paths) {
    p.addPath(q, Offset.zero);
  }
  return p;
}

Path _and(Path a, Path b) => Path.combine(PathOperation.intersect, a, b);

Path _minus(Path a, Path b) => Path.combine(PathOperation.difference, a, b);

/// A horizontal band across the whole grid.
Path _band(double top, double bottom) =>
    Path()..addRect(Rect.fromLTRB(-2, top, 26, bottom));

// ------------------------------------------------------------------ glyphs

/// Hafta: a calendar whose header and today's cell are solid.
_Spec _week() {
  final body = _rr(3, 4.5, 18, 16.5, 4.5);
  final rings = _join([
    _rr(7, 2.3, 2.2, 5.2, 1.1),
    _rr(14.8, 2.3, 2.2, 5.2, 1.1),
  ]);
  final day = _rr(13, 13, 4.5, 4.5, 1.5);
  return _Spec(
    base: [_Op.fill(body)],
    key: [_Op.fill(_and(body, _band(-2, 10))), _Op.fill(rings), _Op.fill(day)],
    cuts: [
      _Op.stroke(
        _poly([const Offset(3, 10), const Offset(21, 10)]),
        width: 0.9,
      ),
    ],
    outline: [
      _Op.stroke(body),
      _Op.stroke(_poly([const Offset(3, 9.6), const Offset(21, 9.6)])),
      _Op.stroke(_poly([const Offset(8.1, 2.4), const Offset(8.1, 6.4)])),
      _Op.stroke(_poly([const Offset(15.9, 2.4), const Offset(15.9, 6.4)])),
      _Op.fill(_rr(13.2, 13.2, 4.1, 4.1, 1.3)),
    ],
  );
}

/// Görevler: two stacked cards, the front one ticked (Bugün's card stacks).
_Spec _tasks() {
  final back = _rr(6.5, 2.5, 14.5, 13.5, 4);
  final front = _rr(3, 7.5, 14.5, 14, 4);
  final halo = _rr(1.5, 6, 17.5, 17, 5.3);
  final tick = _poly([
    const Offset(6.7, 14.6),
    const Offset(9.3, 17.1),
    const Offset(14, 12.2),
  ]);
  return _Spec(
    base: [_Op.fill(_minus(back, halo))],
    key: [_Op.fill(front)],
    cuts: [_Op.stroke(tick, width: 2.1)],
    outline: [
      _Op.stroke(back, clipOut: halo),
      _Op.stroke(front),
      _Op.stroke(tick),
    ],
  );
}

/// Bugün: a sun; long and short rays alternate around a solid disc.
_Spec _today() {
  List<Path> rays(double from, double long, double short) => [
    for (var i = 0; i < 8; i++)
      () {
        final a = i * math.pi / 4 - math.pi / 2;
        final to = i.isEven ? long : short;
        return _poly([
          Offset(12 + from * math.cos(a), 12 + from * math.sin(a)),
          Offset(12 + to * math.cos(a), 12 + to * math.sin(a)),
        ]);
      }(),
  ];
  return _Spec(
    base: [for (final r in rays(7.6, 10.4, 9.4)) _Op.stroke(r, width: 2.2)],
    key: [_Op.fill(_circle(12, 12, 4.8))],
    outline: [
      _Op.stroke(_circle(12, 12, 4.2)),
      for (final r in rays(7.4, 10.2, 9.2)) _Op.stroke(r),
    ],
  );
}

/// Spor: a dumbbell; solid plates on a soft bar.
_Spec _gym() {
  final plates = [
    _rr(2.4, 8.2, 2.2, 7.6, 1.1),
    _rr(5.6, 5.4, 3.8, 13.2, 1.9),
    _rr(14.6, 5.4, 3.8, 13.2, 1.9),
    _rr(19.4, 8.2, 2.2, 7.6, 1.1),
  ];
  return _Spec(
    base: [_Op.fill(_rr(1.2, 10.9, 21.6, 2.2, 1.1))],
    key: [_Op.fill(_join(plates))],
    outline: [
      _Op.stroke(_rr(1.9, 8.6, 2, 6.8, 1)),
      _Op.stroke(_rr(5.9, 5.6, 3.2, 12.8, 1.6)),
      _Op.stroke(_rr(14.9, 5.6, 3.2, 12.8, 1.6)),
      _Op.stroke(_rr(20.1, 8.6, 2, 6.8, 1)),
      _Op.stroke(_poly([const Offset(9.1, 12), const Offset(14.9, 12)])),
    ],
  );
}

/// Daha fazla: three tiles and a circle.
_Spec _more() {
  final tiles = [
    _rr(3, 3, 7.6, 7.6, 2.4),
    _rr(13.4, 3, 7.6, 7.6, 2.4),
    _rr(3, 13.4, 7.6, 7.6, 2.4),
  ];
  final dot = _circle(17.2, 17.2, 4);
  return _Spec(
    base: [_Op.fill(_join(tiles))],
    key: [_Op.fill(dot)],
    outline: [
      for (final p in tiles) _Op.stroke(p),
      _Op.stroke(_circle(17.2, 17.2, 3.8)),
    ],
  );
}

/// İş: a briefcase; handle, band and clasp solid.
_Spec _work() {
  final body = _rr(2.5, 7, 19, 13.5, 4);
  final handle = _minus(_rr(8, 3, 8, 6, 2.2), _rr(9.9, 4.9, 4.2, 4.2, 0.9));
  final band = _and(body, _band(11.7, 14.1));
  final clasp = _rr(10.2, 10.2, 3.6, 5.4, 1.4);
  return _Spec(
    base: [_Op.fill(body)],
    key: [_Op.fill(handle), _Op.fill(band), _Op.fill(clasp)],
    outline: [
      _Op.stroke(body),
      _Op.stroke(_rr(8.6, 3.5, 6.8, 3.5, 1.5), clipOut: _band(7, 26)),
      _Op.stroke(_poly([const Offset(2.5, 12.9), const Offset(21.5, 12.9)])),
      _Op.fill(_rr(10.4, 11, 3.2, 3.8, 1.1)),
    ],
  );
}

/// Ders: a mortarboard with its tassel.
_Spec _course() {
  final top = _poly([
    const Offset(12, 3.5),
    const Offset(22.5, 8.8),
    const Offset(12, 14.1),
    const Offset(1.5, 8.8),
  ], close: true);
  final halo = _poly([
    const Offset(12, 1.6),
    const Offset(25.5, 8.8),
    const Offset(12, 16),
    const Offset(-1.5, 8.8),
  ], close: true);
  final cap = Path()
    ..moveTo(6, 10.6)
    ..lineTo(6, 15.6)
    ..quadraticBezierTo(12, 20.4, 18, 15.6)
    ..lineTo(18, 10.6)
    ..close();
  final string = _poly([const Offset(20.4, 9.8), const Offset(20.4, 14.4)]);
  return _Spec(
    base: [_Op.fill(cap, clipOut: halo)],
    key: [
      _Op.fill(top),
      _Op.stroke(top, width: 1.4),
      _Op.stroke(string, width: 1.6),
      _Op.fill(_circle(20.4, 15.6, 1.6)),
    ],
    outline: [
      _Op.stroke(top),
      _Op.stroke(cap, clipOut: halo),
      _Op.stroke(string),
      _Op.fill(_circle(20.4, 15.8, 1.4)),
    ],
  );
}

/// Beslenme: a bowl with a sprout.
_Spec _nutrition() {
  final bowl = Path()
    ..addArc(
      Rect.fromCenter(center: const Offset(12, 12), width: 19, height: 16),
      0,
      math.pi,
    )
    ..close();
  final rim = _rr(1.8, 10.8, 20.4, 2.6, 1.3);
  final stem = _poly([const Offset(12, 11), const Offset(12, 7)]);
  final right = Path()
    ..moveTo(12, 7.6)
    ..quadraticBezierTo(12.4, 2.6, 18.6, 2.8)
    ..quadraticBezierTo(18.4, 7.8, 12, 7.6)
    ..close();
  final left = Path()
    ..moveTo(12, 8.6)
    ..quadraticBezierTo(11.4, 4.8, 6.6, 4.9)
    ..quadraticBezierTo(6.8, 8.6, 12, 8.6)
    ..close();
  return _Spec(
    base: [_Op.fill(bowl)],
    key: [
      _Op.fill(rim),
      _Op.stroke(stem, width: 1.8),
      _Op.fill(right),
      _Op.fill(left),
    ],
    outline: [
      _Op.stroke(bowl),
      _Op.stroke(stem),
      _Op.stroke(right),
      _Op.stroke(left),
    ],
  );
}

/// Kişisel: a person and a small sparkle.
_Spec _personal() {
  final head = _circle(11, 7.6, 4);
  final body = _and(_rr(3, 13.4, 16, 11, 7), _band(-2, 21));
  final halo = _circle(11, 7.6, 5.6);
  const s = Offset(19.4, 4.4);
  const k = 2.7;
  final spark = Path()
    ..moveTo(s.dx, s.dy - k)
    ..quadraticBezierTo(s.dx, s.dy, s.dx + k, s.dy)
    ..quadraticBezierTo(s.dx, s.dy, s.dx, s.dy + k)
    ..quadraticBezierTo(s.dx, s.dy, s.dx - k, s.dy)
    ..quadraticBezierTo(s.dx, s.dy, s.dx, s.dy - k)
    ..close();
  return _Spec(
    base: [_Op.fill(body, clipOut: halo)],
    key: [_Op.fill(head), _Op.fill(spark)],
    outline: [
      _Op.stroke(_circle(11, 7.6, 3.6)),
      _Op.stroke(_and(_rr(3.4, 14, 15.2, 11, 6.6), _band(-2, 20.6))),
      _Op.fill(spark),
    ],
  );
}

// ----------------------------------------------------------------- painter

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(
    this.spec,
    this.color, {
    required this.duotone,
    required this.weight,
  });
  final _Spec spec;
  final Color color;
  final bool duotone;
  final double weight;

  static final Path _everything = Path()
    ..addRect(const Rect.fromLTRB(-4, -4, 28, 28));

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 24);
    if (duotone) {
      final soft = color.withValues(alpha: color.a * _soft);
      for (final op in spec.base) {
        _draw(canvas, op, Paint()..color = soft);
      }
      canvas.saveLayer(const Rect.fromLTRB(-4, -4, 28, 28), Paint());
      for (final op in spec.key) {
        _draw(canvas, op, Paint()..color = color);
      }
      for (final op in spec.cuts) {
        _draw(canvas, op, Paint()..blendMode = BlendMode.clear);
      }
      canvas.restore();
    } else {
      for (final op in spec.outline) {
        _draw(canvas, op, Paint()..color = color);
      }
    }
    canvas.restore();
  }

  void _draw(Canvas canvas, _Op op, Paint paint) {
    if (op.width > 0) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = duotone ? op.width : op.width * weight
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
    }
    final clip = op.clipOut;
    if (clip == null) {
      canvas.drawPath(op.path, paint);
      return;
    }
    canvas
      ..save()
      ..clipPath(_minus(_everything, clip))
      ..drawPath(op.path, paint)
      ..restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter o) =>
      o.spec != spec ||
      o.color != color ||
      o.duotone != duotone ||
      o.weight != weight;
}
