import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'speech_lines.dart';

/// A playing sound. Opaque to scenes; pass it back to [AudioEngine] to modulate it.
class Voice {
  Voice._(this._handle, this._source);
  final SoundHandle _handle;
  final AudioSource _source;
}

/// Single audio layer for every scene, built on SoLoud (low latency, many voices,
/// per-voice pitch glides and filters).
///
/// All methods are no-ops until [init] succeeds, so scenes run silently in widget tests.
class AudioEngine {
  AudioEngine._();

  static final AudioEngine instance = AudioEngine._();

  /// Sounds that get a low-pass filter so scenes can sweep their brightness.
  static const _filtered = {'synth_loop'};

  /// At most this many one-shots per [_burstWindow]; extra hits are dropped so palm
  /// smashes don't become a wall of noise.
  static const _burstLimit = 6;
  static const _burstWindow = Duration(milliseconds: 100);

  final Map<String, AudioSource> _sources = {};

  /// The spoken line playing now, so a new one replaces it instead of talking over it.
  Voice? _speaking;
  final List<DateTime> _recentHits = [];
  final Completer<void> _readyCompleter = Completer<void>();
  bool _ready = false;

  bool get ready => _ready;

  /// Completes once [init] has loaded the sounds (never, if audio is unavailable).
  Future<void> get whenReady => _readyCompleter.future;

  bool has(String name) => _sources.containsKey(name);

  /// A random loaded variant `<base>_0`, `<base>_1`, ... avoiding [avoid];
  /// falls back to `<base>` itself when no variants are bundled.
  String variant(String base, Random random, {String? avoid}) {
    final options = [
      for (var i = 0; i < 8; i++)
        if (_sources.containsKey('${base}_$i')) '${base}_$i',
    ];
    if (options.isEmpty) return base;
    if (options.length > 1 && avoid != null) options.remove(avoid);
    return options[random.nextInt(options.length)];
  }

  /// Initializes SoLoud and preloads every sound by base name: plain names come from
  /// assets/sounds/, `speech/<id>` from assets/speech/ (see [allSoundNames]).
  Future<void> init(Iterable<String> names) async {
    try {
      final soloud = SoLoud.instance;
      await soloud.init(bufferSize: 512);
      soloud.setMaxActiveVoiceCount(32);
      final missing = <String>[];
      for (final name in names) {
        try {
          final path = name.startsWith('speech/')
              ? 'assets/$name.wav'
              : 'assets/sounds/$name.wav';
          final source = await soloud.loadAsset(path);
          if (_filtered.contains(name)) source.filters.biquadFilter.activate();
          _sources[name] = source;
        } catch (_) {
          // Optional sounds (e.g. sample variants) may not be bundled.
          missing.add(name);
        }
      }
      if (missing.isNotEmpty) {
        debugPrint('AudioEngine: ${missing.length} sounds not bundled');
      }
      _ready = true;
      _readyCompleter.complete();
    } catch (e) {
      debugPrint('AudioEngine init failed: $e');
    }
  }

  /// One-shot sound. [speed] repitches it (2.0 = one octave up).
  Voice? hit(
    String name, {
    double volume = 1,
    double speed = 1,
    double pan = 0,
  }) {
    if (!_ready) return null;
    final now = DateTime.now();
    _recentHits.removeWhere((t) => now.difference(t) > _burstWindow);
    if (_recentHits.length >= _burstLimit) return null;
    _recentHits.add(now);
    return _play(name, volume: volume, speed: speed, pan: pan, looping: false);
  }

  /// Says a spoken line (tool/voice_lines.dart) by id. Speech is never dropped by the
  /// burst limit, and a new line cuts the previous one short.
  Voice? say(String id, {double volume = 1}) {
    final previous = _speaking;
    if (previous != null) {
      release(previous, fadeOut: const Duration(milliseconds: 80));
    }
    return _speaking = _play(
      'speech/$id',
      volume: volume,
      speed: 1,
      pan: 0,
      looping: false,
    );
  }

  /// Looping sound that fades in from silence. Stop it with [release].
  Voice? loop(
    String name, {
    double volume = 1,
    double speed = 1,
    Duration fadeIn = const Duration(milliseconds: 150),
  }) {
    final voice = _play(name, volume: 0, speed: speed, pan: 0, looping: true);
    if (voice != null) setVolume(voice, volume, glide: fadeIn);
    return voice;
  }

  Voice? _play(
    String name, {
    required double volume,
    required double speed,
    required double pan,
    required bool looping,
  }) {
    final source = _sources[name];
    if (!_ready || source == null) return null;
    try {
      final soloud = SoLoud.instance;
      final handle = soloud.play(
        source,
        volume: volume,
        pan: pan.clamp(-1.0, 1.0),
        looping: looping,
        paused: speed != 1,
      );
      if (speed != 1) {
        soloud.setRelativePlaySpeed(handle, speed);
        soloud.setPause(handle, false);
      }
      return Voice._(handle, source);
    } catch (e) {
      debugPrint('AudioEngine play $name failed: $e');
      return null;
    }
  }

  void setVolume(Voice voice, double volume, {Duration glide = Duration.zero}) {
    _guard(() {
      final soloud = SoLoud.instance;
      if (glide == Duration.zero) {
        soloud.setVolume(voice._handle, volume);
      } else {
        soloud.fadeVolume(voice._handle, volume, glide);
      }
    });
  }

  /// Pitch as playback-speed ratio. A [glide] gives a smooth portamento.
  void setSpeed(Voice voice, double speed, {Duration glide = Duration.zero}) {
    _guard(() {
      final soloud = SoLoud.instance;
      final s = speed.clamp(0.05, 8.0);
      if (glide == Duration.zero) {
        soloud.setRelativePlaySpeed(voice._handle, s);
      } else {
        soloud.fadeRelativePlaySpeed(voice._handle, s, glide);
      }
    });
  }

  void setPan(Voice voice, double pan) =>
      _guard(() => SoLoud.instance.setPan(voice._handle, pan.clamp(-1.0, 1.0)));

  /// Low-pass cutoff in Hz; only for sounds listed in [_filtered].
  void setCutoff(Voice voice, double hz, {Duration glide = Duration.zero}) {
    _guard(() {
      final param = voice._source.filters.biquadFilter.frequency(
        soundHandle: voice._handle,
      );
      if (glide == Duration.zero) {
        param.value = hz;
      } else {
        param.fadeFilterParameter(to: hz, time: glide);
      }
    });
  }

  /// Fades out and stops. Safe to call on a voice that already ended.
  void release(
    Voice voice, {
    Duration fadeOut = const Duration(milliseconds: 300),
  }) {
    _guard(() {
      final soloud = SoLoud.instance;
      if (fadeOut == Duration.zero) {
        soloud.stop(voice._handle);
        return;
      }
      soloud.fadeVolume(voice._handle, 0, fadeOut);
      soloud.scheduleStop(voice._handle, fadeOut);
    });
  }

  void _guard(void Function() action) {
    if (!_ready) return;
    try {
      action();
    } catch (e) {
      debugPrint('AudioEngine: $e');
    }
  }
}

/// Picks indices at random but never the same one twice in a row.
class NotePicker {
  NotePicker(this.count, [Random? random]) : _random = random ?? Random();

  final int count;
  final Random _random;
  int _last = -1;

  int next() {
    if (count <= 1) return 0;
    if (_last < 0) return _last = _random.nextInt(count);
    var n = _random.nextInt(count - 1);
    if (n >= _last) n++;
    _last = n;
    return n;
  }
}

/// Recorded voice variants per animal (tool/sample_sources/, see CREDITS.md).
const _voiceVariants = {'dog': 3, 'cat': 2, 'duck': 3, 'bird': 3, 'cow': 3};

/// Every sound under assets/sounds/, by base name (see tool/gen_tones.dart).
final allSoundNames = [
  for (var i = 0; i < 8; i++) 'note_$i',
  'drag_loop',
  for (final inst in ['marimba', 'flute', 'bell', 'guitar'])
    for (var i = 0; i < 8; i++) 'inst_${inst}_$i',
  for (var i = 0; i < 5; i++) 'inst_drum_$i',
  'synth_loop',
  'drone_loop',
  'slime_squish',
  'slime_loop',
  'slime_blop',
  'breeze',
  'menu_music',
  'pop',
  for (var i = 0; i < 3; i++) 'pop_$i',
  for (final MapEntry(key: animal, value: variants)
      in _voiceVariants.entries) ...[
    'voice_$animal',
    for (var i = 0; i < variants; i++) 'voice_${animal}_$i',
  ],
  for (final id in speechLines) 'speech/$id',
];
