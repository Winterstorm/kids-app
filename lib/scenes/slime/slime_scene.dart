import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../../design/tokens.dart';
import '../common/fx.dart';

/// Slime: a thick blob of goo on a table. Fingers push the goo aside (it piles up in a
/// glossy rim), and once they lift it slowly oozes back until the gap closes.
///
/// The goo is a height field on a coarse grid: each node relaxes toward its resting
/// shape and toward its neighbours (an over-damped wave, so it flows rather than
/// rings). Lighting comes from the surface slope, which makes it read as shiny and 3D.
class SlimeScene extends StatefulWidget {
  const SlimeScene({super.key, this.random});

  final Random? random;

  /// Grid spacing in logical px.
  static const spacing = 9.0;

  /// Radius (px) of the gap a finger opens.
  static const fingerRadius = 38.0;

  /// How fast goo under a finger is squeezed out (1/s).
  static const squeeze = 16.0;

  /// Neighbour coupling, restoring pull and damping of the height field.
  static const coupling =
      195.0; // tuned with [spacing] so flow speed in px stays the same
  static const restore = 1.2;
  static const damping = 10.0;

  /// Height below which the table shows through.
  static const edge = 0.45;

  @override
  State<SlimeScene> createState() => SlimeSceneState();
}

class _Finger {
  _Finger(this.position);
  Offset position;
  double speed = 0;
  bool palm = false;
}

class SlimeSceneState extends State<SlimeScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;
  final Map<int, _Finger> _fingers = {};
  Size _size = Size.zero;
  int _cols = 0, _rows = 0;
  Float64List _h = Float64List(0), _v = Float64List(0), _rest = Float64List(0);
  late final List<(Offset, double)> _glitter;
  Voice? _loop;
  double _time = 0;

  /// Outline segments of the goo, rebuilt with each contour.
  Path _edges = Path();

  /// Lowest goo height under each released finger, to play a "blop" when it closes.
  final List<(Offset, double)> _closing = [];

  @visibleForTesting
  double heightAt(Offset p) {
    if (_h.isEmpty) return 0;
    final c = (p.dx / SlimeScene.spacing).round().clamp(0, _cols - 1);
    final r = (p.dy / SlimeScene.spacing).round().clamp(0, _rows - 1);
    return _h[r * _cols + c];
  }

  @override
  void initState() {
    super.initState();
    final rnd = Random(4);
    _glitter = [
      for (var i = 0; i < 160; i++)
        (Offset(rnd.nextDouble(), rnd.nextDouble()), rnd.nextDouble()),
    ];
  }

  @override
  void dispose() {
    final loop = _loop;
    if (loop != null) _engine.release(loop);
    super.dispose();
  }

  void _layout(Size size) {
    if (size == _size) return;
    _size = size;
    const s = SlimeScene.spacing;
    _cols = (size.width / s).ceil() + 1;
    _rows = (size.height / s).ceil() + 1;
    final n = _cols * _rows;
    _h = Float64List(n);
    _v = Float64List(n);
    _rest = Float64List(n);
    // Resting shape: a big rounded blob with a soft edge, leaving some table around it.
    final c = Offset(size.width / 2, size.height / 2);
    final rx = size.width * 0.44, ry = size.height * 0.42;
    for (var i = 0; i < n; i++) {
      final p = Offset((i % _cols) * s, (i ~/ _cols) * s);
      final dx = (p.dx - c.dx) / rx, dy = (p.dy - c.dy) / ry;
      // Superellipse distance: squarer than an oval, still soft.
      final d = pow(pow(dx.abs(), 4) + pow(dy.abs(), 4), 0.25).toDouble();
      final r = (1.1 - d) / 0.12;
      _rest[i] = r.clamp(0.0, 1.0);
      _h[i] = _rest[i];
    }
  }

  @override
  void tick(double dt) {
    _time += dt;
    if (_h.isEmpty) return;
    _tickFace(dt);
    for (var k = 0; k < 2; k++) {
      _push(dt / 2);
      _relax(dt / 2);
    }
    // A gap that has refilled makes a little "blop".
    for (var i = _closing.length - 1; i >= 0; i--) {
      final (p, _) = _closing[i];
      if (_fingers.values.any(
        (f) => (f.position - p).distance < SlimeScene.fingerRadius,
      )) {
        _closing.removeAt(i);
      } else if (heightAt(p) > 0.75) {
        _closing.removeAt(i);
        _engine.hit(
          'slime_blop',
          volume: 0.35,
          speed: 0.85 + _random.nextDouble() * 0.4,
        );
      }
    }
    _updateLoop();
  }

  /// Squeezes goo out from under each finger into a rim around it (mass is conserved).
  void _push(double dt) {
    const s = SlimeScene.spacing;
    for (final f in _fingers.values) {
      final radius = SlimeScene.fingerRadius * (f.palm ? 2.4 : 1);
      final rim = radius * 1.9;
      final c0 = ((f.position.dx - rim) / s).floor().clamp(0, _cols - 1);
      final c1 = ((f.position.dx + rim) / s).ceil().clamp(0, _cols - 1);
      final r0 = ((f.position.dy - rim) / s).floor().clamp(0, _rows - 1);
      final r1 = ((f.position.dy + rim) / s).ceil().clamp(0, _rows - 1);
      var removed = 0.0;
      var ringWeight = 0.0;
      for (var r = r0; r <= r1; r++) {
        for (var c = c0; c <= c1; c++) {
          final d = (Offset(c * s, r * s) - f.position).distance;
          final i = r * _cols + c;
          if (d < radius) {
            // The fingertip itself displaces the goo completely; its soft edge squeezes.
            final w = 1 - d / radius;
            final take = d < radius * 0.7
                ? _h[i]
                : _h[i] * min(1.0, SlimeScene.squeeze * dt * (0.4 + w));
            _h[i] -= take;
            _v[i] = 0;
            removed += take;
          } else if (d < rim) {
            ringWeight += sin(pi * (d - radius) / (rim - radius));
          }
        }
      }
      if (removed == 0 || ringWeight == 0) continue;
      for (var r = r0; r <= r1; r++) {
        for (var c = c0; c <= c1; c++) {
          final d = (Offset(c * s, r * s) - f.position).distance;
          if (d >= radius && d < rim) {
            final w = sin(pi * (d - radius) / (rim - radius));
            _h[r * _cols + c] += removed * w / ringWeight;
          }
        }
      }
    }
  }

  void _relax(double dt) {
    final cols = _cols, rows = _rows;
    for (var r = 1; r < rows - 1; r++) {
      for (var c = 1; c < cols - 1; c++) {
        final i = r * cols + c;
        final lap =
            _h[i - 1] + _h[i + 1] + _h[i - cols] + _h[i + cols] - 4 * _h[i];
        final a =
            SlimeScene.coupling * lap +
            SlimeScene.restore * (_rest[i] - _h[i]) -
            SlimeScene.damping * _v[i];
        _v[i] += a * dt;
      }
    }
    for (var i = 0; i < _h.length; i++) {
      _h[i] = max(0, _h[i] + _v[i] * dt);
    }
  }

  void _updateLoop() {
    final moving = _fingers.values.fold<double>(0, (m, f) => max(m, f.speed));
    final level = (moving / 900).clamp(0.0, 1.0);
    if (level > 0.05) {
      _loop ??= _engine.loop('slime_loop', volume: 0);
      final loop = _loop;
      if (loop != null) {
        _engine.setVolume(
          loop,
          0.15 + 0.4 * level,
          glide: const Duration(milliseconds: 80),
        );
        _engine.setSpeed(
          loop,
          0.85 + 0.4 * level,
          glide: const Duration(milliseconds: 80),
        );
      }
    } else if (_loop != null) {
      _engine.release(_loop!, fadeOut: const Duration(milliseconds: 250));
      _loop = null;
    }
    for (final f in _fingers.values) {
      f.speed *= 0.85; // decays when the finger rests
    }
  }

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    _fingers[p.id] = _Finger(p.position);
    if (heightAt(p.position) > SlimeScene.edge) {
      HapticFeedback.selectionClick();
      _engine.hit(
        'slime_squish',
        volume: 0.5,
        speed: 0.9 + _random.nextDouble() * 0.25,
      );
    }
  }

  @override
  void onDragUpdate(TouchPoint p) {
    final f = _fingers[p.id];
    if (f == null) return;
    f
      ..position = p.position
      ..speed = p.speed;
  }

  @override
  void onPalm(PalmEvent palm) {
    HapticFeedback.heavyImpact();
    _engine.hit('slime_squish', volume: 0.7, speed: 0.6);
    for (final id in palm.pointerIds) {
      _fingers.remove(id);
    }
    _fingers[palm.pointerIds.first] = _Finger(palm.center)..palm = true;
  }

  @override
  void onTouchUp(TouchPoint p) {
    final f = _fingers.remove(p.id);
    if (f != null) _closing.add((f.position, 0));
    if (_closing.length > 6) _closing.removeAt(0);
  }

  static const _table = Palette.paper;
  static const _goo = Palette.mint;
  static final _gooShade = Color.lerp(Palette.mint, Palette.ink, 0.22)!;
  static final _gooLight = Palette.light(Palette.mint);

  /// The height field softened with a [1, 2, 1] kernel in both directions, used only for
  /// drawing: it hides the grid's stair-steps along the edges of a groove.
  Float64List _smoothed() {
    final cols = _cols, rows = _rows;
    final tmp = Float64List(_h.length);
    final out = Float64List(_h.length);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final i = r * cols + c;
        final l = _h[c > 0 ? i - 1 : i], rr = _h[c < cols - 1 ? i + 1 : i];
        tmp[i] = (l + 2 * _h[i] + rr) / 4;
      }
    }
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final i = r * cols + c;
        final u = tmp[r > 0 ? i - cols : i],
            d = tmp[r < rows - 1 ? i + cols : i];
        out[i] = (u + 2 * tmp[i] + d) / 4;
      }
    }
    return out;
  }

  /// Region where [field] >= [level], traced with marching squares (edge crossings are
  /// interpolated, so the outline is smooth). Fully covered cells are merged into one
  /// rectangle per row run to keep the path small.
  Path _contour(Float64List field, double level) {
    const s = SlimeScene.spacing;
    final cols = _cols, rows = _rows;
    final path = Path();
    _edges = Path();
    for (var r = 0; r < rows - 1; r++) {
      var runStart = -1;
      void closeRun(int end) {
        if (runStart < 0) return;
        // Slight overlap avoids hairline seams between pieces of the clip.
        path.addRect(
          Rect.fromLTRB(
            runStart * s - 0.5,
            r * s - 0.5,
            end * s + 0.5,
            (r + 1) * s + 0.5,
          ),
        );
        runStart = -1;
      }

      for (var c = 0; c < cols - 1; c++) {
        final i = r * cols + c;
        final v = [
          field[i],
          field[i + 1],
          field[i + cols + 1],
          field[i + cols],
        ];
        final inside = v.where((x) => x >= level).length;
        if (inside == 4) {
          if (runStart < 0) runStart = c;
          continue;
        }
        closeRun(c);
        if (inside == 0) continue;
        final corners = [
          Offset(c * s, r * s),
          Offset((c + 1) * s, r * s),
          Offset((c + 1) * s, (r + 1) * s),
          Offset(c * s, (r + 1) * s),
        ];
        final poly = <Offset>[];
        final crossings = <Offset>[];
        for (var k = 0; k < 4; k++) {
          final a = v[k], b = v[(k + 1) % 4];
          if (a >= level) poly.add(corners[k]);
          if ((a >= level) != (b >= level)) {
            final t = (level - a) / (b - a);
            final x = Offset.lerp(corners[k], corners[(k + 1) % 4], t)!;
            poly.add(x);
            crossings.add(x);
          }
        }
        path.addPolygon(poly, true);
        // Crossings come in pairs; each pair is one piece of the outline.
        for (var k = 0; k + 1 < crossings.length; k += 2) {
          _edges
            ..moveTo(crossings[k].dx, crossings[k].dy)
            ..lineTo(crossings[k + 1].dx, crossings[k + 1].dy);
        }
      }
      closeRun(cols - 1);
    }
    return path;
  }

  void _paint(Canvas canvas, Size size) {
    _layout(size);
    canvas.drawRect(Offset.zero & size, Paint()..color = _table);
    if (_h.isEmpty) return;
    const s = SlimeScene.spacing;
    final cols = _cols, rows = _rows;
    final n = cols * rows;
    final hs = _smoothed();
    final pos = Float32List(n * 2);
    final colors = Int32List(n);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final i = r * cols + c;
        pos[i * 2] = c * s;
        pos[i * 2 + 1] = r * s;
        final h = hs[i];
        final gx =
            (hs[min(i + 1, r * cols + cols - 1)] - hs[max(i - 1, r * cols)]) /
            2;
        final gy =
            (hs[min(i + cols, n - 1 - (cols - 1 - c))] - hs[max(i - cols, c)]) /
            2;
        // Toon shading, light from the top-left: three flat tones with short
        // transitions instead of a smooth gradient.
        // Surface normal is (-gx, -gy, 1) and the light comes from (-1, -1, 1), so
        // their dot product grows with gx + gy.
        final shade = (gx + gy) * 5;
        final lit = ((shade - 0.18) / 0.1).clamp(0.0, 1.0);
        final dark = ((-shade - 0.18) / 0.1).clamp(0.0, 1.0);
        var goo = Color.lerp(
          Color.lerp(_goo, _gooLight, lit)!,
          _gooShade,
          dark,
        )!;
        // Piled-up rims look thicker and glossier.
        if (h > 1) {
          goo = Color.lerp(goo, _gooLight, ((h - 1) * 1.5).clamp(0.0, 0.6))!;
        }
        colors[i] = goo.toARGB32();
      }
    }
    final indices = Uint16List((cols - 1) * (rows - 1) * 6);
    var k = 0;
    for (var r = 0; r < rows - 1; r++) {
      for (var c = 0; c < cols - 1; c++) {
        final a = r * cols + c;
        indices
          ..[k++] = a
          ..[k++] = a + 1
          ..[k++] = a + cols
          ..[k++] = a + 1
          ..[k++] = a + cols + 1
          ..[k++] = a + cols;
      }
    }
    // Clip to the goo's smooth outline, so edges are crisp and antialiased instead of
    // following the grid.
    final outline = _contour(hs, SlimeScene.edge);
    canvas.drawPath(
      outline.shift(FlatShadow.offset),
      Paint()..color = FlatShadow.color,
    );
    canvas.save();
    canvas.clipPath(outline);
    canvas.drawVertices(
      ui.Vertices.raw(
        VertexMode.triangles,
        pos,
        colors: colors,
        indices: indices,
      ),
      BlendMode.dst,
      Paint(),
    );
    canvas.restore();
    canvas.drawPath(
      _edges,
      Paint()
        ..color = Palette.inkFor(Palette.mint)
        ..style = PaintingStyle.stroke
        ..strokeWidth = Line.width
        ..strokeCap = StrokeCap.round,
    );

    _paintFace(canvas, size);

    // Glitter suspended in the goo; it hides where the goo is pushed thin.
    final sparkle = Paint();
    for (final (u, phase) in _glitter) {
      final p = Offset(u.dx * size.width, u.dy * size.height);
      final h = heightAt(p);
      if (h < 0.7) continue;
      final twinkle = 0.4 + 0.6 * (0.5 + 0.5 * sin(_time * 2 + phase * 20));
      sparkle.color = Color.lerp(
        _gooLight,
        Palette.accents[(phase * 8).floor()],
        0.6,
      )!.withValues(alpha: twinkle * ((h - 0.7) / 0.3).clamp(0.0, 1.0));
      canvas.drawCircle(p, 2.2, sparkle);
    }
  }

  // The face lives on a spring: fingers push it away, then it slides back home.
  Offset? _facePos;
  Offset _faceVel = Offset.zero;

  /// 0 hidden .. 1 shown; animated so the face never pops in or out abruptly.
  double _faceShown = 1;
  bool _faceWanted = true;

  /// Radius (px) within which a finger pushes the face away.
  static const _faceReach = 170.0;

  @visibleForTesting
  Offset? get facePosition => _facePos;

  @visibleForTesting
  double get faceShown => _faceShown;

  Offset get _faceHome => Offset(_size.width * 0.5, _size.height * 0.3);

  void _tickFace(double dt) {
    final home = _faceHome;
    final pos = _facePos ?? home;
    var target = home;
    for (final f in _fingers.values) {
      final d = pos - f.position;
      final dist = d.distance;
      if (dist < _faceReach) {
        final away = dist < 1 ? const Offset(0, -1) : d / dist;
        target += away * (_faceReach - dist) * 1.2;
      }
    }
    // Damped spring toward the target.
    _faceVel += ((target - pos) * 70 - _faceVel * 13) * dt;
    _facePos = pos + _faceVel * dt;

    // Hide only when the goo under the face is really gone; hysteresis (two
    // thresholds) keeps it from flickering at the edge.
    final h = heightAt(_facePos!);
    if (h < 0.45) _faceWanted = false;
    if (h > 0.85) _faceWanted = true;
    final goal = _faceWanted ? 1.0 : 0.0;
    _faceShown += (goal - _faceShown) * min(1.0, dt * 8);
  }

  void _paintFace(Canvas canvas, Size size) {
    final at = _facePos ?? _faceHome;
    if (_faceShown < 0.02) return;
    final touch = _fingers.isEmpty ? null : _fingers.values.first.position;
    final look = touch == null
        ? Offset.zero
        : (touch - at) / max(1.0, (touch - at).distance);
    final scale = Motion.poke.transform(_faceShown.clamp(0.0, 1.0));
    paintFace(
      canvas,
      at,
      size.shortestSide * 0.32 * scale,
      mood: touch == null ? Mood.happy : Mood.surprised,
      look: look,
      blink: (_time % 4.4) < 0.13 ? 1 : 0,
    );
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
