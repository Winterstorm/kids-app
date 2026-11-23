import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';

class Bubble {
  Bubble(this.position, this.radius, this.rise, this.phase, this.tint);
  Offset position;
  final double radius;

  /// Upward speed in px/s.
  final double rise;
  final double phase;
  final Color tint;
  double age = 0;
}

class _Pop {
  _Pop(this.center, this.radius, this.tint);
  final Offset center;
  final double radius;
  final Color tint;
  double age = 0;
  static const life = 0.35;
}

/// Burbujas: bubbles rise continuously from the bottom; touching one pops it with a
/// splash and a pop + note. Dragging pops every bubble it crosses, tapping empty water
/// blows a new bubble from the finger, and a palm pops everything nearby at once.
class BubblesScene extends StatefulWidget {
  const BubblesScene({super.key, this.random});

  final Random? random;

  static const maxBubbles = 18;

  /// Seconds between spawns (randomized within this range).
  static const spawnEvery = (0.45, 0.9);

  /// Extra touch margin around each bubble, in px.
  static const hitSlop = 22.0;

  @override
  State<BubblesScene> createState() => BubblesSceneState();
}

class BubblesSceneState extends State<BubblesScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;
  late final _notes = NotePicker(8, _random);
  final List<Bubble> bubbles = [];
  final List<_Pop> _pops = [];
  final _drops = ParticleField(capacity: 160);
  double _time = 0;
  double _nextSpawn = 0;
  bool _seeded = false;
  Size _size = Size.zero;
  int popped = 0;
  String? _lastPop;

  /// Pointers that already popped something, so their release doesn't also blow a bubble.
  final Set<int> _popper = {};

  @override
  void tick(double dt) {
    _time += dt;
    if (_size.isEmpty) return;
    if (!_seeded) {
      // Start with bubbles already on their way up, so the scene is never empty.
      _seeded = true;
      for (var i = 0; i < 8; i++) {
        _spawn(
          Offset(
            _size.width * (0.1 + _random.nextDouble() * 0.8),
            _size.height * (0.2 + i / 8 * 0.8),
          ),
        );
      }
    }
    _nextSpawn -= dt;
    if (_nextSpawn <= 0 && bubbles.length < BubblesScene.maxBubbles) {
      _spawn(
        Offset(
          _size.width * (0.08 + _random.nextDouble() * 0.84),
          _size.height + 80,
        ),
      );
      final (lo, hi) = BubblesScene.spawnEvery;
      _nextSpawn = lo + _random.nextDouble() * (hi - lo);
    }
    for (final b in bubbles) {
      b.age += dt;
      final sway = cos(_time * 1.3 + b.phase) * 18;
      b.position += Offset(sway * dt, -b.rise * dt);
    }
    bubbles.removeWhere((b) => b.position.dy < -b.radius * 2);
    for (final p in _pops) {
      p.age += dt;
    }
    _pops.removeWhere((p) => p.age > _Pop.life);
    _drops.tick(dt);
  }

  Bubble _spawn(Offset at, {double? radius}) {
    final r = radius ?? 30 + _random.nextDouble() * 38;
    final b = Bubble(
      at,
      r,
      // Small bubbles rise a bit faster.
      70 + (68 - r) * 1.2 + _random.nextDouble() * 20,
      _random.nextDouble() * 2 * pi,
      pastel[_random.nextInt(pastel.length)],
    );
    bubbles.add(b);
    return b;
  }

  Bubble? _bubbleAt(Offset p) {
    // Newest first: they are drawn on top.
    for (final b in bubbles.reversed) {
      if ((b.position - p).distance <= b.radius + BubblesScene.hitSlop) {
        return b;
      }
    }
    return null;
  }

  void _pop(Bubble b, {double volume = 0.5}) {
    bubbles.remove(b);
    popped++;
    _pops.add(_Pop(b.position, b.radius, b.tint));
    final sound = _engine.variant('pop', _random, avoid: _lastPop);
    _lastPop = sound;
    // Bigger bubbles pop lower.
    final speed =
        (1.5 - (b.radius - 30) / 40 * 0.6) *
        (0.92 + _random.nextDouble() * 0.16);
    _engine.hit(sound, volume: volume, speed: speed);
    _engine.hit('inst_bell_${_notes.next()}', volume: 0.18);
    for (var i = 0; i < 8; i++) {
      final a = i / 8 * 2 * pi + _random.nextDouble() * 0.4;
      _drops.add(
        Particle(
          position: b.position + Offset(cos(a), sin(a)) * b.radius * 0.8,
          velocity: Offset(cos(a), sin(a)) * (90 + _random.nextDouble() * 80),
          color: Color.lerp(b.tint, Colors.white, 0.4)!,
          size: 8 + _random.nextDouble() * 6,
          life: 0.6,
          gravity: 260,
        ),
      );
    }
  }

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final b = _bubbleAt(p.position);
    if (b != null) {
      HapticFeedback.lightImpact();
      _pop(b);
      _popper.add(p.id);
    }
  }

  @override
  void onTap(TouchPoint p) {
    // Touching empty water always does something: a small bubble is born there.
    if (_popper.contains(p.id)) return;
    _spawn(p.position, radius: 24 + _random.nextDouble() * 10);
    _engine.hit('pop', volume: 0.15, speed: 2.2);
  }

  @override
  void onDragUpdate(TouchPoint p) {
    final b = _bubbleAt(p.position);
    if (b != null) _pop(b, volume: 0.4);
  }

  @override
  void onTouchUp(TouchPoint p) => _popper.remove(p.id);

  @override
  void onPalm(PalmEvent palm) {
    HapticFeedback.mediumImpact();
    final reach = palm.radius + 90;
    final hit = bubbles
        .where((b) => (b.position - palm.center).distance < reach + b.radius)
        .toList();
    for (final b in hit) {
      _pop(b, volume: 0.35);
    }
    // A fresh cluster rises from below so the screen never feels emptied.
    for (var i = 0; i < 5; i++) {
      _spawn(
        Offset(
          (palm.center.dx + (_random.nextDouble() - 0.5) * 200).clamp(
            40,
            _size.width - 40,
          ),
          _size.height + 60 + i * 50,
        ),
      );
    }
  }

  void _paint(Canvas canvas, Size size) {
    _size = size;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFBFEFFF), Color(0xFF7FC8E8)],
        ).createShader(Offset.zero & size),
    );
    // Slow light rays from the surface.
    for (var i = 0; i < 4; i++) {
      final x = size.width * (0.15 + i * 0.25) + sin(_time * 0.3 + i) * 30;
      final ray = Path()
        ..moveTo(x - 30, 0)
        ..lineTo(x + 30, 0)
        ..lineTo(x + 120, size.height)
        ..lineTo(x - 10, size.height)
        ..close();
      canvas.drawPath(ray, Paint()..color = const Color(0x14FFFFFF));
    }

    for (final b in bubbles) {
      _paintBubble(canvas, b);
    }
    for (final p in _pops) {
      final k = p.age / _Pop.life;
      canvas.drawCircle(
        p.center,
        p.radius * (1 + k * 0.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * (1 - k)
          ..color = Colors.white.withValues(alpha: 1 - k),
      );
    }
    _drops.paint(canvas);
  }

  void _paintBubble(Canvas canvas, Bubble b) {
    // Grow in quickly when born, wobble gently while rising.
    final grow = Curves.easeOutBack.transform(min(1.0, b.age / 0.35));
    final wobble = sin(_time * 4 + b.phase) * 0.04;
    final r = b.radius * grow;
    final rect = Rect.fromCenter(
      center: b.position,
      width: r * 2 * (1 + wobble),
      height: r * 2 * (1 - wobble),
    );
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.3),
          colors: [
            Colors.white.withValues(alpha: 0.05),
            b.tint.withValues(alpha: 0.25),
            b.tint.withValues(alpha: 0.55),
          ],
          stops: const [0, 0.75, 1],
        ).createShader(rect),
    );
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..shader = SweepGradient(
          transform: GradientRotation(_time * 0.8 + b.phase),
          colors: const [
            Color(0xCCFFADAD),
            Color(0xCCFDFFB6),
            Color(0xCC9BF6FF),
            Color(0xCCBDB2FF),
            Color(0xCCFFADAD),
          ],
        ).createShader(rect),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: b.position + Offset(-r * 0.35, -r * 0.4),
        width: r * 0.45,
        height: r * 0.28,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.85),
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
