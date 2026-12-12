import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../design/tokens.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';
import '../common/things.dart';
import '../common/timeline.dart';

/// "¿Dónde está…?" (group 3, 18 months+): receptive vocabulary, understanding a word
/// before saying it. Two objects on rugs; the voice asks "¿Dónde está la pelota?".
/// Touching the right one makes it act and the voice answers "¡Aquí está la pelota!".
/// Touching the other one is never wrong: it acts, introduces itself ("Es el pan.") and
/// the question comes again. After a while without an answer the right one wiggles.
class WhereIsScene extends StatefulWidget {
  const WhereIsScene({super.key, this.random});

  final Random? random;

  static const hitSlop = 24.0;

  /// Seconds without an answer before the hint.
  static const hintAfter = 7.0;

  @override
  State<WhereIsScene> createState() => WhereIsSceneState();
}

class WhereIsSceneState extends State<WhereIsScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;
  final _timeline = Timeline();
  final _sparks = ParticleField(capacity: 120);
  final Map<ThingSlot, double> _wiggle = {};

  final List<ThingSlot> slots = [];

  /// The object being asked about this round.
  Thing? target;
  Thing? _lastTarget;
  bool asking = false;
  double _waiting = 0;

  /// Lines said so far, newest last (for tests).
  @visibleForTesting
  final List<String> spoken = [];

  double get _time => _timeline.now;

  @override
  void initState() {
    super.initState();
    _newRound();
  }

  void _newRound() {
    final things = Thing.values.toList()..shuffle(_random);
    final t = things.firstWhere((x) => x != _lastTarget);
    final other = things.firstWhere((x) => x != t);
    _lastTarget = t;
    target = t;
    final pair = [t, other]..shuffle(_random);
    slots
      ..clear()
      ..addAll([
        for (final (i, x) in pair.indexed)
          ThingSlot(x)..enterDelay = 0.15 + i * 0.2,
      ]);
    _wiggle.clear();
    asking = false;
    _timeline.after(1.2, _ask);
  }

  void _ask() {
    asking = true;
    _waiting = 0;
    _say('where_${target!.name}');
  }

  void _say(String line) {
    spoken.add(line);
    _engine.say(line);
  }

  @override
  void tick(double dt) {
    _timeline.tick(dt);
    for (final s in slots) {
      if (s.enterDelay > 0) {
        s.enterDelay -= dt;
      } else if (s.leaving) {
        s.shown = max(0, s.shown - dt * 3);
      } else {
        s.shown = min(1, s.shown + dt * 2.5);
      }
      final at = s.actionTime;
      if (at != null) {
        s.actionTime = at + dt >= s.thing.actionSeconds ? null : at + dt;
      }
      _wiggle[s] = max(0, (_wiggle[s] ?? 0) - dt * 0.8);
    }
    if (asking) {
      _waiting += dt;
      if (_waiting > WhereIsScene.hintAfter) {
        final right = slots.where((s) => s.thing == target).firstOrNull;
        if (right != null) _wiggle[right] = 1;
        _ask();
      }
    }
    if (slots.isNotEmpty && slots.every((s) => s.leaving && s.shown == 0)) {
      _newRound();
    }
    _sparks.tick(dt);
  }

  ThingSlot? _slotAt(Offset p) {
    for (final s in slots) {
      if (s.shown < 0.5 || s.leaving) continue;
      if ((s.center - p).distance <= s.radius + WhereIsScene.hitSlop) return s;
    }
    return null;
  }

  void _touch(ThingSlot s) {
    HapticFeedback.lightImpact();
    s.actionTime = 0;
    if (!asking) return;
    _timeline.clear();
    var at = 0.25;
    if (s.thing == Thing.pato) {
      _engine.hit(_engine.variant('voice_duck', _random), volume: 0.6);
      at += 0.6;
    }
    if (s.thing == target) {
      asking = false;
      _burst(s.center - Offset(0, s.radius), 12);
      _timeline
        ..after(at, () => _say('here_${s.thing.name}'))
        ..after(at + 2.8, () {
          for (final x in slots) {
            x.leaving = true;
          }
        });
    } else {
      _waiting = 0;
      _timeline
        ..after(at, () => _say('is_${s.thing.name}'))
        ..after(at + 1.6, _ask);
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

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final s = _slotAt(p.position);
    if (s != null) _touch(s);
  }

  @override
  void onTap(TouchPoint p) {
    if (_slotAt(p.position) != null) return;
    _burst(p.position, 3);
  }

  // ---- Rendering -------------------------------------------------------------------

  void _paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    paintLearnRoom(canvas, size);
    final landscape = size.width > size.height;
    final thingSize = landscape
        ? min(size.width * 0.24, size.height * 0.44)
        : min(size.width * 0.5, size.height * 0.22);
    for (final (i, s) in slots.indexed) {
      final base = landscape
          ? Offset(size.width * (i == 0 ? 0.3 : 0.7), size.height * 0.76)
          : Offset(
              size.width * (i == 0 ? 0.42 : 0.58),
              size.height * (i == 0 ? 0.42 : 0.8),
            );
      paintRug(canvas, base, thingSize, i);
      final pop = s.leaving
          ? Curves.easeIn.transform(s.shown)
          : Curves.elasticOut.transform(s.shown.clamp(0.0, 1.0));
      if (pop <= 0.01) continue;
      final k = thingSize * pop;
      final w = _wiggle[s] ?? 0;
      final shift = Offset(sin(_time * 18) * w * k * 0.05, 0);
      s.center = base + thingCenter * (k / thingHeight);
      s.radius = k * 0.5;
      paintThing(
        canvas,
        s.thing,
        base + shift,
        k,
        ThingPose(action: s.action, time: _time + i * 1.7),
      );
    }
    _sparks.paint(canvas);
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
