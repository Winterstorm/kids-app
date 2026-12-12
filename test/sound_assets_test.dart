import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kids_app/audio/audio_engine.dart';

void main() {
  test('every sound the engine loads is bundled', () {
    final missing = [
      for (final name in allSoundNames)
        if (!File(
          name.startsWith('speech/')
              ? 'assets/$name.wav'
              : 'assets/sounds/$name.wav',
        ).existsSync())
          name,
    ];
    expect(missing, isEmpty);
  });

  test('every scene sound used in code is in the load list', () {
    final used = RegExp(
      r"'((?:slime|inst|voice|synth|drone|note|drag)_[a-z0-9_]*|pop|breeze)'",
    );
    final names = allSoundNames.toSet();
    for (final f in Directory(
      'lib/scenes',
    ).listSync(recursive: true).whereType<File>()) {
      for (final m in used.allMatches(f.readAsStringSync())) {
        final name = m.group(1)!;
        // Prefixes completed at runtime (e.g. 'inst_${kind}_$n') are checked by the first test.
        if (name.endsWith('_')) continue;
        expect(
          names.contains(name) || names.any((n) => n.startsWith('${name}_')),
          isTrue,
          reason: '$name used in ${f.path}',
        );
      }
    }
  });
}
