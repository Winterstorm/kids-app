import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'audio/audio_engine.dart';
import 'scenes/scene_manager.dart';
import 'skins/app_skin.dart';

/// Free-play skin. Meadow is the product look; `--dart-define=SKIN=classic` is for
/// development only (there is no in-app selector).
const _initialSkin = String.fromEnvironment('SKIN', defaultValue: 'meadow');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await WakelockPlus.enable();
  // Loads in the background; scenes stay silent until it is ready.
  unawaited(AudioEngine.instance.init(allSoundNames));
  runApp(const KidsApp());
}

class KidsApp extends StatelessWidget {
  const KidsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KidsApp',
      debugShowCheckedModeBanner: false,
      home: SceneManager(initialSkin: AppSkins.byId(_initialSkin)),
    );
  }
}
