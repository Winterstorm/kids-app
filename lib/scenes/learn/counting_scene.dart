import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../design/tokens.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';
import '../common/things.dart';
import '../common/timeline.dart';

/// One duckling in the row.
class Duckling {
  /// 0 not counted yet, otherwise the number it got (in touch order).
  int number = 0;

  /// Seconds since it was counted (drives the badge pop), or since the last hop.
  double badgeTime = 0;
  double? action;
  double wiggle = 0;
  double phase = 0;
  Offset center = Offset.zero;
  double radius = 0;
}

/// "Uno, dos, tres" (group 3, 18 months+): counting and "how many". One to three
/// ducklings waddle in. Each touch on a duckling not yet counted makes it hop, puts a
/// number above it and says the number aloud, in touch order (one-to-one
/// correspondence). When all are counted the voice says the total ("¡Tres patitos!"),
/// they hop together and waddle off; a new group comes in.
class CountingScene extends StatefulWidget {
  const CountingScene({super.key, this.random, this.maxCount = 3});

  final Random? random;

  /// Largest group shown (lines exist up to five).
  final int maxCount;

  static const hitSlop = 22.0;

  /// Seconds without a touch before an uncounted duckling wiggles.
  static const hintAfter = 6.0;

  @override
  State<CountingScene> createState() => CountingSceneState();
}

enum CountPhase { entering, counting, done, leaving }

class CountingSceneState extends State<CountingScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;
  final _timeline = Timeline();
  final _sparks = ParticleField(capacity: 120);

  final List<Duckling> ducks = [];
  CountPhase phase = CountPhase.entering;
  double _phaseTime = 0;
  int counted = 0;
  int _lastSize = 0;
  double _idle = 0;

  /// Lines said so far, newest last (for tests).
  @visibleForTesting
  final List<String> spoken = [];

  double get _time => _timeline.now;

  static const _walkSeconds = 1.6;

  @override
  void initState() {
    super.initState();
    _newGroup();
  }

  void _setPhase(CountPhase p) {
    phase = p;
    _phaseTime = 0;
  }

  void _newGroup() {
    final sizes = [
      for (var n = 1; n <= widget.maxCount; n++)
        if (n != _lastSize) n,
    ];
    final n = sizes[_random.nextInt(sizes.length)];
    _lastSize = n;
    counted = 0;
    _idle = 0;
    ducks
      ..clear()
      ..addAll([
        for (var i = 0; i < n; i++)
          Duckling()..phase = _random.nextDouble() * 2 * pi,
      ]);
    _setPhase(CountPhase.entering);
    _timeline.after(_walkSeconds, () => _setPhase(CountPhase.counting));
  }

  void _say(String line) {
    spoken.add(line);
    _engine.say(line);
  }

  @override
  void tick(double dt) {
    _timeline.tick(dt);
    _phaseTime += dt;
    for (final d in ducks) {
      d.badgeTime += dt;
      final a = d.action;
      if (a != null) {
        d.action = a + dt >= Thing.pato.actionSeconds ? null : a + dt;
      }
      d.wiggle = max(0, d.wiggle - dt * 0.8);
    }
    if (phase == CountPhase.counting) {
      _idle += dt;
      if (_idle > CountingScene.hintAfter) {
        _idle = 0;
        ducks.where((d) => d.number == 0).firstOrNull?.wiggle = 1;
      }
    }
    _sparks.tick(dt);
  }

  Duckling? _duckAt(Offset p) {
    for (final d in ducks) {
      if ((p - d.center).distance < d.radius + CountingScene.hitSlop) return d;
    }
    return null;
  }

  void _touch(Duckling d) {
    if (phase != CountPhase.counting) return;
    HapticFeedback.lightImpact();
    d.action = 0;
    _idle = 0;
    if (d.number != 0) {
      // Already counted: a little quack, no number.
      _engine.hit(_engine.variant('voice_duck', _random), volume: 0.4);
      return;
    }
    counted++;
    d.number = counted;
    d.badgeTime = 0;
    _engine.hit('inst_bell_${(counted + 1).clamp(0, 7)}', volume: 0.35);
    _say('num_$counted');
    _burst(d.center - Offset(0, d.radius * 1.4), 5);
    if (counted == ducks.length) {
      _setPhase(CountPhase.done);
      _timeline
        ..after(0.9, () {
          _say('total_$counted');
          for (final x in ducks) {
            x.action = 0;
          }
          _engine.hit(_engine.variant('voice_duck', _random), volume: 0.5);
        })
        ..after(3.4, () => _setPhase(CountPhase.leaving))
        ..after(3.4 + _walkSeconds, _newGroup);
    }
  }

  void _burst(Offset at, int count) {
    for (var i = 0; i < count; i++) {
      final ang = -pi / 2 + (_random.nextDouble() - 0.5) * 2.2;
      _sparks.add(
        Particle(
          position: at,
          velocity:
              Offset(cos(ang), sin(ang)) * (80 + _random.nextDouble() * 80),
          color: i.isEven ? Palette.sun : Palette.coral,
          size: 8 + _random.nextDouble() * 5,
          life: 0.9,
          gravity: 120,
          shape: ParticleShape.dot,
        ),
      );
    }
  }

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final d = _duckAt(p.position);
    if (d != null) _touch(d);
  }

  @override
  void onTap(TouchPoint p) {
    if (_duckAt(p.position) != null) return;
    _burst(p.position, 3);
  }

  @override
  void onPalm(PalmEvent palm) {
    // A palm counts the next duckling.
    final next = ducks.where((d) => d.number == 0).firstOrNull;
    if (next != null) _touch(next);
  }

  // ---- Rendering -------------------------------------------------------------------

  void _paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final landscape = size.width > size.height;
    _paintPond(canvas, size, landscape);
    final n = ducks.length;
    if (n == 0) return;
    final duckSize = landscape
        ? min(size.height * 0.3, size.width * 0.16)
        : min(size.width * 0.24, size.height * 0.14);
    final gap = min(duckSize * 1.6, size.width * 0.8 / max(1, n - 1));
    final y = size.height * (landscape ? 0.82 : 0.72);
    // Walk in from the left, walk out to the right.
    final walk = switch (phase) {
      CountPhase.entering =>
        -(1 - Curves.easeOut.transform(min(1.0, _phaseTime / _walkSeconds))) *
            size.width,
      CountPhase.leaving =>
        Curves.easeIn.transform(min(1.0, _phaseTime / _walkSeconds)) *
            size.width,
      _ => 0.0,
    };
    final walking = phase == CountPhase.entering || phase == CountPhase.leaving;
    for (final (i, d) in ducks.indexed) {
      final x = size.width / 2 + (i - (n - 1) / 2) * gap + walk;
      final waddle = walking
          ? sin(_time * 14 + d.phase).abs() * duckSize * 0.06
          : 0.0;
      final wiggle = sin(_time * 18) * d.wiggle * duckSize * 0.05;
      final base = Offset(x + wiggle, y - waddle);
      d.radius = duckSize * 0.55;
      d.center = base + thingCenter * (duckSize / thingHeight);
      paintThing(
        canvas,
        Thing.pato,
        base,
        duckSize,
        ThingPose(
          action: d.action == null
              ? null
              : (d.action! / Thing.pato.actionSeconds).clamp(0.0, 1.0),
          time: _time + d.phase,
        ),
      );
      if (d.number != 0) {
        final pop = Curves.elasticOut.transform(min(1.0, d.badgeTime / 0.6));
        _paintBadge(
          canvas,
          d.center - Offset(0, duckSize * 1.05),
          duckSize * 0.32 * pop,
          d.number,
        );
      }
    }
    if (phase == CountPhase.done && _phaseTime > 0.9) {
      // The total, big, over the group.
      final pop = Curves.elasticOut.transform(
        min(1.0, (_phaseTime - 0.9) / 0.7),
      );
      final at = Offset(size.width / 2, size.height * (landscape ? 0.2 : 0.24));
      _paintBadge(canvas, at, duckSize * 0.55 * pop, n, color: Palette.coral);
    }
    _sparks.paint(canvas);
  }

  void _paintBadge(
    Canvas canvas,
    Offset c,
    double r,
    int number, {
    Color color = Palette.sun,
  }) {
    if (r <= 1) return;
    canvas.drawCircle(
      c + FlatShadow.offset,
      r,
      Paint()..color = FlatShadow.color,
    );
    canvas.drawCircle(c, r, Paint()..color = color);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Palette.inkFor(color)
        ..style = PaintingStyle.stroke
        ..strokeWidth = Line.width,
    );
    final text = TextPainter(
      text: TextSpan(
        text: '$number',
        style: TextStyle(
          color: Palette.ink,
          fontSize: r * 1.35,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, c - Offset(text.width / 2, text.height / 2));
  }

  void _paintPond(Canvas canvas, Size size, bool landscape) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFD3ECFA), Palette.paper],
        ).createShader(rect),
    );
    final w = size.width, h = size.height;
    final grassTop = h * (landscape ? 0.5 : 0.48);
    final grass = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w + 12; x += 12) {
      grass.lineTo(x, grassTop + sin(x / w * pi * 2 + 1.4) * h * 0.02);
    }
    grass
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(grass, Paint()..color = Palette.light(Palette.leaf));
    final ink = Paint()
      ..color = Palette.inkFor(Palette.leaf)
      ..style = PaintingStyle.stroke
      ..strokeWidth = Line.width;
    canvas.drawPath(grass, ink);
    // A small pond off to the side, behind the ducklings.
    final pond = Rect.fromCenter(
      center: Offset(
        w * (landscape ? 0.8 : 0.7),
        grassTop + h * (landscape ? 0.09 : 0.06),
      ),
      width: w * (landscape ? 0.28 : 0.46),
      height: h * (landscape ? 0.09 : 0.05),
    );
    canvas.drawOval(pond, Paint()..color = Palette.sky);
    canvas.drawOval(
      pond
          .deflate(pond.height * 0.22)
          .shift(Offset(-pond.width * 0.08, -pond.height * 0.08)),
      Paint()..color = Colors.white.withValues(alpha: 0.3),
    );
    canvas.drawOval(
      pond,
      Paint()
        ..color = Palette.inkFor(Palette.sky)
        ..style = PaintingStyle.stroke
        ..strokeWidth = Line.width,
    );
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
