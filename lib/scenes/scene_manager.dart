import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../screens/free_play_screen.dart';
import '../skins/app_skin.dart';
import '../design/tokens.dart';
import 'bubbles/bubbles_scene.dart';
import 'city/animal_city_scene.dart';
import 'instruments/instruments_scene.dart';
import 'menu_icons.dart';
import 'slime/slime_scene.dart';
import 'synth/continuous_synth_scene.dart';

/// One entry of the scene menu.
class SceneInfo {
  const SceneInfo(this.id, this.title, this.builder);
  final String id;
  final String title;
  final Widget Function(AppSkin skin) builder;
}

final List<SceneInfo> sceneCatalog = [
  SceneInfo(
    'free_play',
    'Juego libre',
    (skin) => FreePlayScreen(key: ValueKey(skin.id), skin: skin),
  ),
  SceneInfo('bubbles', 'Burbujas', (_) => const BubblesScene()),
  SceneInfo('slime', 'Slime', (_) => const SlimeScene()),
  SceneInfo('synth', 'Música continua', (_) => const ContinuousSynthScene()),
  SceneInfo('instruments', 'Instrumentos', (_) => const InstrumentsScene()),
  SceneInfo('city', 'Ciudad', (_) => const AnimalCityScene()),
];

/// Owns the menu and the active scene. The menu is child-facing (each button shows a
/// moving preview of its scene), so any scene can be left with the visible home button;
/// leaving the app itself is guarded by the OS (Guided Access / screen pinning).
class SceneManager extends StatefulWidget {
  const SceneManager({super.key, required this.initialSkin});

  final AppSkin initialSkin;

  @override
  State<SceneManager> createState() => _SceneManagerState();
}

class _SceneManagerState extends State<SceneManager> {
  SceneInfo? _active;
  late AppSkin _skin = widget.initialSkin;

  void _open(SceneInfo scene) {
    HapticFeedback.mediumImpact();
    setState(() => _active = scene);
  }

  void _home() {
    HapticFeedback.mediumImpact();
    setState(() => _active = null);
  }

  void _nextSkin() {
    final all = AppSkins.all;
    setState(() => _skin = all[(all.indexOf(_skin) + 1) % all.length]);
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    return PopScope(
      canPop: false,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: active == null
            ? SceneMenu(
                key: const ValueKey('menu'),
                skin: _skin,
                onOpen: _open,
                onNextSkin: _nextSkin,
              )
            : SceneChrome(
                key: ValueKey(active.id),
                onHome: _home,
                child: active.builder(_skin),
              ),
      ),
    );
  }
}

/// Grid of big animated scene previews.
class SceneMenu extends StatefulWidget {
  const SceneMenu({
    super.key,
    required this.skin,
    required this.onOpen,
    required this.onNextSkin,
  });

  final AppSkin skin;
  final ValueChanged<SceneInfo> onOpen;
  final VoidCallback onNextSkin;

  @override
  State<SceneMenu> createState() => _SceneMenuState();
}

class _SceneMenuState extends State<SceneMenu>
    with SingleTickerProviderStateMixin {
  /// Shared clock for all previews (wraps every minute).
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(minutes: 1),
  )..repeat();

  /// Hand-placed spots (fractions of the safe area) along a winding path, so icons look
  /// loosely scattered but stay balanced and well apart. One per scene, in catalog order.
  static const _portrait = [
    Offset(0.29, 0.13),
    Offset(0.72, 0.25),
    Offset(0.27, 0.41),
    Offset(0.71, 0.56),
    Offset(0.30, 0.72),
    Offset(0.71, 0.87),
  ];
  static const _landscape = [
    Offset(0.11, 0.33),
    Offset(0.27, 0.71),
    Offset(0.43, 0.3),
    Offset(0.58, 0.7),
    Offset(0.74, 0.32),
    Offset(0.89, 0.69),
  ];

  /// Small fixed tilts so the arrangement feels hand-made.
  static const _tilts = [-0.06, 0.05, -0.03, 0.06, -0.05, 0.04];

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Palette.paper,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final landscape = box.maxWidth > box.maxHeight;
            final spots = landscape ? _landscape : _portrait;
            final side = landscape
                ? min(box.maxHeight * 0.4, box.maxWidth * 0.16)
                : min(box.maxWidth * 0.44, box.maxHeight * 0.17);
            return Stack(
              children: [
                const PaperGrain(),
                for (var i = 0; i < sceneCatalog.length; i++)
                  Positioned(
                    left: spots[i].dx * box.maxWidth - side / 2,
                    top: spots[i].dy * box.maxHeight - side / 2,
                    width: side,
                    height: side,
                    child: _MenuIcon(
                      key: ValueKey('menu-${sceneCatalog[i].id}'),
                      scene: sceneCatalog[i],
                      clock: _clock,
                      tilt: _tilts[i % _tilts.length],
                      bobPhase: i * 1.3,
                      onTap: () => widget.onOpen(sceneCatalog[i]),
                    ),
                  ),
                // Adult control, kept small and out of the way.
                Positioned(
                  right: 4,
                  top: 0,
                  child: ActionChip(
                    label: Text('Estilo: ${widget.skin.id}'),
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onNextSkin,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A free-standing animated scene icon (no card, no label) that floats gently and
/// squashes when pressed. Its whole square is the touch target.
class _MenuIcon extends StatefulWidget {
  const _MenuIcon({
    super.key,
    required this.scene,
    required this.clock,
    required this.tilt,
    required this.bobPhase,
    required this.onTap,
  });

  final SceneInfo scene;
  final Animation<double> clock;
  final double tilt;
  final double bobPhase;
  final VoidCallback onTap;

  @override
  State<_MenuIcon> createState() => _MenuIconState();
}

class _MenuIconState extends State<_MenuIcon> {
  bool _pressed = false;

  void _press(bool down) => setState(() => _pressed = down);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.scene.title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapCancel: () => _press(false),
        onTapUp: (_) => _press(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.88 : 1,
          duration: const Duration(milliseconds: 100),
          child: AnimatedBuilder(
            animation: widget.clock,
            builder: (context, child) {
              final t = widget.clock.value * 60;
              return Transform.translate(
                offset: Offset(0, sin(t * 1.1 + widget.bobPhase) * 4),
                child: Transform.rotate(angle: widget.tilt, child: child),
              );
            },
            child: CustomPaint(
              painter: SceneIconPainter(widget.scene.id, widget.clock),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

/// Wraps a scene with a house-shaped home button in the top-left corner.
///
/// The button is meant to be understood by the child, but it must not fire by accident
/// during play, so it only reacts to a clean single-finger tap that starts on it:
/// drags passing over it, palms (wide contacts) and multi-finger smashes are ignored.
class SceneChrome extends StatefulWidget {
  const SceneChrome({super.key, required this.onHome, required this.child});

  final VoidCallback onHome;
  final Widget child;

  static const buttonSize = 64.0;

  /// Movement that turns a press into a drag (and cancels it).
  static const slop = 24.0;

  /// Presses longer than this are treated as resting hands, not taps.
  static const maxPress = Duration(milliseconds: 1200);

  /// Contact radius at which a touch counts as a palm.
  static const palmRadius = 42.0;

  @override
  State<SceneChrome> createState() => _SceneChromeState();
}

class _SceneChromeState extends State<SceneChrome> {
  final Set<int> _active = {};
  int? _candidate;
  Offset _downAt = Offset.zero;
  Duration _downTime = Duration.zero;
  bool _pressed = false;

  void _cancel() {
    _candidate = null;
    if (_pressed) setState(() => _pressed = false);
  }

  void _buttonDown(PointerDownEvent e) {
    // Runs before the root listener sees this pointer, so _active holds only the others.
    if (_active.isNotEmpty || e.radiusMajor >= SceneChrome.palmRadius) return;
    _candidate = e.pointer;
    _downAt = e.position;
    _downTime = e.timeStamp;
    setState(() => _pressed = true);
  }

  void _buttonMove(PointerMoveEvent e) {
    if (e.pointer == _candidate &&
        (e.position - _downAt).distance > SceneChrome.slop) {
      _cancel();
    }
  }

  void _buttonUp(PointerUpEvent e) {
    if (e.pointer != _candidate) return;
    final quick = e.timeStamp - _downTime <= SceneChrome.maxPress;
    _cancel();
    if (quick) widget.onHome();
  }

  void _rootDown(PointerDownEvent e) {
    if (_candidate != null && e.pointer != _candidate) _cancel();
    _active.add(e.pointer);
  }

  void _rootEnd(PointerEvent e) {
    _active.remove(e.pointer);
    if (e is PointerCancelEvent && e.pointer == _candidate) _cancel();
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _rootDown,
      onPointerUp: _rootEnd,
      onPointerCancel: _rootEnd,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          // Shared paper texture unifies every scene (see docs/visual-guide.md).
          const PaperGrain(),
          Positioned(
            left: inset.left + 12,
            top: inset.top + 12,
            width: SceneChrome.buttonSize,
            height: SceneChrome.buttonSize,
            child: Listener(
              // Opaque: touches on the button never reach the scene underneath.
              behavior: HitTestBehavior.opaque,
              onPointerDown: _buttonDown,
              onPointerMove: _buttonMove,
              onPointerUp: _buttonUp,
              child: AnimatedScale(
                scale: _pressed ? 0.88 : 1,
                duration: const Duration(milliseconds: 90),
                child: const HomeButtonFace(key: ValueKey('home-button')),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
