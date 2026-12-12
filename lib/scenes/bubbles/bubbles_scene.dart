import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../../design/tokens.dart';
import '../common/fx.dart';

class Bubble {
  Bubble(
    this.position,
    this.radius,
    this.rise,
    this.phase,
    this.tint, {
    this.variant = 0,
    this.face = false,
  });
  Offset position;
  final double radius;

  /// Upward speed in px/s.
  final double rise;
  final double phase;
  final Color tint;

  /// Which hand-drawn outline to use (see [crayonCircles]).
  final int variant;

  /// Whether this bubble has a little face.
  final bool face;
  double age = 0;
}

class _Pop {
  _Pop(this.center, this.radius, this.tint);
  final Offset center;
  final double radius;
  final Color tint;
  double age = 0;
  static const life = 0.3;
}

/// Burbujas: bubbles rise continuously from the bottom; touching one pops it with a
/// splash and a pop + note. Dragging pops every bubble it crosses, tapping empty water
/// blows a new bubble from the finger, and a palm pops everything nearby at once.
class BubblesScene extends StatefulWidget {
  const BubblesScene({super.key, this.random});

  final Random? random;

  static const maxBubbles = 23;

  /// Seconds between spawns (randomized within this range).
  static const spawnEvery = (0.35, 0.7);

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

  /// Where the child last touched; faces look toward it.
  Offset? _lastTouch;

  /// Pointers that already popped something, so their release doesn't also blow a bubble.
  final Set<int> _popper = {};

  @override
  void tick(double dt) {
    _time += dt;
    if (_size.isEmpty) return;
    if (!_seeded) {
      // Start with bubbles already on their way up, so the scene is never empty.
      _seeded = true;
      for (var i = 0; i < 10; i++) {
        _spawn(
          Offset(
            _size.width * (0.1 + _random.nextDouble() * 0.8),
            _size.height * (0.2 + i / 10 * 0.8),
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
    // Joy holds for a moment, then fades so the sun dozes off again.
    _sunJoy = max(0, _sunJoy - dt / 3.5);
    _sunBounceVel += (-_sunBounce * 160 - _sunBounceVel * 10) * dt;
    _sunBounce += _sunBounceVel * dt;
  }

  Bubble _spawn(Offset at, {double? radius}) {
    final r = radius ?? 30 + _random.nextDouble() * 38;
    final b = Bubble(
      at,
      r,
      // Small bubbles rise a bit faster.
      70 + (68 - r) * 1.2 + _random.nextDouble() * 20,
      _random.nextDouble() * 2 * pi,
      Palette.accents[_random.nextInt(Palette.accents.length)],
      variant: _random.nextInt(crayonCircles.length),
      // Faces stay special: roughly two in five bubbles.
      face: _random.nextDouble() < 0.4,
    );
    bubbles.add(b);
    return b;
  }

  /// The bubble a touch at [p] pops: the top-most one within reach.
  @visibleForTesting
  Bubble? bubbleAt(Offset p) => _bubbleAt(p);

  Bubble? _bubbleAt(Offset p) {
    // Touching the hills never reaches the bubbles hidden behind them.
    if (_behindHills(p)) return null;
    // Newest first: they are drawn on top.
    for (final b in bubbles.reversed) {
      if (_visible(b) &&
          (b.position - p).distance <= b.radius + BubblesScene.hitSlop) {
        return b;
      }
    }
    return null;
  }

  /// Hill layers as (base height fraction, amplitude px, phase, color), front last.
  static const _hills = [
    (0.86, 26.0, 0.4, Palette.mint),
    (0.92, 20.0, 2.1, Palette.leaf),
  ];

  double _hillY(double x, (double, double, double, Color) hill) {
    final (base, amp, phase, _) = hill;
    return _size.height * base + sin(x / _size.width * pi * 2.2 + phase) * amp;
  }

  /// Top of the hills (smallest y) at [x].
  double _hillTop(double x) => _hills.map((h) => _hillY(x, h)).reduce(min);

  bool _behindHills(Offset p) => !_size.isEmpty && p.dy > _hillTop(p.dx);

  /// A bubble counts as visible once at least its upper half clears the hills.
  bool _visible(Bubble b) =>
      _size.isEmpty || b.position.dy - b.radius * 0.5 < _hillTop(b.position.dx);

  // ---- Sun ---------------------------------------------------------------------------

  static const _sunRadius = 46.0;

  Offset get _sunCenter => Offset(_size.width * 0.8, _size.height * 0.12);

  /// 1 right after the sun is touched, easing back to 0 (asleep) over a few seconds.
  double _sunJoy = 0;

  /// Spring for the sun's little squash-and-stretch bounce.
  double _sunBounce = 0, _sunBounceVel = 0;

  @visibleForTesting
  bool get sunAwake => _sunJoy > 0.15;

  bool _onSun(Offset p) =>
      !_size.isEmpty &&
      (p - _sunCenter).distance <= _sunRadius + BubblesScene.hitSlop;

  void _wakeSun() {
    HapticFeedback.lightImpact();
    final wasAwake = sunAwake;
    _sunJoy = 1;
    _sunBounceVel += 9;
    if (!wasAwake) {
      // A soft rising "hello" from the bells.
      _engine.hit('inst_bell_4', volume: 0.3);
      _engine.hit('inst_bell_7', volume: 0.22, speed: 1.0);
    }
    for (var i = 0; i < 10; i++) {
      final a = i / 10 * 2 * pi;
      _drops.add(
        Particle(
          position: _sunCenter + Offset(cos(a), sin(a)) * _sunRadius,
          velocity: Offset(cos(a), sin(a)) * (70 + _random.nextDouble() * 40),
          color: Palette.sun,
          size: 8 + _random.nextDouble() * 5,
          life: 0.8,
          gravity: 0,
        ),
      );
    }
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
          color: b.tint,
          size: 9 + _random.nextDouble() * 6,
          life: 0.6,
          gravity: 260,
        ),
      );
    }
  }

  @override
  void onTouchDown(TouchPoint p) {
    _lastTouch = p.position;
    if (p.isPalm) return;
    if (_onSun(p.position)) {
      _wakeSun();
      _popper.add(p.id);
      return;
    }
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
    if (_behindHills(p.position)) {
      // Tapping the hills sends a new bubble up from behind them, right there.
      _spawn(
        Offset(p.position.dx, _hillTop(p.position.dx) + 30),
        radius: 26 + _random.nextDouble() * 12,
      );
      _engine.hit('pop', volume: 0.15, speed: 1.8);
      return;
    }
    _spawn(p.position, radius: 24 + _random.nextDouble() * 10);
    _engine.hit('pop', volume: 0.15, speed: 2.2);
  }

  @override
  void onDragUpdate(TouchPoint p) {
    _lastTouch = p.position;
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
        .where(
          (b) =>
              _visible(b) &&
              (b.position - palm.center).distance < reach + b.radius,
        )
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
    canvas.clipRect(Offset.zero & size);
    _paintSky(canvas, size);
    for (final b in bubbles) {
      _paintBubble(canvas, b);
    }
    // Bubbles rise from behind the hills.
    _paintHills(canvas, size);
    for (final p in _pops) {
      _paintPop(canvas, p);
    }
    _drops.paint(canvas);
  }

  static final Path _cloud = Path.combine(
    PathOperation.union,
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(-40, 10), radius: 32))
      ..addOval(Rect.fromCircle(center: const Offset(40, 12), radius: 30)),
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, -8), radius: 44))
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-70, 0, 70, 42),
          const Radius.circular(21),
        ),
      ),
  );

  void _paintSky(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFFFE6C9),
    );
    // Flat sun with a slow breathing halo. It dozes; a touch wakes it up smiling, with
    // a bounce and a brighter halo, and it slowly falls asleep again.
    final sun = _sunCenter;
    final breathe = 1 + sin(_time * 2 * pi / Motion.idlePeriod) * 0.03;
    final joy = Curves.easeOut.transform(min(1.0, _sunJoy * 1.5));
    canvas.drawCircle(
      sun,
      (70 + 16 * joy) * breathe,
      Paint()
        ..color = Color.lerp(
          const Color(0x55FFB84C),
          const Color(0x88FFC861),
          joy,
        )!,
    );
    canvas.save();
    canvas.translate(sun.dx, sun.dy);
    canvas.scale(1 + _sunBounce * 0.08, 1 - _sunBounce * 0.08);
    canvas.rotate(sin(_time * 5) * 0.06 * joy);
    final disc = placed(crayonCircles[0], Offset.zero, _sunRadius);
    canvas.drawPath(disc, Paint()..color = Palette.sun);
    canvas.drawPath(disc, _outline(Palette.inkFor(Palette.sun)));
    paintFace(
      canvas,
      const Offset(0, 4),
      48,
      mood: sunAwake ? Mood.happy : Mood.sleepy,
      blush: Color.lerp(const Color(0x66FF7A8A), const Color(0xAAFF6F7F), joy)!,
    );
    canvas.restore();
    // Two clouds drifting very slowly.
    for (final (y, speed, scale) in [(0.22, 6.0, 0.9), (0.36, 4.0, 0.7)]) {
      final x =
          (size.width + 240) *
              ((_time * speed / (size.width + 240) + y * 3) % 1) -
          120;
      final m = Matrix4.identity()
        ..translateByDouble(x, size.height * y, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
      final cloud = _cloud.transform(m.storage);
      canvas.drawPath(
        cloud.shift(FlatShadow.offset),
        Paint()..color = FlatShadow.color,
      );
      canvas.drawPath(cloud, Paint()..color = const Color(0xFFFFFBF4));
      canvas.drawPath(cloud, _outline(const Color(0xFFE8C9A8)));
    }
  }

  void _paintHills(Canvas canvas, Size size) {
    final h = size.height, w = size.width;
    for (final hill in _hills) {
      final color = hill.$4;
      final path = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w + 12; x += 12) {
        path.lineTo(x, _hillY(x, hill));
      }
      path
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawPath(path, _outline(Palette.inkFor(color)));
    }
  }

  Paint _outline(Color color) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = Line.width
    ..strokeJoin = StrokeJoin.round;

  void _paintBubble(Canvas canvas, Bubble b) {
    // Bouncy birth, then a slow breathing squash while rising.
    final grow = Motion.poke.transform(min(1.0, b.age / 0.6));
    final squash =
        sin(_time * 2 * pi / Motion.idlePeriod * 1.6 + b.phase) *
        Motion.idleSquash *
        2;
    final r = b.radius * grow;
    if (r < 1) return;
    final shape = placed(
      crayonCircles[b.variant],
      b.position,
      r,
      sx: 1 + squash,
      sy: 1 - squash,
      angle: b.phase,
    );
    canvas.drawPath(
      shape,
      Paint()..color = Palette.light(b.tint).withValues(alpha: 0.38),
    );
    // Flat shade on the bottom-right (light comes from the top-left).
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawCircle(
      b.position + Offset(r * 0.35, r * 0.4),
      r * 0.85,
      Paint()..color = b.tint.withValues(alpha: 0.32),
    );
    canvas.restore();
    canvas.drawPath(shape, _outline(Palette.inkFor(b.tint)));
    // Flat highlight.
    canvas.drawOval(
      Rect.fromCenter(
        center: b.position + Offset(-r * 0.38, -r * 0.42),
        width: r * 0.42,
        height: r * 0.26,
      ),
      Paint()..color = const Color(0xE6FFFFFF),
    );
    canvas.drawCircle(
      b.position + Offset(-r * 0.12, -r * 0.6),
      r * 0.07,
      Paint()..color = const Color(0xCCFFFFFF),
    );
    if (b.face) {
      final touch = _lastTouch;
      final look = touch == null
          ? Offset.zero
          : (touch - b.position) / max(1.0, (touch - b.position).distance);
      // Blink briefly every few seconds, each bubble on its own beat.
      final blink = ((_time + b.phase) % 3.7) < 0.12 ? 1.0 : 0.0;
      paintFace(
        canvas,
        b.position + Offset(0, r * 0.08),
        r * 1.1,
        look: look,
        blink: blink,
      );
    }
  }

  /// A pop: short crayon strokes bursting outward, like a cartoon "pop!".
  void _paintPop(Canvas canvas, _Pop p) {
    final k = p.age / _Pop.life;
    final paint = Paint()
      ..color = Palette.inkFor(p.tint).withValues(alpha: 1 - k)
      ..strokeWidth = Line.width
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = i / 8 * 2 * pi + 0.2;
      final dir = Offset(cos(a), sin(a));
      final start = p.center + dir * p.radius * (0.8 + k * 0.5);
      canvas.drawLine(start, start + dir * p.radius * 0.35 * (1 - k), paint);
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
