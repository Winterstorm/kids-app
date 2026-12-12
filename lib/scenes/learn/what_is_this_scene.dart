import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../design/tokens.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';
import '../common/things.dart';

/// One object on its rug.
class ThingSlot {
  ThingSlot(this.thing);

  Thing thing;

  /// Touch action progress in seconds, or null when idle.
  double? actionTime;

  /// 0 hidden .. 1 fully in (entering pops in with an overshoot).
  double shown = 0;
  bool leaving = false;

  /// Delay before entering, to stagger a new set.
  double enterDelay = 0;

  /// Seconds left before a drag can trigger this object again.
  double dragCooldown = 0;

  /// Body circle on screen, refreshed every frame.
  Offset center = Offset.zero;
  double radius = 0;

  double? get action => actionTime == null
      ? null
      : (actionTime! / thing.actionSeconds).clamp(0.0, 1.0);
}

/// Something scheduled for scene time [at] (a line to say, or changing the set).
class _Pending {
  _Pending(this.at, this.run);
  final double at;
  final void Function() run;
}

/// "¿Qué es esto?" (group 3): two or three everyday objects on rugs. Touching one makes
/// it do its thing (the ball bounces, the duck hops) and the voice names it twice,
/// excited then calm: "¡Pelota! Una pelota." After a few namings the objects wave off
/// and a new set comes in. Nothing can go wrong: every touch gets an answer.
class WhatIsThisScene extends StatefulWidget {
  const WhatIsThisScene({super.key, this.random});

  final Random? random;

  /// Objects on screen at once (plan rule: two or three options).
  static const perSet = 3;

  /// Namings before the set changes.
  static const namingsPerSet = 6;

  /// Extra hit margin around each object, in logical px.
  static const hitSlop = 24.0;

  @override
  State<WhatIsThisScene> createState() => WhatIsThisSceneState();
}

class WhatIsThisSceneState extends State<WhatIsThisScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;
  final _sparks = ParticleField(capacity: 120);
  final List<_Pending> _pending = [];
  double _time = 0;
  int _namings = 0;
  Offset? _lastTouch;
  String? _lastQuack;

  late final List<ThingSlot> slots = _newSet(const []);

  /// Lines said so far, newest last (for tests).
  @visibleForTesting
  final List<String> spoken = [];

  List<ThingSlot> _newSet(List<Thing> previous) {
    // Keep at most one object from the previous set so each set feels new.
    final fresh = Thing.values.where((t) => !previous.contains(t)).toList()
      ..shuffle(_random);
    final kept = previous.toList()..shuffle(_random);
    final pick = [...fresh, ...kept].take(WhatIsThisScene.perSet).toList()
      ..shuffle(_random);
    return [
      for (final (i, t) in pick.indexed)
        ThingSlot(t)..enterDelay = 0.15 + i * 0.18,
    ];
  }

  @override
  void tick(double dt) {
    _time += dt;
    for (final s in slots) {
      if (s.enterDelay > 0) {
        s.enterDelay -= dt;
      } else if (s.leaving) {
        s.shown = max(0, s.shown - dt * 3);
      } else {
        s.shown = min(1, s.shown + dt * 2.5);
      }
      s.dragCooldown = max(0, s.dragCooldown - dt);
      final at = s.actionTime;
      if (at != null) {
        s.actionTime = at + dt;
        if (s.actionTime! >= s.thing.actionSeconds) s.actionTime = null;
      }
    }
    // Once the old set has left, bring in the new one.
    if (slots.isNotEmpty && slots.every((s) => s.leaving && s.shown == 0)) {
      final previous = [for (final s in slots) s.thing];
      slots
        ..clear()
        ..addAll(_newSet(previous));
    }
    for (final p in [..._pending]) {
      if (_time < p.at) continue;
      _pending.remove(p);
      p.run();
    }
    _sparks.tick(dt);
  }

  ThingSlot? _slotAt(Offset p) {
    for (final s in slots) {
      if (s.shown < 0.5 || s.leaving) continue;
      if ((s.center - p).distance <= s.radius + WhatIsThisScene.hitSlop) {
        return s;
      }
    }
    return null;
  }

  /// Animate first, then name (attention is already on the object when the word comes).
  void _touch(ThingSlot s, {bool speak = true}) {
    HapticFeedback.lightImpact();
    s.actionTime = 0;
    _burst(s.center, s.radius, 6);
    if (!speak) return;
    // A new touch replaces whatever was about to be said.
    _pending.clear();
    var at = _time + 0.12;
    if (s.thing == Thing.pato) {
      // The duck quacks first, then it is named.
      final quack = _engine.variant('voice_duck', _random, avoid: _lastQuack);
      _lastQuack = quack;
      _engine.hit(quack, volume: 0.7);
      at += 0.7;
    }
    _pending
      ..add(_Pending(at, () => _say(s.thing.word)))
      ..add(_Pending(at + 1.0, () => _say(s.thing.phrase)));
    _namings++;
    if (_namings % WhatIsThisScene.namingsPerSet == 0) {
      // Let this naming finish, then wave the set off.
      _pending.add(_Pending(at + 2.6, _changeSet));
    }
  }

  void _say(String line) {
    spoken.add(line);
    _engine.say(line);
  }

  void _burst(Offset at, double radius, int count) {
    for (var i = 0; i < count; i++) {
      final a = _random.nextDouble() * 2 * pi;
      _sparks.add(
        Particle(
          position: at + Offset(cos(a), sin(a)) * radius * 0.9,
          velocity: Offset(cos(a), sin(a)) * (60 + _random.nextDouble() * 50),
          color: Palette.accents[_random.nextInt(Palette.accents.length)],
          size: 7 + _random.nextDouble() * 5,
          life: 0.7,
        ),
      );
    }
  }

  void _changeSet() {
    for (final s in slots) {
      s.leaving = true;
    }
  }

  @override
  void onTouchDown(TouchPoint p) {
    _lastTouch = p.position;
    if (p.isPalm) return;
    final s = _slotAt(p.position);
    if (s != null) {
      s.dragCooldown = 1.2;
      _touch(s);
    }
  }

  @override
  void onTap(TouchPoint p) {
    if (_slotAt(p.position) != null) return;
    // Empty spots still answer, softly.
    _burst(p.position, 4, 5);
    _engine.hit(
      _engine.variant('pop', _random),
      volume: 0.2,
      speed: 1.2 + _random.nextDouble() * 0.4,
    );
  }

  @override
  void onDragUpdate(TouchPoint p) {
    _lastTouch = p.position;
    final s = _slotAt(p.position);
    if (s != null && s.dragCooldown == 0) {
      s.dragCooldown = 1.2;
      _touch(s);
    }
  }

  @override
  void onPalm(PalmEvent palm) {
    // Everyone does their thing together; no naming, it would be a jumble.
    HapticFeedback.mediumImpact();
    for (final s in slots) {
      if (s.shown > 0.5 && !s.leaving) _touch(s, speak: false);
    }
  }

  // ---- Rendering -------------------------------------------------------------------

  void _paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _paintRoom(canvas, size);
    final landscape = size.width > size.height;
    final n = slots.length;
    final thingSize = landscape
        ? min(size.width * 0.22, size.height * 0.42)
        : min(size.width * 0.46, size.height * 0.19);
    for (final (i, s) in slots.indexed) {
      final f = (i + 0.5) / n;
      final base = landscape
          ? Offset(size.width * (0.12 + f * 0.76), size.height * 0.74)
          : _portraitBase(size, i, n, thingSize);
      _paintRug(canvas, base, thingSize, i);
      final pop = s.leaving
          ? Curves.easeIn.transform(s.shown)
          : Curves.elasticOut.transform(s.shown.clamp(0.0, 1.0));
      if (pop <= 0.01) continue;
      final k = thingSize * pop;
      s.center = base + thingCenter * (k / thingHeight);
      s.radius = k * 0.5;
      final look = _lastTouch == null
          ? Offset.zero
          : Offset.fromDirection((_lastTouch! - s.center).direction);
      paintThing(
        canvas,
        s.thing,
        base,
        k,
        ThingPose(action: s.action, time: _time + i * 1.7, look: look),
      );
    }
    _sparks.paint(canvas);
  }

  /// Small zigzag whose horizontal balance is centered (left, right, middle).
  static const _portraitX = [0.41, 0.59, 0.5];

  /// In portrait the objects stack in a column. They are spaced by their visual centers
  /// (they grow up from their base), so the group sits in the middle of the screen.
  Offset _portraitBase(Size size, int i, int n, double thingSize) {
    final spread = size.height * 0.62;
    final centerY =
        size.height / 2 + (n == 1 ? 0 : (i / (n - 1) - 0.5) * spread);
    final x = n == 1 ? 0.5 : _portraitX[i % _portraitX.length];
    // The body center sits [thingCenter] above the base; the rug adds a little below.
    return Offset(
      size.width * x,
      centerY - thingCenter.dy * thingSize / thingHeight,
    );
  }

  /// Soft daylight room: blue wall fading to paper, a low window of sky, and a floor.
  void _paintRoom(Canvas canvas, Size size) {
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
    // A big rounded floor band in landscape, where the rugs sit in a row.
    if (size.width <= size.height) return;
    final floor = RRect.fromRectAndCorners(
      Rect.fromLTRB(-20, size.height * 0.62, size.width + 20, size.height + 40),
      topLeft: const Radius.circular(60),
      topRight: const Radius.circular(60),
    );
    canvas.drawRRect(floor, Paint()..color = const Color(0xFFFFE9B8));
    canvas.drawRRect(
      floor,
      Paint()
        ..color = Palette.inkFor(Palette.lemon)
        ..style = PaintingStyle.stroke
        ..strokeWidth = Line.width,
    );
  }

  static const _rugColors = [Palette.pink, Palette.mint, Palette.lilac];

  void _paintRug(Canvas canvas, Offset base, double size, int i) {
    final color = _rugColors[i % _rugColors.length];
    final rug = Rect.fromCenter(
      center: base + Offset(0, size * 0.02),
      width: size * 1.15,
      height: size * 0.3,
    );
    canvas.drawOval(rug, Paint()..color = Palette.light(color));
    canvas.drawOval(
      rug,
      Paint()
        ..color = Palette.inkFor(color)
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
