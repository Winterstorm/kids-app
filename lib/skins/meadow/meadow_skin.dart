import 'package:flutter/widgets.dart';

import '../app_skin.dart';
import 'meadow_background.dart';
import 'meadow_sprites.dart';
import 'meadow_trail.dart';

/// Pastel, hand-painted landscape inspired by naive gouache illustration.
class MeadowSkin extends AppSkin {
  const MeadowSkin();

  @override
  String get id => 'meadow';

  @override
  int get spriteCount => MeadowSprite.values.length;

  @override
  void warmUp() {
    MeadowSpritePainter.warmUp();
    MeadowTrailPainter.warmUp();
  }

  @override
  int get trailCount => MeadowTrail.values.length;

  @override
  Widget buildTrail(int variant, int seed) {
    return CustomPaint(
      painter: MeadowTrailPainter(
        kind: MeadowTrail.values[variant % trailCount],
        seed: seed,
      ),
    );
  }

  @override
  Widget buildBackground(BuildContext context, int tapCount) {
    return const RepaintBoundary(
      child: CustomPaint(
        painter: MeadowBackgroundPainter(),
        size: Size.infinite,
      ),
    );
  }

  @override
  Widget buildSprite(int variant, int seed) {
    return CustomPaint(
      painter: MeadowSpritePainter(
        sprite: MeadowSprite.values[variant % spriteCount],
        seed: seed,
      ),
    );
  }
}
