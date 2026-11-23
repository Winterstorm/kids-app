import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_app/scenes/bubbles/bubbles_scene.dart';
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

  Future<void> openFreePlay(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(home: SceneManager(initialSkin: AppSkins.all.first)),
    );
    await tester.tap(find.text('Juego libre'));
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
  }

  Offset homeButton(WidgetTester tester) =>
      tester.getCenter(find.byKey(const ValueKey('home-button')));

  testWidgets('menu shows every scene with an animated preview', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SceneManager(initialSkin: AppSkins.all.first)),
    );
    for (final scene in sceneCatalog) {
      expect(find.text(scene.title), findsOneWidget);
    }
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on the house button returns to the menu', (tester) async {
    await openFreePlay(tester);
    await tester.tapAt(homeButton(tester));
    // The menu previews animate forever, so pump a fixed time instead of settling.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SceneMenu), findsOneWidget);
    expect(find.byType(FreePlayScreen), findsNothing);
  });

  testWidgets('a drag starting on the house button does not leave', (
    tester,
  ) async {
    await openFreePlay(tester);
    await tester.dragFrom(homeButton(tester), const Offset(200, 150));
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
  });

  testWidgets('the house button ignores taps while another finger is down', (
    tester,
  ) async {
    await openFreePlay(tester);
    final other = await tester.startGesture(const Offset(300, 400), pointer: 7);
    await tester.tapAt(homeButton(tester), pointer: 8);
    await other.up();
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
  });

  testWidgets('a second finger landing cancels a house button press', (
    tester,
  ) async {
    await openFreePlay(tester);
    final press = await tester.startGesture(homeButton(tester), pointer: 1);
    final other = await tester.startGesture(const Offset(300, 400), pointer: 2);
    await press.up();
    await other.up();
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
  });

  testWidgets('a long resting press on the house button does not leave', (
    tester,
  ) async {
    await openFreePlay(tester);
    final press = await tester.startGesture(homeButton(tester));
    await tester.pump(const Duration(seconds: 2));
    await press.up(timeStamp: const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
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

  for (final (start, dir) in [
    (const Offset(20, 20), const Offset(15, 15)),
    (const Offset(60, 60), const Offset(15, 15)),
    (const Offset(370, 20), const Offset(-15, 15)),
    (const Offset(20, 830), const Offset(15, -15)),
    (const Offset(370, 830), const Offset(-15, -15)),
    (const Offset(196, 20), const Offset(0, 25)),
  ]) {
    testWidgets('mesh never folds when dragged from $start', (tester) async {
      tester.view.physicalSize = const Size(
        1179,
        2556,
      ); // iPhone-sized, 393x852
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: MeshScene()));
      await tester.pump();
      final state = tester.state<MeshSceneState>(find.byType(MeshScene));
      final g = await tester.startGesture(start);
      for (var i = 0; i < 30; i++) {
        await g.moveBy(dir, timeStamp: Duration(milliseconds: 16 * (i + 1)));
        await tester.pump(const Duration(milliseconds: 16));
        expect(state.foldedCells, 0, reason: 'while dragging, step $i');
      }
      await g.up();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(state.foldedCells, 0, reason: 'after release, frame $i');
      }
    });
  }

  testWidgets('city villagers wander without sharing a tile', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AnimalCityScene()));
    final state = tester.state<AnimalCitySceneState>(
      find.byType(AnimalCityScene),
    );
    for (var f = 0; f < 600; f++) {
      await tester.pump(const Duration(milliseconds: 50));
      final claimed = <(int, int)>[];
      for (final w in state.walkers) {
        claimed.add(w.from);
        if (w.to != w.from) claimed.add(w.to);
      }
      expect(claimed.toSet().length, claimed.length, reason: 'frame $f');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('bubbles keep rising and pop when touched', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: BubblesScene()));
    final state = tester.state<BubblesSceneState>(find.byType(BubblesScene));
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.bubbles, isNotEmpty);
    final target = state.bubbles.first;
    final before = state.popped;
    await tester.tapAt(target.position);
    await tester.pump();
    expect(state.popped, before + 1);
    expect(state.bubbles.contains(target), isFalse);
    expect(state.bubbles.length, lessThanOrEqualTo(BubblesScene.maxBubbles));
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

  testWidgets('sliding from one instrument to another plays each once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: InstrumentsScene()));
    await tester.pump();
    final state = tester.state<InstrumentsSceneState>(
      find.byType(InstrumentsScene),
    );
    final from = state.centerOf(InstrumentKind.marimba);
    final to = state.centerOf(InstrumentKind.drum);
    final g = await tester.startGesture(from);
    for (var i = 1; i <= 20; i++) {
      await g.moveTo(
        Offset.lerp(from, to, i / 20)!,
        timeStamp: Duration(milliseconds: 30 * i),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    await g.up();
    final hits = state.hitCounts;
    expect(hits[InstrumentKind.marimba.index], 1);
    expect(hits[InstrumentKind.drum.index], 1);
    expect(hits.reduce((a, b) => a + b), 2);
  });

  testWidgets('sliding over the guitar strums several strings', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: InstrumentsScene()));
    await tester.pump();
    final state = tester.state<InstrumentsSceneState>(
      find.byType(InstrumentsScene),
    );
    final c = state.centerOf(InstrumentKind.guitar);
    final g = await tester.startGesture(c - const Offset(0, 50));
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(
        const Offset(0, 10),
        timeStamp: Duration(milliseconds: 20 * i),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await g.up();
    // One hit on touch plus one per ~26 px of travel.
    expect(
      state.hitCounts[InstrumentKind.guitar.index],
      greaterThanOrEqualTo(4),
    );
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
    expect(w.bounds.isEmpty, isFalse);
    await tester.tapAt(w.bounds.center);
    await tester.pump(const Duration(milliseconds: 16));
    expect(w.state, WalkerState.greeting);
    final cell = w.cell;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(w.cell, cell); // stopped while greeting
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(w.state, WalkerState.walking);
  });
}

extension on double {
  double log2() => (this == 0) ? 0 : (log(this) / ln2);
}
