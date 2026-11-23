import 'dart:math';
import 'dart:ui';

/// Helpers that make vector shapes look painted by hand: wobbly outlines and brush strokes.

/// Resamples every closed contour of [source] and nudges each point along its normal,
/// then rebuilds a smooth curve. Sharp corners come out softly rounded.
Path roughen(
  Path source,
  Random random, {
  double step = 6,
  double amplitude = 1,
}) {
  final out = Path();
  for (final metric in source.computeMetrics()) {
    final count = max(8, (metric.length / step).round());
    final points = <Offset>[];
    for (var i = 0; i < count; i++) {
      final tangent = metric.getTangentForOffset(metric.length * i / count);
      if (tangent == null) continue;
      final normal = Offset(-tangent.vector.dy, tangent.vector.dx);
      points.add(
        tangent.position + normal * ((random.nextDouble() * 2 - 1) * amplitude),
      );
    }
    if (points.length >= 3) out.addPath(smoothClosed(points), Offset.zero);
  }
  return out;
}

/// Closed Catmull-Rom spline through [points], expressed as cubic Béziers.
Path smoothClosed(List<Offset> points) {
  final n = points.length;
  final path = Path()..moveTo(points[0].dx, points[0].dy);
  for (var i = 0; i < n; i++) {
    final p0 = points[(i - 1 + n) % n];
    final p1 = points[i];
    final p2 = points[(i + 1) % n];
    final p3 = points[(i + 2) % n];
    final c1 = p1 + (p2 - p0) / 6;
    final c2 = p2 - (p3 - p1) / 6;
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
  }
  return path..close();
}

/// Short parallel strokes clipped to [clip], imitating gouache/marker texture.
void paintStrokes(
  Canvas canvas,
  Path clip,
  Random random, {
  required Color color,
  required int count,
  double length = 10,
  double width = 1.2,
  double angle = -pi / 2.6,
  double angleJitter = 0.15,
}) {
  final bounds = clip.getBounds();
  final paint = Paint()
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round;
  canvas.save();
  canvas.clipPath(clip);
  for (var i = 0; i < count; i++) {
    final start = Offset(
      bounds.left + random.nextDouble() * bounds.width,
      bounds.top + random.nextDouble() * bounds.height,
    );
    final a = angle + (random.nextDouble() * 2 - 1) * angleJitter;
    final len = length * (0.6 + random.nextDouble() * 0.8);
    canvas.drawLine(start, start + Offset(cos(a), sin(a)) * len, paint);
  }
  canvas.restore();
}

/// Fills a roughened version of [shape], optionally textures it, and outlines it.
void inked(
  Canvas canvas,
  Path shape,
  Random random, {
  required Color fill,
  Color? outline,
  double outlineWidth = 2.2,
  double amplitude = 0.8,
  double step = 5,
  Color? texture,
  int textureCount = 0,
  double textureLength = 5,
}) {
  final rough = roughen(shape, random, step: step, amplitude: amplitude);
  canvas.drawPath(rough, Paint()..color = fill);
  if (texture != null && textureCount > 0) {
    paintStrokes(
      canvas,
      rough,
      random,
      color: texture,
      count: textureCount,
      length: textureLength,
      width: 1,
    );
  }
  if (outline != null) {
    canvas.drawPath(
      rough,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = outlineWidth
        ..strokeJoin = StrokeJoin.round,
    );
  }
}
