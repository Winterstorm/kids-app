import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/sound_pool.dart';
import '../skins/app_skin.dart';
import '../widgets/shape_burst.dart';
import '../widgets/trail_particle.dart';

class _Particle {
  _Particle(
    this.id,
    this.position,
    this.variant,
    this.seed,
    this.size,
    this.drift,
    this.spin,
  );
  final int id;
  final Offset position;
  final int variant;
  final int seed;
  final double size;
  final Offset drift;
  final double spin;
}

/// Per-finger state. A touch starts undecided and resolves into either a tap
/// (sprite + note) or a drag (trail + looping sound), never both.
class _Touch {
  _Touch(this.start) : lastSpawn = start;
  final Offset start;
  Offset lastSpawn;
  Timer? holdTimer;
  bool burstShown = false;
  bool dragging = false;
}

class _Burst {
  _Burst(this.id, this.position, this.variant, this.seed, this.size);
  final int id;
  final Offset position;
  final int variant;
  final int seed;
  final double size;
}

/// Touch anywhere: a sprite from the current [skin] pops up, plays a note and fades.
/// Drag: leaves a trail of small particles while a soft looping sound plays until release.
/// The sprite waits until the touch is known to be a tap (finger lifted or held still for
/// [holdDelay]) so that starting a drag never pops a sprite.
///
/// Holding the top-left corner (just inside the safe area) for [skinSwitchHold] calls [onNextSkin] (adult-only gesture).
class FreePlayScreen extends StatefulWidget {
  const FreePlayScreen({
    super.key,
    required this.skin,
    this.onNextSkin,
    this.player,
    this.random,
  });

  final AppSkin skin;
  final VoidCallback? onNextSkin;

  /// Injected for tests; defaults to a real [SoundPool].
  final NotePlayer? player;
  final Random? random;

  static const maxBursts = 30;
  static const maxParticles = 60;

  /// Movement (logical px) beyond which a touch counts as a drag instead of a tap.
  static const tapSlop = 18.0;

  /// A finger resting this long without moving gets its sprite without waiting for release.
  static const holdDelay = Duration(milliseconds: 150);

  /// Finger travel (logical px) between two trail particles.
  static const trailSpacing = 26.0;
  static const cornerSize = 96.0;
  static const skinSwitchHold = Duration(seconds: 3);

  @override
  State<FreePlayScreen> createState() => _FreePlayScreenState();
}

class _FreePlayScreenState extends State<FreePlayScreen> {
  late final NotePlayer _player = widget.player ?? SoundPool();
  late final Random _random = widget.random ?? Random();
  final List<_Burst> _bursts = [];
  final List<_Particle> _particles = [];
  final Map<int, _Touch> _touches = {};
  int _nextId = 0;
  int _tapCount = 0;

  Timer? _cornerTimer;
  int? _cornerPointer;

  @override
  void initState() {
    super.initState();
    _player.init();
    widget.skin.warmUp();
  }

  @override
  void didUpdateWidget(FreePlayScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.skin.id != widget.skin.id) {
      _bursts.clear();
      _particles.clear();
      widget.skin.warmUp();
    }
  }

  @override
  void dispose() {
    _cornerTimer?.cancel();
    for (final t in _touches.values) {
      t.holdTimer?.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    final pos = event.localPosition;
    // iOS turns touches on the status bar into an instant tap, so a long press there
    // never registers. Place the hold zone just below the safe-area inset instead.
    final inset = MediaQuery.viewPaddingOf(context);
    final corner = Rect.fromLTWH(
      inset.left,
      inset.top,
      FreePlayScreen.cornerSize,
      FreePlayScreen.cornerSize,
    );
    if (corner.contains(pos) && widget.onNextSkin != null) {
      _cornerTimer?.cancel();
      _cornerPointer = event.pointer;
      _cornerTimer = Timer(FreePlayScreen.skinSwitchHold, () {
        _cornerPointer = null;
        widget.onNextSkin?.call();
      });
    }

    final touch = _Touch(pos);
    touch.holdTimer = Timer(FreePlayScreen.holdDelay, () => _showBurst(touch));
    _touches[event.pointer] = touch;
  }

  void _showBurst(_Touch touch) {
    if (!mounted || touch.burstShown || touch.dragging) return;
    touch.burstShown = true;
    touch.holdTimer?.cancel();

    _player.play(_laneAt(touch.start));
    HapticFeedback.lightImpact();

    final skin = widget.skin;
    setState(() {
      _bursts.add(
        _Burst(
          _nextId++,
          touch.start,
          _random.nextInt(skin.spriteCount),
          _random.nextInt(1 << 31),
          skin.spriteSize(_random),
        ),
      );
      if (_bursts.length > FreePlayScreen.maxBursts) _bursts.removeAt(0);
      _tapCount++;
    });
  }

  int _laneAt(Offset pos) {
    final width = MediaQuery.sizeOf(context).width;
    return (pos.dx / width * NotePlayer.noteCount).floor().clamp(
      0,
      NotePlayer.noteCount - 1,
    );
  }

  void _onPointerMove(PointerMoveEvent event) {
    final touch = _touches[event.pointer];
    if (touch == null) return;
    final pos = event.localPosition;

    if (!touch.dragging) {
      if ((pos - touch.start).distance < FreePlayScreen.tapSlop) return;
      touch.dragging = true;
      touch.holdTimer?.cancel();
      if (event.pointer == _cornerPointer) _cancelCornerHold();
      _player.startLoop();
    }

    if ((pos - touch.lastSpawn).distance < FreePlayScreen.trailSpacing) return;
    touch.lastSpawn = pos;

    final skin = widget.skin;
    setState(() {
      _particles.add(
        _Particle(
          _nextId++,
          pos,
          _random.nextInt(skin.trailCount),
          _random.nextInt(1 << 31),
          skin.trailSize(_random),
          Offset(
            (_random.nextDouble() - 0.5) * 30,
            50 + _random.nextDouble() * 40,
          ),
          (_random.nextDouble() - 0.5) * pi * 2,
        ),
      );
      if (_particles.length > FreePlayScreen.maxParticles) {
        _particles.removeAt(0);
      }
    });
  }

  void _onPointerEnd(PointerEvent event) {
    final touch = _touches.remove(event.pointer);
    if (touch != null) {
      touch.holdTimer?.cancel();
      // A quick tap: lifted before the hold delay and without moving.
      if (event is PointerUpEvent) _showBurst(touch);
      if (!_touches.values.any((t) => t.dragging)) _player.stopLoop();
    }
    if (event.pointer == _cornerPointer) _cancelCornerHold();
  }

  void _cancelCornerHold() {
    _cornerTimer?.cancel();
    _cornerPointer = null;
  }

  void _remove(int id) {
    if (!mounted) return;
    setState(() => _bursts.removeWhere((b) => b.id == id));
  }

  void _removeParticle(int id) {
    if (!mounted) return;
    setState(() => _particles.removeWhere((p) => p.id == id));
  }

  @override
  Widget build(BuildContext context) {
    final skin = widget.skin;
    return PopScope(
      canPop: false,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerEnd,
        onPointerCancel: _onPointerEnd,
        child: Stack(
          fit: StackFit.expand,
          children: [
            skin.buildBackground(context, _tapCount),
            for (final p in _particles)
              TrailParticle(
                key: ValueKey(p.id),
                position: p.position,
                size: p.size,
                drift: p.drift,
                spin: p.spin,
                onDone: () => _removeParticle(p.id),
                child: skin.buildTrail(p.variant, p.seed),
              ),
            for (final b in _bursts)
              ShapeBurst(
                key: ValueKey(b.id),
                position: b.position,
                size: b.size,
                onDone: () => _remove(b.id),
                child: skin.buildSprite(b.variant, b.seed),
              ),
          ],
        ),
      ),
    );
  }
}
