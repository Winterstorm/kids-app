import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';

class _Finger {
  _Finger(this.voice, this.trail);
  final Voice? voice;
  final FadingTrail trail;
  Offset position = Offset.zero;
  double hue = 0;
}

class _Ring {
  _Ring(this.center, this.color, {this.maxRadius = 120, this.life = 0.9});
  final Offset center;
  final Color color;
  final double maxRadius;
  final double life;
  double age = 0;
}

/// Superficie continua: the whole screen is one expressive instrument.
/// X glides pitch (softly pulled toward a major pentatonic), Y opens the filter,
/// each finger is its own voice, and a palm adds a deep drone.
class ContinuousSynthScene extends StatefulWidget {
  const ContinuousSynthScene({super.key});

  /// Concurrent synth voices; extra fingers still draw but stay silent.
  static const maxVoices = 4;

  /// Pitch span across the screen width, in semitones.
  static const span = 24.0;

  /// 0 = free glissando, 1 = hard snap to the scale.
  static const quantize = 0.7;

  /// Major pentatonic degrees (semitones within an octave).
  static const scale = [0, 2, 4, 7, 9];

  /// Pitch at the left edge relative to the 220 Hz loop.
  static const baseSpeed = 1.0;

  static const glide = Duration(milliseconds: 70);

  /// Maps a horizontal position (0..1) to a playback speed (pitch ratio).
  static double speedFor(double x01) {
    final semis = x01.clamp(0.0, 1.0) * span;
    final octave = (semis / 12).floor();
    final within = semis - octave * 12;
    var nearest = scale.first.toDouble();
    for (final d in [...scale, 12]) {
      if ((d - within).abs() < (nearest - within).abs()) nearest = d.toDouble();
    }
    final snapped = semis + (octave * 12 + nearest - semis) * quantize;
    return baseSpeed * pow(2, snapped / 12).toDouble();
  }

  /// Maps a vertical position (0 top .. 1 bottom) to a low-pass cutoff in Hz.
  static double cutoffFor(double y01) =>
      300 * pow(18, 1 - y01.clamp(0.0, 1.0)).toDouble();

  @override
  State<ContinuousSynthScene> createState() => ContinuousSynthSceneState();
}

class ContinuousSynthSceneState extends State<ContinuousSynthScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  final _engine = AudioEngine.instance;
  final Map<int, _Finger> _fingers = {};
  final List<FadingTrail> _fading = [];
  final List<_Ring> _rings = [];
  final Set<int> _palmPointers = {};
  Voice? _drone;
  double _droneGlow = 0;
  Offset _palmCenter = Offset.zero;
  Size _size = Size.zero;
  double _time = 0;

  @visibleForTesting
  int get fingerCount => _fingers.length;
  @visibleForTesting
  bool get droneOn => _palmPointers.isNotEmpty;

  @override
  void dispose() {
    for (final f in _fingers.values) {
      final v = f.voice;
      if (v != null) _engine.release(v);
    }
    final d = _drone;
    if (d != null) _engine.release(d);
    super.dispose();
  }

  @override
  void tick(double dt) {
    _time += dt;
    for (final f in _fingers.values) {
      f.trail.tick(dt);
    }
    for (final t in _fading) {
      t.tick(dt);
    }
    _fading.removeWhere((t) => t.dead);
    for (final r in _rings) {
      r.age += dt;
    }
    _rings.removeWhere((r) => r.age >= r.life);
    final target = _palmPointers.isEmpty ? 0.0 : 1.0;
    _droneGlow += (target - _droneGlow) * min(1, dt * 3);
  }

  (double, double) _norm(Offset p) =>
      _size.isEmpty ? (0.5, 0.5) : (p.dx / _size.width, p.dy / _size.height);

  Color _colorFor(double x01) =>
      HSLColor.fromAHSL(1, 200 + x01 * 160, 0.75, 0.78).toColor();

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final (x, y) = _norm(p.position);
    final voiced = _fingers.values.where((f) => f.voice != null).length;
    Voice? voice;
    if (voiced < ContinuousSynthScene.maxVoices) {
      voice = _engine.loop(
        'synth_loop',
        volume: 0.28,
        speed: ContinuousSynthScene.speedFor(x),
        fadeIn: const Duration(milliseconds: 40),
      );
      if (voice != null) {
        _engine.setCutoff(voice, ContinuousSynthScene.cutoffFor(y));
      }
    }
    final color = _colorFor(x);
    _fingers[p.id] =
        _Finger(
            voice,
            FadingTrail(
              color: color.withValues(alpha: 0.8),
              width: 30,
              life: 1.2,
            ),
          )
          ..position = p.position
          ..hue = x
          ..trail.add(p.position);
    _rings.add(_Ring(p.position, color));
    HapticFeedback.selectionClick();
  }

  @override
  void onDragUpdate(TouchPoint p) {
    final f = _fingers[p.id];
    if (f == null) {
      if (p.isPalm) _palmCenter = p.position;
      return;
    }
    final (x, y) = _norm(p.position);
    f
      ..position = p.position
      ..hue = x
      ..trail.add(p.position);
    final v = f.voice;
    if (v == null) return;
    _engine.setSpeed(
      v,
      ContinuousSynthScene.speedFor(x),
      glide: ContinuousSynthScene.glide,
    );
    // Faster movement brightens the tone a little on top of the Y position.
    final brighten = 1 + min(1.0, p.speed / 3000);
    _engine.setCutoff(
      v,
      ContinuousSynthScene.cutoffFor(y) * brighten,
      glide: ContinuousSynthScene.glide,
    );
  }

  @override
  void onPalm(PalmEvent palm) {
    // Fingers that were reclassified as a palm stop being voices.
    for (final id in palm.pointerIds) {
      _releaseFinger(id);
    }
    _palmPointers.addAll(palm.pointerIds);
    _palmCenter = palm.center;
    _drone ??= _engine.loop(
      'drone_loop',
      volume: 0.55,
      fadeIn: const Duration(milliseconds: 600),
    );
    _rings.add(
      _Ring(palm.center, const Color(0xFFBDB2FF), maxRadius: 320, life: 1.6),
    );
    HapticFeedback.heavyImpact();
  }

  @override
  void onTouchUp(TouchPoint p) {
    _releaseFinger(p.id);
    if (_palmPointers.remove(p.id) && _palmPointers.isEmpty) {
      final d = _drone;
      if (d != null) {
        _engine.release(d, fadeOut: const Duration(milliseconds: 1200));
      }
      _drone = null;
    }
  }

  void _releaseFinger(int id) {
    final f = _fingers.remove(id);
    if (f == null) return;
    final v = f.voice;
    if (v != null) {
      _engine.release(v, fadeOut: const Duration(milliseconds: 400));
    }
    _fading.add(f.trail..open = false);
  }

  void _paint(Canvas canvas, Size size) {
    _size = size;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFDF6FF), Color(0xFFD9D2F5)],
        ).createShader(Offset.zero & size),
    );

    // Faint vertical glow at each scale step: a hint of where the notes sit, not a grid.
    final steps = <double>[];
    for (var o = 0; o <= 2; o++) {
      for (final d in ContinuousSynthScene.scale) {
        final s = o * 12 + d;
        if (s <= ContinuousSynthScene.span) {
          steps.add(s / ContinuousSynthScene.span);
        }
      }
    }
    for (final s in steps) {
      final x = s * size.width;
      canvas.drawRect(
        Rect.fromLTWH(x - 14, 0, 28, size.height),
        Paint()
          ..shader = LinearGradient(
            colors: [
              _colorFor(s).withValues(alpha: 0),
              _colorFor(s).withValues(alpha: 0.18),
              _colorFor(s).withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(x - 14, 0, 28, size.height)),
      );
    }

    if (_droneGlow > 0.01) {
      final r = 260 + sin(_time * pi) * 30;
      canvas.drawCircle(
        _palmCenter,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFBDB2FF).withValues(alpha: 0.55 * _droneGlow),
              const Color(0x00BDB2FF),
            ],
          ).createShader(Rect.fromCircle(center: _palmCenter, radius: r)),
      );
    }

    for (final t in _fading) {
      t.paint(canvas);
    }
    for (final r in _rings) {
      final k = r.age / r.life;
      canvas.drawCircle(
        r.center,
        r.maxRadius * Curves.easeOut.transform(k),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * (1 - k)
          ..color = r.color.withValues(alpha: 1 - k),
      );
    }
    for (final f in _fingers.values) {
      f.trail.paint(canvas);
      final color = _colorFor(f.hue);
      final pulse = 1 + sin(_time * 10) * 0.06;
      canvas.drawCircle(
        f.position,
        70 * pulse,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
              .createShader(
                Rect.fromCircle(center: f.position, radius: 70 * pulse),
              ),
      );
      canvas.drawCircle(
        f.position,
        22,
        Paint()..color = Colors.white.withValues(alpha: 0.9),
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
