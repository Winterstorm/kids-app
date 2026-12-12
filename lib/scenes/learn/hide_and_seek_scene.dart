import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../design/tokens.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';
import '../common/things.dart';
import '../common/timeline.dart';

/// Hiding places, each teaching one position word.
enum HidingSpot {
  /// "detrás del arbusto"
  bush,

  /// "dentro de la caja"
  box,

  /// "debajo del balde"
  bucket;

  String get foundLine => 'found_$name';
}

enum HidePhase { showing, going, hidden, found, returning }

/// "Escondidas" (group 3): object permanence for the youngest, position words for the
/// older ones. The duck waves, then hides in plain sight behind the bush, inside the box
/// or under the bucket, and peeks out now and then. Touching the right place reveals it:
/// "¡Aquí está! Estaba detrás del arbusto." An empty place just wobbles (nothing is ever
/// "wrong") and the duck peeks out from where it really is.
class HideAndSeekScene extends StatefulWidget {
  const HideAndSeekScene({super.key, this.random});

  final Random? random;

  static const hitSlop = 20.0;

  /// Seconds between peeks while hidden, and how long a peek lasts.
  static const peekEvery = 3.5;
  static const peekSeconds = 1.3;

  @override
  State<HideAndSeekScene> createState() => HideAndSeekSceneState();
}

class HideAndSeekSceneState extends State<HideAndSeekScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;
  final _timeline = Timeline();
  final _sparks = ParticleField(capacity: 120);

  HidePhase phase = HidePhase.showing;
  HidingSpot spot = HidingSpot.bush;
  HidingSpot? _lastSpot;

  /// Seconds in the current phase.
  double _phaseTime = 0;

  /// 0..1 how far the duck is peeking out right now.
  double _peek = 0;
  double _peekClock = 0;

  /// Duck action (hop/flap) progress in seconds, or null.
  double? _duckAction;

  /// Per spot: seconds left of an "empty" wobble.
  final Map<HidingSpot, double> _wobble = {};

  /// Spot rectangles on screen (refreshed every frame) and the duck's home spot.
  final Map<HidingSpot, Rect> spotRects = {};
  Offset _home = Offset.zero;
  double _duckSize = 0;

  /// Lines said so far, newest last (for tests).
  @visibleForTesting
  final List<String> spoken = [];

  double get _time => _timeline.now;

  static const _goSeconds = 1.1;
  static const _bushJumpSeconds = 0.75;

  /// Where the duck stands once found at the bush: a little in front of (below) it.
  Offset _bushFront(Offset bushBase) => bushBase + Offset(0, _duckSize * 0.28);
  static const _returnSeconds = 1.0;

  @override
  void initState() {
    super.initState();
    _startRound(first: true);
  }

  void _setPhase(HidePhase p) {
    phase = p;
    _phaseTime = 0;
  }

  /// The duck waves from the middle, then goes to hide.
  void _startRound({bool first = false}) {
    _setPhase(HidePhase.showing);
    final options = HidingSpot.values.where((s) => s != _lastSpot).toList();
    spot = options[_random.nextInt(options.length)];
    _lastSpot = spot;
    _timeline
      ..after(first ? 0.8 : 0.4, () {
        _duckAction = 0;
        _engine.hit(_engine.variant('voice_duck', _random), volume: 0.6);
      })
      ..after(first ? 1.6 : 1.1, () => _say('hide_go'))
      ..after(first ? 2.6 : 2.1, () => _setPhase(HidePhase.going))
      ..after((first ? 2.6 : 2.1) + _goSeconds + 0.4, () {
        _setPhase(HidePhase.hidden);
        _peekClock = 0;
        _say('hide_where');
      });
  }

  void _say(String line) {
    spoken.add(line);
    _engine.say(line);
  }

  @override
  void tick(double dt) {
    _timeline.tick(dt);
    _phaseTime += dt;
    final a = _duckAction;
    if (a != null) {
      _duckAction = a + dt >= Thing.pato.actionSeconds ? null : a + dt;
    }
    for (final s in HidingSpot.values) {
      _wobble[s] = max(0, (_wobble[s] ?? 0) - dt);
    }
    if (phase == HidePhase.hidden) {
      _peekClock += dt;
      final cycle = _peekClock % HideAndSeekScene.peekEvery;
      final t =
          cycle - (HideAndSeekScene.peekEvery - HideAndSeekScene.peekSeconds);
      _peek = t > 0 ? sin(pi * t / HideAndSeekScene.peekSeconds) : 0;
    } else {
      _peek = 0;
    }
    _sparks.tick(dt);
  }

  HidingSpot? _spotAt(Offset p) {
    for (final e in spotRects.entries) {
      if (e.value.inflate(HideAndSeekScene.hitSlop).contains(p)) return e.key;
    }
    return null;
  }

  void _touchSpot(HidingSpot s) {
    if (phase != HidePhase.hidden) return;
    HapticFeedback.lightImpact();
    if (s == spot) {
      _setPhase(HidePhase.found);
      _timeline.clear();
      _duckAction = 0;
      _engine.hit(_engine.variant('voice_duck', _random), volume: 0.7);
      _burst(spotRects[s]!.topCenter, 12);
      _timeline
        ..after(0.6, () => _say(s.foundLine))
        ..after(3.6, () => _setPhase(HidePhase.returning))
        ..after(3.6 + _returnSeconds, _startRound);
    } else {
      // Empty: a little wobble, and the duck peeks out right away from its real spot.
      _wobble[s] = 0.6;
      _engine.hit(_engine.variant('pop', _random), volume: 0.25, speed: 0.8);
      _peekClock =
          HideAndSeekScene.peekEvery - HideAndSeekScene.peekSeconds + 0.05;
    }
  }

  void _burst(Offset at, int count) {
    for (var i = 0; i < count; i++) {
      final ang = -pi / 2 + (_random.nextDouble() - 0.5) * 2.2;
      _sparks.add(
        Particle(
          position: at,
          velocity:
              Offset(cos(ang), sin(ang)) * (100 + _random.nextDouble() * 90),
          color: Palette.accents[_random.nextInt(Palette.accents.length)],
          size: 9 + _random.nextDouble() * 6,
          life: 1.0,
          gravity: 140,
          shape: i.isEven ? ParticleShape.petal : ParticleShape.dot,
        ),
      );
    }
  }

  bool _onDuck(Offset p) =>
      (p - (_home + thingCenter * (_duckSize / thingHeight))).distance <
      _duckSize * 0.6;

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final s = _spotAt(p.position);
    if (s != null) {
      _touchSpot(s);
    } else if (phase == HidePhase.showing && _onDuck(p.position)) {
      _duckAction = 0;
      _engine.hit(_engine.variant('voice_duck', _random), volume: 0.6);
    }
  }

  @override
  void onTap(TouchPoint p) {
    if (_spotAt(p.position) != null) return;
    _burst(p.position, 4);
  }

  @override
  void onPalm(PalmEvent palm) {
    // A palm over the hiding places counts as looking everywhere: the duck is found.
    if (phase == HidePhase.hidden) _touchSpot(spot);
  }

  // ---- Rendering -------------------------------------------------------------------

  /// Spot centers (fractions of the screen) by orientation.
  static const _landscape = {
    HidingSpot.bush: Offset(0.2, 0.84),
    HidingSpot.box: Offset(0.5, 0.86),
    HidingSpot.bucket: Offset(0.8, 0.84),
  };
  static const _portrait = {
    HidingSpot.bush: Offset(0.27, 0.62),
    HidingSpot.box: Offset(0.73, 0.62),
    HidingSpot.bucket: Offset(0.5, 0.88),
  };

  void _paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _paintGarden(canvas, size);
    final landscape = size.width > size.height;
    _duckSize = landscape
        ? min(size.height * 0.3, size.width * 0.14)
        : min(size.width * 0.24, size.height * 0.12);
    final d = _duckSize;
    _home = landscape
        ? Offset(size.width * 0.5, size.height * 0.48)
        : Offset(size.width * 0.5, size.height * 0.36);
    final bases = {
      for (final e in (landscape ? _landscape : _portrait).entries)
        e.key: Offset(e.value.dx * size.width, e.value.dy * size.height),
    };
    for (final s in HidingSpot.values) {
      final b = bases[s]!;
      spotRects[s] = switch (s) {
        HidingSpot.bush => Rect.fromLTRB(
          b.dx - d * 0.8,
          b.dy - d * 1.05,
          b.dx + d * 0.8,
          b.dy,
        ),
        HidingSpot.box => Rect.fromLTRB(
          b.dx - d * 0.7,
          b.dy - d * 0.8,
          b.dx + d * 0.7,
          b.dy,
        ),
        HidingSpot.bucket => Rect.fromLTRB(
          b.dx - d * 0.62,
          b.dy - d * 1.1,
          b.dx + d * 0.62,
          b.dy,
        ),
      };
    }

    final pose = ThingPose(
      action: _duckAction == null
          ? null
          : (_duckAction! / Thing.pato.actionSeconds).clamp(0.0, 1.0),
      time: _time,
    );
    final duckBase = _duckBase(bases);
    final duckHidden = phase == HidePhase.hidden || phase == HidePhase.found;

    for (final s in HidingSpot.values) {
      final b = bases[s]!;
      final r = spotRects[s]!;
      final wobble = sin((_wobble[s] ?? 0) * 30) * (_wobble[s] ?? 0) * 0.12;
      final here = duckHidden && s == spot;
      switch (s) {
        case HidingSpot.bush:
          // Behind: the duck is drawn first and peeks out sideways. When found it jumps
          // up over the bush (still behind it) and lands in front of it.
          final found = here && phase == HidePhase.found;
          final jump = found ? min(1.0, _phaseTime / _bushJumpSeconds) : 0.0;
          final rising = found && jump < 0.4;
          if (here && !found) {
            paintThing(
              canvas,
              Thing.pato,
              b + Offset(r.width * 0.55 * _peek * 0.6, -d * 0.05),
              d,
              pose,
            );
          } else if (rising) {
            final up = Curves.easeOut.transform(jump / 0.4) * r.height;
            paintThing(canvas, Thing.pato, b - Offset(0, up), d, pose);
          }
          _paintBush(canvas, r, wobble + (here ? _peek * 0.04 : 0));
          if (found && !rising) {
            // Falls from above the bush to its spot just in front of it.
            final f = Curves.bounceOut.transform((jump - 0.4) / 0.6);
            final from = b - Offset(0, r.height);
            final to = _bushFront(b);
            paintThing(canvas, Thing.pato, Offset.lerp(from, to, f)!, d, pose);
          }
        case HidingSpot.box:
          // Inside: the duck rises above the rim; its lower part stays hidden by the box.
          if (here) {
            final up = phase == HidePhase.found
                ? Curves.easeOutBack.transform(min(1.0, _phaseTime / 0.45)) *
                      0.75
                : _peek * 0.45;
            canvas.save();
            canvas.clipRect(
              Rect.fromLTRB(r.left - d, 0, r.right + d, r.top + r.height * 0.2),
            );
            paintThing(
              canvas,
              Thing.pato,
              Offset(b.dx, r.top + d * (1.02 - up)),
              d,
              pose,
            );
            canvas.restore();
          }
          _paintBox(canvas, r, wobble);
        case HidingSpot.bucket:
          // Under: the bucket lifts to show the duck's feet, or all of it when found.
          var lift = 0.0;
          if (here) {
            lift = phase == HidePhase.found
                ? Curves.easeOutBack.transform(min(1.0, _phaseTime / 0.5)) *
                      d *
                      1.25
                : _peek * d * 0.22;
            paintThing(canvas, Thing.pato, b, d * 0.92, pose);
          } else if ((_wobble[s] ?? 0) > 0) {
            lift = sin(pi * (_wobble[s]! / 0.6)) * d * 0.25;
          }
          _paintBucket(
            canvas,
            r.shift(Offset(0, -lift)),
            here && phase == HidePhase.found ? 0.2 : wobble,
          );
      }
    }

    // In the open (waving, walking to hide, coming back) the duck is drawn on top.
    if (duckBase != null) paintThing(canvas, Thing.pato, duckBase, d, pose);
    _sparks.paint(canvas);
  }

  /// Where the duck is drawn in the open, or null while it is inside a hiding place.
  Offset? _duckBase(Map<HidingSpot, Offset> bases) {
    final target = spot == HidingSpot.bush
        ? _bushFront(bases[spot]!)
        : bases[spot]! + Offset(0, -_duckSize * 0.1);
    Offset arc(Offset a, Offset b, double t) {
      final e = Curves.easeInOut.transform(t.clamp(0.0, 1.0));
      // Little hops along the way.
      final hop =
          sin(pi * (t * 3 % 1)).abs() * _duckSize * 0.25 +
          sin(pi * t) * _duckSize * 0.3;
      return Offset.lerp(a, b, e)! - Offset(0, hop);
    }

    return switch (phase) {
      HidePhase.showing => _home,
      HidePhase.going =>
        _phaseTime < _goSeconds
            ? arc(_home, target, _phaseTime / _goSeconds)
            : null,
      HidePhase.returning => arc(target, _home, _phaseTime / _returnSeconds),
      _ => null,
    };
  }

  void _paintGarden(Canvas canvas, Size size) {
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
    final h = size.height, w = size.width;
    final grassTop = h * (w > h ? 0.62 : 0.5);
    final grass = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w + 12; x += 12) {
      grass.lineTo(x, grassTop + sin(x / w * pi * 2 + 0.6) * h * 0.02);
    }
    grass
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(grass, Paint()..color = Palette.light(Palette.leaf));
    canvas.drawPath(grass, _ink(Palette.inkFor(Palette.leaf)));
  }

  Paint _ink(Color c) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = Line.width
    ..strokeJoin = StrokeJoin.round;

  void _paintBush(Canvas canvas, Rect r, double sway) {
    canvas.save();
    canvas.translate(r.bottomCenter.dx, r.bottom);
    canvas.rotate(sway);
    canvas.translate(-r.bottomCenter.dx, -r.bottom);
    final u = r.width / 2;
    var bush = Path();
    for (final (dx, dy, rad, v) in [
      (-0.55, -0.42, 0.48, 0),
      (0.55, -0.42, 0.48, 1),
      (0.0, -0.62, 0.6, 2),
      (-0.25, -0.3, 0.5, 3),
      (0.3, -0.3, 0.5, 4),
    ]) {
      bush = Path.combine(
        PathOperation.union,
        bush,
        placed(
          crayonCircles[v],
          Offset(r.center.dx + dx * u, r.bottom + dy * r.height),
          rad * u,
        ),
      );
    }
    canvas.drawPath(
      bush.shift(FlatShadow.offset),
      Paint()..color = FlatShadow.color,
    );
    canvas.drawPath(bush, Paint()..color = Palette.leaf);
    canvas.save();
    canvas.clipPath(bush);
    canvas.drawCircle(
      Offset(r.center.dx + u * 0.5, r.bottom),
      u * 0.8,
      Paint()..color = Palette.inkFor(Palette.leaf).withValues(alpha: 0.35),
    );
    canvas.restore();
    for (final (dx, dy) in [(-0.4, -0.6), (0.2, -0.8), (0.5, -0.5)]) {
      canvas.drawCircle(
        Offset(r.center.dx + dx * u, r.bottom + dy * r.height),
        u * 0.07,
        Paint()..color = Palette.pink,
      );
    }
    canvas.drawPath(bush, _ink(Palette.inkFor(Palette.leaf)));
    canvas.restore();
  }

  void _paintBox(Canvas canvas, Rect r, double wobble) {
    canvas.save();
    canvas.translate(r.bottomCenter.dx, r.bottom);
    canvas.rotate(wobble);
    canvas.translate(-r.bottomCenter.dx, -r.bottom);
    const cardboard = Color(0xFFE2B47C);
    final ink = _ink(Palette.inkFor(cardboard));
    // Open flaps leaning out.
    for (final s in [-1.0, 1.0]) {
      final x = s < 0 ? r.left : r.right;
      final flap = Path()
        ..moveTo(x, r.top)
        ..lineTo(x + s * r.width * 0.28, r.top - r.height * 0.22)
        ..lineTo(r.center.dx + s * r.width * 0.12, r.top - r.height * 0.2)
        ..lineTo(r.center.dx, r.top)
        ..close();
      canvas.drawPath(
        flap,
        Paint()..color = Color.lerp(cardboard, Colors.white, 0.25)!,
      );
      canvas.drawPath(flap, ink);
    }
    final front = RRect.fromRectAndRadius(r, const Radius.circular(6));
    canvas.drawRRect(
      front.shift(FlatShadow.offset),
      Paint()..color = FlatShadow.color,
    );
    canvas.drawRRect(front, Paint()..color = cardboard);
    canvas.drawRect(
      Rect.fromLTWH(
        r.center.dx - r.width * 0.08,
        r.top,
        r.width * 0.16,
        r.height * 0.45,
      ),
      Paint()..color = Color.lerp(cardboard, Palette.ink, 0.12)!,
    );
    canvas.drawRRect(front, ink);
    canvas.restore();
  }

  void _paintBucket(Canvas canvas, Rect r, double wobble) {
    canvas.save();
    canvas.translate(r.bottomCenter.dx, r.bottom);
    canvas.rotate(wobble);
    canvas.translate(-r.bottomCenter.dx, -r.bottom);
    const blue = Palette.sky;
    // Upside-down bucket: wide at the bottom, narrow on top.
    final body = Path()
      ..moveTo(r.left, r.bottom)
      ..lineTo(r.left + r.width * 0.14, r.top + r.height * 0.08)
      ..quadraticBezierTo(
        r.center.dx,
        r.top - r.height * 0.04,
        r.right - r.width * 0.14,
        r.top + r.height * 0.08,
      )
      ..lineTo(r.right, r.bottom)
      ..close();
    canvas.drawPath(
      body.shift(FlatShadow.offset),
      Paint()..color = FlatShadow.color,
    );
    canvas.drawPath(body, Paint()..color = blue);
    canvas.save();
    canvas.clipPath(body);
    canvas.drawRect(
      Rect.fromLTWH(
        r.left,
        r.bottom - r.height * 0.16,
        r.width,
        r.height * 0.16,
      ),
      Paint()..color = Palette.inkFor(blue).withValues(alpha: 0.35),
    );
    canvas.drawRect(
      Rect.fromLTWH(r.left + r.width * 0.22, r.top, r.width * 0.1, r.height),
      Paint()..color = Colors.white.withValues(alpha: 0.4),
    );
    canvas.restore();
    canvas.drawPath(body, _ink(Palette.inkFor(blue)));
    canvas.restore();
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
