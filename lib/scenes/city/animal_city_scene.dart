import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../common/animals.dart';
import '../common/fx.dart';

enum WalkerState { walking, greeting }

/// One character strolling through the city.
class Walker {
  Walker(this.kind, this.x, this.lane, this.speed, this.direction);

  final AnimalKind kind;

  /// Horizontal position as a fraction of the screen width.
  double x;

  /// 0 = back sidewalk, 1 = front sidewalk.
  final int lane;

  /// Fraction of the screen width per second.
  final double speed;
  double direction;
  WalkerState state = WalkerState.walking;
  double stateTime = 0;
  double walkPhase = 0;

  /// Smoothed pose values so state changes never pop.
  double wave = 0, look = 0, talk = 0;

  /// Seconds until this walker says its sound (lets group greetings stagger).
  double? voiceIn;
  Rect bounds = Rect.zero;
}

/// La Ciudad de los Animalitos: a few humanized animals stroll by. Touching one makes it
/// stop, turn to the child, wave and say its sound, then carry on. Swipes leave bubbles;
/// a palm makes everyone nearby wave together.
class AnimalCityScene extends StatefulWidget {
  const AnimalCityScene({super.key, this.random});

  final Random? random;

  /// How long a greeting lasts before the walker resumes.
  static const greetSeconds = 2.4;

  /// Extra hit margin around each character, in logical px.
  static const hitSlop = 36.0;

  @override
  State<AnimalCityScene> createState() => AnimalCitySceneState();
}

class AnimalCitySceneState extends State<AnimalCityScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;
  final _particles = ParticleField(capacity: 140);
  late final List<Walker> walkers = [
    Walker(AnimalKind.dog, 0.15, 1, 0.045, 1),
    Walker(AnimalKind.cat, 0.7, 0, 0.035, -1),
    Walker(AnimalKind.duck, 0.45, 1, 0.04, -1),
    Walker(AnimalKind.cow, 0.9, 0, 0.03, 1),
    Walker(AnimalKind.bird, 0.3, 0, 0.05, -1),
  ];
  double _time = 0;
  double _lastPop = 0;
  Size _size = Size.zero;

  @override
  void tick(double dt) {
    _time += dt;
    _particles.tick(dt);
    for (final w in walkers) {
      w.stateTime += dt;
      final greeting = w.state == WalkerState.greeting;
      if (greeting && w.stateTime > AnimalCityScene.greetSeconds) {
        w.state = WalkerState.walking;
        w.stateTime = 0;
      }
      if (w.state == WalkerState.walking) {
        w.x += w.speed * w.direction * dt;
        w.walkPhase += dt * 7;
        // Turn around at the edges so everyone stays on screen and reachable.
        if (w.x < 0.08 && w.direction < 0 || w.x > 0.92 && w.direction > 0) {
          w.direction = -w.direction;
        }
      }
      final ease = min(1.0, dt * 6);
      w.look += ((greeting ? 1 : 0) - w.look) * ease;
      final waving =
          greeting && w.stateTime < AnimalCityScene.greetSeconds - 0.4;
      w.wave += ((waving ? 1 : 0) - w.wave) * ease;
      w.talk = max(0, w.talk - dt * 1.6);

      final due = w.voiceIn;
      if (due != null) {
        w.voiceIn = due - dt;
        if (w.voiceIn! <= 0) {
          w.voiceIn = null;
          w.talk = 1;
          _engine.hit(
            w.kind.voice,
            volume: 0.5,
            // Gentle pitch variants so it never sounds identical twice.
            speed: 0.9 + _random.nextDouble() * 0.2,
            pan: w.x * 1.4 - 0.7,
          );
        }
      }
    }
  }

  void _greet(Walker w, {double delay = 0}) {
    if (w.state == WalkerState.greeting && w.stateTime < 0.6) return;
    w.state = WalkerState.greeting;
    w.stateTime = 0;
    w.voiceIn = delay;
  }

  Walker? _walkerAt(Offset p) {
    // Front lane first: it is drawn on top.
    final sorted = [...walkers]..sort((a, b) => b.lane - a.lane);
    for (final w in sorted) {
      if (w.bounds.inflate(AnimalCityScene.hitSlop).contains(p)) return w;
    }
    return null;
  }

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final w = _walkerAt(p.position);
    if (w != null) {
      HapticFeedback.lightImpact();
      _greet(w);
    }
  }

  @override
  void onTap(TouchPoint p) {
    if (_walkerAt(p.position) != null) return;
    _bubble(p.position, 3);
    _engine.hit('pop', volume: 0.3, speed: 0.8 + _random.nextDouble() * 0.6);
  }

  @override
  void onDragUpdate(TouchPoint p) {
    _bubble(p.position, 1);
    if (_time - _lastPop > 0.18) {
      _lastPop = _time;
      _engine.hit('pop', volume: 0.2, speed: 0.8 + _random.nextDouble() * 0.8);
    }
  }

  @override
  void onPalm(PalmEvent palm) {
    HapticFeedback.mediumImpact();
    final reach = max(palm.radius * 3, _size.width * 0.35);
    final near = walkers
        .where((w) => (w.bounds.center - palm.center).distance < reach)
        .toList();
    final group = near.isEmpty ? walkers : near;
    for (var i = 0; i < group.length; i++) {
      _greet(group[i], delay: i * 0.25);
    }
  }

  void _bubble(Offset at, int count) {
    for (var i = 0; i < count; i++) {
      _particles.add(
        Particle(
          position: at + Offset((_random.nextDouble() - 0.5) * 30, 0),
          velocity: Offset(
            (_random.nextDouble() - 0.5) * 40,
            -60 - _random.nextDouble() * 50,
          ),
          color: pastel[_random.nextInt(pastel.length)],
          size: 22 + _random.nextDouble() * 22,
          life: 1.8,
          shape: ParticleShape.bubble,
        ),
      );
    }
  }

  void _paint(Canvas canvas, Size size) {
    _size = size;
    final w = size.width, h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFCFEFFF),
    );

    // Buildings.
    final rnd = Random(7);
    var x = -10.0;
    var i = 0;
    while (x < w) {
      final bw = 90 + rnd.nextDouble() * 70;
      final bh = h * (0.3 + rnd.nextDouble() * 0.25);
      final top = h * 0.62 - bh;
      final rect = Rect.fromLTWH(x, top, bw, bh);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: const Radius.circular(14),
          topRight: const Radius.circular(14),
        ),
        Paint()..color = pastel[i % pastel.length],
      );
      for (var wy = top + 18; wy < h * 0.62 - 30; wy += 34) {
        for (var wx = x + 14; wx < x + bw - 24; wx += 28) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(wx, wy, 16, 20),
              const Radius.circular(4),
            ),
            Paint()..color = const Color(0xCCFFFFFF),
          );
        }
      }
      x += bw + 6;
      i++;
    }
    // Sidewalks: back lane and front lane.
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.62, w, h * 0.38),
      Paint()..color = const Color(0xFFEDE6DA),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.62, w, 6),
      Paint()..color = const Color(0xFFD8CFC0),
    );

    _particles.paint(canvas);

    final charH = min(h * 0.26, 230.0);
    final laneY = [h * 0.76, h * 0.95];
    final sorted = [...walkers]..sort((a, b) => a.lane - b.lane);
    for (final wk in sorted) {
      final feet = Offset(wk.x * w, laneY[wk.lane]);
      final height = wk.lane == 0 ? charH * 0.85 : charH;
      wk.bounds = Rect.fromLTRB(
        feet.dx - height * 0.35,
        feet.dy - height * 1.1,
        feet.dx + height * 0.35,
        feet.dy,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: feet,
          width: height * 0.5,
          height: height * 0.08,
        ),
        Paint()..color = const Color(0x22000000),
      );
      paintAnimal(
        canvas,
        wk.kind,
        feet,
        height,
        AnimalPose(
          walkPhase: wk.walkPhase,
          wave: wk.wave,
          talk: wk.talk * (0.5 + 0.5 * sin(_time * 20)).abs(),
          facing: wk.direction,
          lookAtViewer: wk.look,
        ),
        time: _time,
      );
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
