import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';

/// A finger holding part of the mesh: each grabbed node follows the finger's travel
/// scaled by its weight (closer nodes follow more).
class _Grab {
  _Grab(this.start);
  final Offset start;
  Offset offset = Offset.zero;
  final Map<int, double> weights = {};
  double lastBoing = 0;
}

/// Malla Sensorial: an elastic sheet of springs. Dragging stretches it, releasing lets it
/// wobble back to rest, fast moves add ripples, a palm sends a soft expanding wave.
class MeshScene extends StatefulWidget {
  const MeshScene({super.key});

  /// Target spacing between nodes, in logical px.
  static const spacing = 38.0;

  /// Radius (px) of the area a finger grabs.
  static const grabRadius = 150.0;

  static const stiffness = 55.0;
  static const coupling = 140.0;
  static const damping = 3.2;
  static const grabStiffness = 420.0;

  @override
  State<MeshScene> createState() => MeshSceneState();
}

class MeshSceneState extends State<MeshScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  final _engine = AudioEngine.instance;
  final Map<int, _Grab> _grabs = {};
  Size _size = Size.zero;
  int _cols = 0, _rows = 0;
  Float64List _dx = Float64List(0), _dy = Float64List(0);
  Float64List _vx = Float64List(0), _vy = Float64List(0);
  double _time = 0;

  /// Largest node displacement right now (for tests and visuals).
  @visibleForTesting
  double get maxDisplacement {
    var m = 0.0;
    for (var i = 0; i < _dx.length; i++) {
      m = max(m, sqrt(_dx[i] * _dx[i] + _dy[i] * _dy[i]));
    }
    return m;
  }

  /// Cells whose quad is turned inside out; should always be 0.
  @visibleForTesting
  int get foldedCells {
    var n = 0;
    for (var r = 0; r < _rows - 1; r++) {
      for (var c = 0; c < _cols - 1; c++) {
        final a = r * _cols + c;
        final p0 = _rest(a) + Offset(_dx[a], _dy[a]);
        final p1 = _rest(a + 1) + Offset(_dx[a + 1], _dy[a + 1]);
        final p2 = _rest(a + _cols) + Offset(_dx[a + _cols], _dy[a + _cols]);
        final e1 = p1 - p0, e2 = p2 - p0;
        if (e1.dx * e2.dy - e1.dy * e2.dx <= 0) n++;
      }
    }
    return n;
  }

  void _layout(Size size) {
    if (size == _size) return;
    _size = size;
    _cols = max(3, (size.width / MeshScene.spacing).round() + 1);
    _rows = max(3, (size.height / MeshScene.spacing).round() + 1);
    final n = _cols * _rows;
    _dx = Float64List(n);
    _dy = Float64List(n);
    _vx = Float64List(n);
    _vy = Float64List(n);
    _grabs.clear();
  }

  Offset _rest(int i) => Offset(
    (i % _cols) / (_cols - 1) * _size.width,
    (i ~/ _cols) / (_rows - 1) * _size.height,
  );

  @override
  void tick(double dt) {
    _time += dt;
    if (_dx.isEmpty) return;
    // Two substeps keep the springs stable at 60 Hz.
    for (var s = 0; s < 2; s++) {
      _step(dt / 2);
    }
  }

  void _step(double dt) {
    final cols = _cols, rows = _rows;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final i = r * cols + c;
        // Borders are pinned so the sheet always returns to its frame.
        if (r == 0 || c == 0 || r == rows - 1 || c == cols - 1) continue;
        final lapX =
            _dx[i - 1] +
            _dx[i + 1] +
            _dx[i - cols] +
            _dx[i + cols] -
            4 * _dx[i];
        final lapY =
            _dy[i - 1] +
            _dy[i + 1] +
            _dy[i - cols] +
            _dy[i + cols] -
            4 * _dy[i];
        var ax =
            -MeshScene.stiffness * _dx[i] +
            MeshScene.coupling * lapX -
            MeshScene.damping * _vx[i];
        var ay =
            -MeshScene.stiffness * _dy[i] +
            MeshScene.coupling * lapY -
            MeshScene.damping * _vy[i];
        for (final g in _grabs.values) {
          final w = g.weights[i];
          if (w == null) continue;
          ax += (g.offset.dx * w - _dx[i]) * MeshScene.grabStiffness * w;
          ay += (g.offset.dy * w - _dy[i]) * MeshScene.grabStiffness * w;
        }
        _vx[i] += ax * dt;
        _vy[i] += ay * dt;
      }
    }
    for (var i = 0; i < _dx.length; i++) {
      _dx[i] += _vx[i] * dt;
      _dy[i] += _vy[i] * dt;
    }
  }

  Map<int, double> _weightsAround(Offset p, double radius) {
    final out = <int, double>{};
    for (var i = 0; i < _dx.length; i++) {
      final d = (_rest(i) + Offset(_dx[i], _dy[i]) - p).distance;
      if (d < radius) {
        final x = 1 - d / radius;
        final w = x * x * (3 - 2 * x); // smoothstep falloff
        // Nodes near the pinned frame may only travel as far as their distance to it,
        // otherwise they cross their pinned neighbours and the cells fold inside out.
        final edge = (_edgeDistance(i) / _stretchLimit).clamp(0.0, 1.0);
        if (w * edge > 0) out[i] = w * edge;
      }
    }
    return out;
  }

  /// Maximum finger stretch, in px; also the distance from the frame at which nodes
  /// can follow a grab fully.
  double get _stretchLimit => _size.shortestSide * 0.35;

  double _edgeDistance(int i) {
    final r = _rest(i);
    return min(min(r.dx, _size.width - r.dx), min(r.dy, _size.height - r.dy));
  }

  @override
  void onTouchDown(TouchPoint p) {
    if (_dx.isEmpty || p.isPalm) return;
    _grabs[p.id] = _Grab(p.position)
      ..weights.addAll(_weightsAround(p.position, MeshScene.grabRadius));
  }

  @override
  void onTap(TouchPoint p) {
    // A poke: a small dent that bounces back.
    _impulse(p.position, 90, -260);
    _engine.hit(
      'mesh_boing',
      volume: 0.35,
      speed: 1.2 + Random().nextDouble() * 0.3,
    );
    HapticFeedback.selectionClick();
  }

  @override
  void onDragUpdate(TouchPoint p) {
    final g = _grabs[p.id];
    if (g == null) {
      if (p.isPalm) _impulse(p.position, 160, 0, push: p.velocity * 0.4);
      return;
    }
    // Stretch saturates gently so the sheet never tears visually.
    final raw = p.position - g.start;
    final limit = _stretchLimit;
    final len = raw.distance;
    g.offset = len == 0 ? raw : raw / len * (limit * (1 - exp(-len / limit)));
    // Fast flicks inject extra energy: more ripples, a brighter boing.
    if (p.speed > 1400 && _time - g.lastBoing > 0.25) {
      g.lastBoing = _time;
      _engine.hit(
        'mesh_boing',
        volume: 0.25,
        speed: 1.4 + min(0.8, p.speed / 6000),
      );
    }
  }

  @override
  void onTouchUp(TouchPoint p) {
    final g = _grabs.remove(p.id);
    if (g == null) return;
    final stretch = g.offset.distance;
    if (stretch > 30) {
      // Bigger stretch -> lower, longer boing.
      final speed = (1.3 - stretch / _stretchLimit * 0.6).clamp(0.6, 1.3);
      _engine.hit('mesh_boing', volume: 0.45, speed: speed);
      HapticFeedback.lightImpact();
    }
  }

  @override
  void onPalm(PalmEvent palm) {
    HapticFeedback.heavyImpact();
    _engine.hit('mesh_thump', volume: 0.6);
    for (final id in palm.pointerIds) {
      _grabs.remove(id);
    }
    _impulse(palm.center, palm.radius + 220, 900);
  }

  /// Radial velocity kick: positive [strength] pushes outward, negative pulls inward.
  void _impulse(
    Offset center,
    double radius,
    double strength, {
    Offset push = Offset.zero,
  }) {
    for (var i = 0; i < _dx.length; i++) {
      final d = _rest(i) - center;
      final dist = d.distance;
      if (dist >= radius || dist == 0) continue;
      final f = 1 - dist / radius;
      final dir = d / dist;
      _vx[i] += dir.dx * strength * f + push.dx * f;
      _vy[i] += dir.dy * strength * f + push.dy * f;
    }
  }

  static const _calm = Color(0xFFA0C4FF);
  static const _stretched = Color(0xFFFFADAD);
  static const _mid = Color(0xFFFFC6FF);

  void _paint(Canvas canvas, Size size) {
    _layout(size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFF4F1FF),
    );
    if (_dx.isEmpty) return;

    final n = _dx.length;
    final pos = List<Offset>.generate(
      n,
      (i) => _rest(i) + Offset(_dx[i], _dy[i]),
    );
    final colors = List<Color>.generate(n, (i) {
      final m = (sqrt(_dx[i] * _dx[i] + _dy[i] * _dy[i]) / 60).clamp(0.0, 1.0);
      return m < 0.5
          ? Color.lerp(_calm, _mid, m * 2)!
          : Color.lerp(_mid, _stretched, (m - 0.5) * 2)!;
    });

    final verts = <Offset>[];
    final vcols = <Color>[];
    for (var r = 0; r < _rows - 1; r++) {
      for (var c = 0; c < _cols - 1; c++) {
        final a = r * _cols + c, b = a + 1, d = a + _cols, e = d + 1;
        for (final i in [a, b, d, b, e, d]) {
          verts.add(pos[i]);
          vcols.add(colors[i]);
        }
      }
    }
    canvas.drawVertices(
      ui.Vertices(VertexMode.triangles, verts, colors: vcols),
      BlendMode.dst,
      Paint(),
    );

    final line = Paint()
      ..color = const Color(0x99FFFFFF)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var r = 0; r < _rows; r++) {
      final path = Path()..moveTo(pos[r * _cols].dx, pos[r * _cols].dy);
      for (var c = 1; c < _cols; c++) {
        path.lineTo(pos[r * _cols + c].dx, pos[r * _cols + c].dy);
      }
      canvas.drawPath(path, line);
    }
    for (var c = 0; c < _cols; c++) {
      final path = Path()..moveTo(pos[c].dx, pos[c].dy);
      for (var r = 1; r < _rows; r++) {
        path.lineTo(pos[r * _cols + c].dx, pos[r * _cols + c].dy);
      }
      canvas.drawPath(path, line);
    }
  }

  @override
  Widget build(BuildContext context) {
    return InputNormalizer(
      handler: this,
      holdAsTap: null,
      child: CustomPaint(
        painter: CallbackPainter(_paint, repaint: frame),
        size: Size.infinite,
      ),
    );
  }
}
