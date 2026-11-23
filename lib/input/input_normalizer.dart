import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

/// How a contact has been classified so far.
enum TouchKind { pending, tap, drag, palm }

/// Normalized snapshot of one pointer, shared by every scene.
class TouchPoint {
  TouchPoint._(this.id, this.start, this.startTime, this.radius)
    : position = start,
      _lastTime = startTime;

  final int id;
  final Offset start;
  final Duration startTime;
  Offset position;
  Offset delta = Offset.zero;

  /// Smoothed velocity in logical px/s.
  Offset velocity = Offset.zero;

  /// Change of speed in px/s².
  double acceleration = 0;

  /// Contact radius in logical px (0 when the device doesn't report it).
  double radius;

  /// Contact duration so far.
  Duration duration = Duration.zero;
  TouchKind kind = TouchKind.pending;
  Duration _lastTime;
  Timer? _holdTimer;

  double get speed => velocity.distance;
  bool get isPalm => kind == TouchKind.palm;
}

/// A wide contact: a real palm (large radius) or several fingers landing together.
class PalmEvent {
  const PalmEvent(this.center, this.radius, this.pointerIds);
  final Offset center;
  final double radius;
  final List<int> pointerIds;
}

/// Semantic callbacks a scene implements. All optional.
mixin SceneInput {
  /// Any contact landing, before classification (for instant feedback).
  void onTouchDown(TouchPoint p) {}

  /// Contact lifted without travelling: fired on release, or after [InputNormalizer.holdAsTap].
  void onTap(TouchPoint p) {}
  void onDragStart(TouchPoint p) {}
  void onDragUpdate(TouchPoint p) {}
  void onDragEnd(TouchPoint p) {}

  /// Wide contact. Its pointers never produce taps; if they move they still drag with
  /// [TouchPoint.isPalm] set, so scenes can answer with broad gestures.
  void onPalm(PalmEvent palm) {}

  /// Any contact ending (lifted or cancelled), after the specific callback.
  void onTouchUp(TouchPoint p) {}
}

/// Captures raw pointer events for a scene, computes per-pointer metrics and classifies
/// them into tap / drag / palm. Multi-touch is supported up to [maxPointers] concurrent
/// contacts; extra fingers are ignored rather than disrupting the active ones.
class InputNormalizer extends StatefulWidget {
  const InputNormalizer({
    super.key,
    required this.handler,
    required this.child,
    this.tapSlop = 18,
    this.holdAsTap = const Duration(milliseconds: 150),
    this.palmRadius = 42,
    this.clusterCount = 3,
    this.clusterWindow = const Duration(milliseconds: 120),
    this.maxPointers = 6,
  });

  final SceneInput handler;
  final Widget child;

  /// Travel (logical px) beyond which a contact becomes a drag.
  final double tapSlop;

  /// A finger resting still this long counts as a tap without waiting for release.
  /// Null waits for release.
  final Duration? holdAsTap;

  /// Contact radius (logical px) at which a single pointer counts as a palm.
  final double palmRadius;

  /// This many pointers landing within [clusterWindow] also count as a palm
  /// (many devices report a palm as several small contacts).
  final int clusterCount;
  final Duration clusterWindow;
  final int maxPointers;

  @override
  State<InputNormalizer> createState() => _InputNormalizerState();
}

class _InputNormalizerState extends State<InputNormalizer> {
  final Map<int, TouchPoint> _points = {};

  SceneInput get _h => widget.handler;

  @override
  void dispose() {
    for (final p in _points.values) {
      p._holdTimer?.cancel();
    }
    super.dispose();
  }

  double _radiusOf(PointerEvent e) => e.radiusMajor;

  void _down(PointerDownEvent e) {
    if (_points.length >= widget.maxPointers) return;
    final p = TouchPoint._(
      e.pointer,
      e.localPosition,
      e.timeStamp,
      _radiusOf(e),
    );
    _points[e.pointer] = p;

    if (p.radius >= widget.palmRadius) {
      p.kind = TouchKind.palm;
      _h.onTouchDown(p);
      _becomePalm([p], p.position, p.radius);
      return;
    }
    _h.onTouchDown(p);

    final cluster = _points.values
        .where(
          (q) =>
              q.kind == TouchKind.pending &&
              e.timeStamp - q.startTime <= widget.clusterWindow,
        )
        .toList();
    if (cluster.length >= widget.clusterCount) {
      final center =
          cluster.map((q) => q.position).reduce((a, b) => a + b) /
          cluster.length.toDouble();
      final spread = cluster
          .map((q) => (q.position - center).distance)
          .fold<double>(0, max);
      _becomePalm(cluster, center, max(spread, widget.palmRadius) + 40);
      return;
    }

    final hold = widget.holdAsTap;
    if (hold != null) p._holdTimer = Timer(hold, () => _tap(p));
  }

  void _becomePalm(List<TouchPoint> points, Offset center, double radius) {
    for (final q in points) {
      q._holdTimer?.cancel();
      q.kind = TouchKind.palm;
    }
    _h.onPalm(PalmEvent(center, radius, [for (final q in points) q.id]));
  }

  void _tap(TouchPoint p) {
    if (p.kind != TouchKind.pending || !mounted) return;
    p._holdTimer?.cancel();
    p.kind = TouchKind.tap;
    _h.onTap(p);
  }

  void _move(PointerMoveEvent e) {
    final p = _points[e.pointer];
    if (p == null) return;
    _update(p, e);

    switch (p.kind) {
      case TouchKind.pending:
      case TouchKind.tap:
        // A held finger that already "tapped" can still start dragging.
        if ((p.position - p.start).distance < widget.tapSlop) return;
        p._holdTimer?.cancel();
        p.kind = TouchKind.drag;
        _h.onDragStart(p);
        _h.onDragUpdate(p);
      case TouchKind.drag:
        _h.onDragUpdate(p);
      case TouchKind.palm:
        if ((p.position - p.start).distance >= widget.tapSlop) {
          _h.onDragUpdate(p);
        }
    }
  }

  void _update(TouchPoint p, PointerEvent e) {
    final dtMicros = (e.timeStamp - p._lastTime).inMicroseconds;
    p.delta = e.localPosition - p.position;
    p.position = e.localPosition;
    p.duration = e.timeStamp - p.startTime;
    p.radius = max(p.radius, _radiusOf(e));
    if (dtMicros > 0) {
      final dt = dtMicros / 1e6;
      final instant = p.delta / dt;
      final oldSpeed = p.speed;
      // Exponential smoothing keeps jittery touch samples from spiking the speed.
      p.velocity = p.velocity * 0.6 + instant * 0.4;
      p.acceleration = (p.speed - oldSpeed) / dt;
    }
    p._lastTime = e.timeStamp;
  }

  void _up(PointerEvent e) {
    final p = _points.remove(e.pointer);
    if (p == null) return;
    p._holdTimer?.cancel();
    p.duration = e.timeStamp - p.startTime;
    if (e is PointerUpEvent && p.kind == TouchKind.pending) _tap(p);
    if (p.kind == TouchKind.drag) _h.onDragEnd(p);
    _h.onTouchUp(p);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: widget.child,
    );
  }
}
