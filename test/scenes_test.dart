import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_app/scenes/city/animal_city_scene.dart';
import 'package:kids_app/scenes/instruments/instruments_scene.dart';
import 'package:kids_app/scenes/mesh/mesh_scene.dart';
import 'package:kids_app/scenes/scene_manager.dart';
import 'package:kids_app/scenes/synth/continuous_synth_scene.dart';
import 'package:kids_app/screens/free_play_screen.dart';
import 'package:kids_app/skins/app_skin.dart';

Future<void> drag(WidgetTester tester, Offset from, Offset by) async {
  final g = await tester.startGesture(from);
  for (var i = 1; i <= 8; i++) {
    await g.moveBy(by / 8);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
}

Future<void> palm(WidgetTester tester, Offset at) async {
  final gs = [
    for (var i = 0; i < 3; i++)
      await tester.startGesture(at + Offset(i * 25.0, 0), pointer: 50 + i),
  ];
  await tester.pump(const Duration(milliseconds: 50));
  for (final g in gs) {
    await g.up();
  }
}

void main() {
  testWidgets('every scene survives taps, drags and palms', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final scene in sceneCatalog) {
      await tester.pumpWidget(
        MaterialApp(home: scene.builder(AppSkins.all.first)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(const Offset(120, 500));
      await tester.pump(const Duration(milliseconds: 200));
      await drag(tester, const Offset(60, 300), const Offset(240, 160));
      await palm(tester, const Offset(150, 400));
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull, reason: scene.id);
      // Let one-shot timers finish before swapping scenes.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }
  });

  testWidgets('menu opens a scene and the corner hold returns to it', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SceneManager(initialSkin: AppSkins.all.first)),
    );
    expect(find.text('Juego libre'), findsOneWidget);
    expect(find.text('Ciudad'), findsOneWidget);
    expect(find.byIcon(sceneCatalog.last.icon), findsOneWidget);

    await tester.tap(find.text('Juego libre'));
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
    expect(find.byType(SceneMenu), findsNothing);

    // A short corner press does nothing.
    var g = await tester.startGesture(const Offset(30, 30));
    await tester.pump(const Duration(seconds: 1));
    await g.up();
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(FreePlayScreen), findsOneWidget);

    g = await tester.startGesture(const Offset(30, 30));
    // The first frame starts the hold animation; the next one completes it.
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(SceneManager.exitHold + const Duration(milliseconds: 50));
    await g.up();
    await tester.pumpAndSettle();
    expect(find.byType(SceneMenu), findsOneWidget);
  });

  testWidgets('menu skin chip cycles the free-play skin', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: SceneManager(initialSkin: AppSkins.all.first)),
    );
    expect(find.text('Estilo: ${AppSkins.all[0].id}'), findsOneWidget);
    await tester.tap(find.byType(ActionChip));
    await tester.pump();
    expect(find.text('Estilo: ${AppSkins.all[1].id}'), findsOneWidget);
  });

  testWidgets('mesh stretches under a drag and settles back', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MeshScene()));
    await tester.pump();
    final state = tester.state<MeshSceneState>(find.byType(MeshScene));
    final g = await tester.startGesture(const Offset(400, 300));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(10, 6));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.maxDisplacement, greaterThan(40));
    await g.up();
    await tester.pump(const Duration(seconds: 6));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.maxDisplacement, lessThan(2));
  });

  test('synth pitch rises left to right and leans on the scale', () {
    final left = ContinuousSynthScene.speedFor(0);
    final right = ContinuousSynthScene.speedFor(1);
    expect(left, closeTo(1, 1e-9));
    expect(right, closeTo(4, 1e-9));
    // Halfway between two scale steps gets pulled toward one of them.
    final x = 3 / 24; // 3 semitones: between degree 2 and 4
    final semis = 12 * (ContinuousSynthScene.speedFor(x).log2());
    expect((semis - 3).abs(), greaterThan(0.5));
    expect(
      ContinuousSynthScene.cutoffFor(0),
      greaterThan(ContinuousSynthScene.cutoffFor(1)),
    );
  });

  testWidgets('sliding across instruments plays each pad once', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: InstrumentsScene()));
    await tester.pump();
    final state = tester.state<InstrumentsSceneState>(
      find.byType(InstrumentsScene),
    );
    // Portrait 360x640: pads in a 2x2 grid. Slide from top-left pad to top-right pad.
    final g = await tester.startGesture(const Offset(80, 150));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(
        const Offset(10, 0),
        timeStamp: Duration(milliseconds: 30 * (i + 1)),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    await g.up();
    expect(state.hitCounts, [1, 1, 0, 0]);
  });

  testWidgets('touching a walker makes it greet and then walk again', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: AnimalCityScene()));
    await tester.pump(const Duration(milliseconds: 16));
    final state = tester.state<AnimalCitySceneState>(
      find.byType(AnimalCityScene),
    );
    final w = state.walkers.first;
    await tester.tapAt(w.bounds.center);
    await tester.pump(const Duration(milliseconds: 16));
    expect(w.state, WalkerState.greeting);
    final x = w.x;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(w.x, x); // stopped while greeting
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(w.state, WalkerState.walking);
  });
}

extension on double {
  double log2() => (this == 0) ? 0 : (log(this) / ln2);
}
