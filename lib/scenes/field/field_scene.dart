import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../common/animals.dart';
import '../common/fx.dart';

/// A bush along the bottom with an animal that can peek out of it.
class _Bush {
  _Bush(this.x);
  final double x;
  AnimalKind animal = AnimalKind.duck;

  /// 0 hidden .. 1 fully peeking.
  double peek = 0;
  double peekTimer = 0;
  double talk = 0;
  double sway = 0;
}

/// El Campo: taps pop ephemeral flowers with soft notes and make the nearest bush's
/// animal peek out; drags leave a fading path with a soft loop; a palm blows a breeze.
class FieldScene extends StatefulWidget {
  const FieldScene({super.key, this.random});

  final Random? random;

  static const bushCount = 5;
  static const peekHold = 1.6;

  @override
  State<FieldScene> createState() => FieldSceneState();
}

class FieldSceneState extends State<FieldScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;
  late final _notes = NotePicker(8, _random);
  late final _animals = NotePicker(AnimalKind.values.length, _random);
  final _particles = ParticleField(capacity: 200);
  final Map<int, FadingTrail> _trails = {};
  final List<FadingTrail> _fading = [];
  final List<_Bush> _bushes = [
    for (var i = 0; i < FieldScene.bushCount; i++)
      _Bush((i + 0.5) / FieldScene.bushCount),
  ];
  Voice? _loop;
  double _time = 0;
  double _wind = 0;
  Size _size = Size.zero;

  @visibleForTesting
  int get particleCount => _particles.particles.length;
  @visibleForTesting
  int get trailCount => _trails.length + _fading.length;
  @visibleForTesting
  int get peekingCount => _bushes.where((b) => b.peekTimer > 0).length;

  @override
  void dispose() {
    final loop = _loop;
    if (loop != null) _engine.release(loop);
    super.dispose();
  }

  @override
  void tick(double dt) {
    _time += dt;
    _wind = max(0, _wind - dt * 0.6);
    _particles.tick(dt);
    for (final t in [..._trails.values, ..._fading]) {
      t.tick(dt);
    }
    _fading.removeWhere((t) => t.dead);
    for (final b in _bushes) {
      b.peekTimer = max(0, b.peekTimer - dt);
      final target = b.peekTimer > 0 ? 1.0 : 0.0;
      b.peek += (target - b.peek) * min(1, dt * 9);
      b.talk = max(0, b.talk - dt * 2.5);
      b.sway = sin(_time * 5 + b.x * 9) * _wind;
    }
  }

  @override
  void onTap(TouchPoint p) {
    HapticFeedback.lightImpact();
    final note = _notes.next();
    _engine.hit('inst_bell_$note', volume: 0.35, pan: _pan(p.position));
    final color = pastel[_random.nextInt(pastel.length)];
    _particles.add(
      Particle(
        position: p.position,
        velocity: Offset(0, -20 - _random.nextDouble() * 20),
        color: color,
        size: 70 + _random.nextDouble() * 40,
        life: 1.6,
        shape: ParticleShape.petal,
        spin: (_random.nextDouble() - 0.5) * 1.5,
      ),
    );
    for (var i = 0; i < 6; i++) {
      final a = _random.nextDouble() * 2 * pi;
      _particles.add(
        Particle(
          position: p.position,
          velocity: Offset(cos(a), sin(a)) * (60 + _random.nextDouble() * 60),
          color: pastel[_random.nextInt(pastel.length)],
          size: 14 + _random.nextDouble() * 8,
          life: 1.0,
        ),
      );
    }
    _peekNear(p.position.dx);
  }

  void _peekNear(double x) {
    if (_size.width == 0) return;
    final bush = _bushes.reduce(
      (a, b) =>
          (a.x * _size.width - x).abs() < (b.x * _size.width - x).abs() ? a : b,
    );
    if (bush.peekTimer <= 0) {
      bush.animal = AnimalKind.values[_animals.next()];
    }
    bush.peekTimer = FieldScene.peekHold;
    bush.talk = 1;
    _engine.hit(
      bush.animal.voice,
      volume: 0.4,
      speed: 0.92 + _random.nextDouble() * 0.16,
      pan: bush.x * 2 - 1,
    );
  }

  @override
  void onDragStart(TouchPoint p) {
    _trails[p.id] = FadingTrail(
      color: pastel[_random.nextInt(pastel.length)].withValues(alpha: 0.85),
      width: 26,
    )..add(p.position);
    _loop ??= _engine.loop('drag_loop', volume: 0.35);
  }

  @override
  void onDragUpdate(TouchPoint p) {
    if (p.isPalm) {
      _wind = min(1, _wind + 0.02);
      return;
    }
    _trails[p.id]?.add(p.position);
  }

  @override
  void onDragEnd(TouchPoint p) {
    final trail = _trails.remove(p.id);
    if (trail != null) _fading.add(trail..open = false);
    final loop = _loop;
    if (_trails.isEmpty && loop != null) {
      _engine.release(loop, fadeOut: const Duration(milliseconds: 450));
      _loop = null;
    }
  }

  @override
  void onPalm(PalmEvent palm) {
    HapticFeedback.mediumImpact();
    _wind = 1;
    _engine.hit('breeze', volume: 0.5);
    for (var i = 0; i < 22; i++) {
      final leaf = _random.nextBool();
      _particles.add(
        Particle(
          position:
              palm.center +
              Offset(
                (_random.nextDouble() - 0.5) * palm.radius * 2,
                (_random.nextDouble() - 0.5) * palm.radius * 2,
              ),
          velocity: Offset(
            120 + _random.nextDouble() * 160,
            -40 + _random.nextDouble() * 60,
          ),
          color: leaf
              ? const Color(0xFF9ED39A)
              : pastel[_random.nextInt(pastel.length)],
          size: 16 + _random.nextDouble() * 14,
          life: 2.2,
          shape: leaf ? ParticleShape.leaf : ParticleShape.petal,
          gravity: 30,
          spin: (_random.nextDouble() - 0.5) * 6,
        ),
      );
    }
  }

  double _pan(Offset p) =>
      _size.width == 0 ? 0 : (p.dx / _size.width) * 1.4 - 0.7;

  void _paint(Canvas canvas, Size size) {
    _size = size;
    final h = size.height;
    final w = size.width;

    // Sky and sun.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFBFE6FF), Color(0xFFFFF3D6)],
        ).createShader(Offset.zero & size),
    );
    final sun = Offset(w * 0.82, h * 0.14);
    canvas.drawCircle(
      sun,
      46 + sin(_time * 1.5) * 3,
      Paint()..color = const Color(0xFFFFE49A),
    );

    // Rolling hills.
    void hill(double baseY, double amp, double freq, double phase, Color c) {
      final path = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w; x += 12) {
        path.lineTo(x, baseY + sin(x / w * pi * freq + phase) * amp);
      }
      path
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(path, Paint()..color = c);
    }

    hill(h * 0.52, 24, 2.2, 0.3, const Color(0xFFBDE5C8));
    hill(h * 0.62, 18, 3.1, 1.7, const Color(0xFFA9D9A0));

    // Swipe paths sit on the grass, under the animals.
    for (final t in [..._fading, ..._trails.values]) {
      t.paint(canvas);
    }

    // Bushes with peeking animals.
    final bushY = h * 0.9;
    final bushR = min(w / FieldScene.bushCount * 0.42, 90.0);
    for (final b in _bushes) {
      final cx = b.x * w;
      if (b.peek > 0.01) {
        paintAnimal(
          canvas,
          b.animal,
          Offset(cx, bushY - bushR * 0.4 - b.peek * bushR * 1.0 + bushR),
          bushR * 1.9,
          AnimalPose(
            talk: b.talk * (0.5 + 0.5 * sin(_time * 18)),
            lookAtViewer: 1,
          ),
          headOnly: true,
          time: _time,
        );
      }
      canvas.save();
      canvas.translate(cx, bushY);
      canvas.rotate(b.sway * 0.08);
      final bush = Paint()..color = const Color(0xFF86BFA4);
      for (final (dx, dy, r) in [
        (-0.6, 0.1, 0.6),
        (0.6, 0.1, 0.6),
        (0.0, -0.2, 0.75),
      ]) {
        canvas.drawCircle(Offset(dx * bushR, dy * bushR), r * bushR, bush);
      }
      canvas.restore();
    }
    canvas.drawRect(
      Rect.fromLTWH(0, bushY + bushR * 0.4, w, h),
      Paint()..color = const Color(0xFF94CFA3),
    );

    _particles.paint(canvas);
  }

  @override
  Widget build(BuildContext context) {
    return InputNormalizer(
      handler: this,
      child: CustomPaint(
        painter: CallbackPainter(_paint, repaint: frame),
        size: Size.infinite,
      ),
    );
  }
}
