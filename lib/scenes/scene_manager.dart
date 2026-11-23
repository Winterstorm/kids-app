import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../screens/free_play_screen.dart';
import '../skins/app_skin.dart';
import 'bubbles/bubbles_scene.dart';
import 'city/animal_city_scene.dart';
import 'instruments/instruments_scene.dart';
import 'menu_icons.dart';
import 'mesh/mesh_scene.dart';
import 'synth/continuous_synth_scene.dart';

/// One entry of the scene menu.
class SceneInfo {
  const SceneInfo(this.id, this.title, this.color, this.builder);
  final String id;
  final String title;
  final Color color;
  final Widget Function(AppSkin skin) builder;
}

final List<SceneInfo> sceneCatalog = [
  SceneInfo(
    'free_play',
    'Juego libre',
    const Color(0xFFD5F0BE),
    (skin) => FreePlayScreen(key: ValueKey(skin.id), skin: skin),
  ),
  SceneInfo(
    'bubbles',
    'Burbujas',
    const Color(0xFFBFEFFF),
    (_) => const BubblesScene(),
  ),
  SceneInfo('mesh', 'Malla', const Color(0xFFE4DEFF), (_) => const MeshScene()),
  SceneInfo(
    'synth',
    'Música continua',
    const Color(0xFFF3E6FA),
    (_) => const ContinuousSynthScene(),
  ),
  SceneInfo(
    'instruments',
    'Instrumentos',
    const Color(0xFFFFE8D6),
    (_) => const InstrumentsScene(),
  ),
  SceneInfo(
    'city',
    'Ciudad',
    const Color(0xFFCFEFFF),
    (_) => const AnimalCityScene(),
  ),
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
  /// Shared clock for all previews (seconds, wraps every minute).
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(minutes: 1),
  )..repeat();

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFFFF8F0),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final landscape = box.maxWidth > box.maxHeight;
            final columns = landscape ? 3 : 2;
            final rows = (sceneCatalog.length / columns).ceil();
            return Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  for (var r = 0; r < rows; r++)
                    Expanded(
                      child: Row(
                        children: [
                          for (var c = 0; c < columns; c++)
                            Expanded(child: _cell(r * columns + c)),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _cell(int index) {
    if (index >= sceneCatalog.length) return const SizedBox();
    final scene = sceneCatalog[index];
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: scene.color,
        borderRadius: BorderRadius.circular(32),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.onOpen(scene),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: SceneIconPainter(scene.id, _clock)),
              Positioned(
                left: 12,
                bottom: 8,
                child: Text(
                  scene.title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0x995A5A6E),
                  ),
                ),
              ),
              if (index == 0)
                Positioned(
                  right: 6,
                  top: 6,
                  child: ActionChip(
                    label: Text('Estilo: ${widget.skin.id}'),
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onNextSkin,
                  ),
                ),
            ],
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
