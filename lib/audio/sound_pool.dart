import 'audio_engine.dart';

/// Plays the pentatonic tap notes and the drag loop bundled in assets/sounds.
abstract class NotePlayer {
  static const noteCount = 8;

  Future<void> init();

  /// One-shot note for a tap. [note] is 0 (low) .. [noteCount]-1 (high).
  void play(int note);

  /// Fades in the looping drag sound. Safe to call while already looping.
  void startLoop();

  /// Fades out and stops the drag sound. Safe to call when not looping.
  void stopLoop();

  Future<void> dispose();
}

/// [NotePlayer] backed by the shared [AudioEngine]: one-shot notes plus a looping
/// drag sound that fades in and out.
class SoundPool implements NotePlayer {
  SoundPool({
    AudioEngine? engine,
    this.minGap = const Duration(milliseconds: 40),
    this.volume = 0.35,
    this.loopVolume = 0.4,
  }) : _engine = engine ?? AudioEngine.instance;

  final AudioEngine _engine;

  /// Playback volume (0..1). The generated notes are already soft; this keeps them gentle.
  final double volume;

  /// Target volume of the drag loop once faded in.
  final double loopVolume;

  /// Bursts closer than this are dropped to avoid a wall of noise on palm smashes.
  final Duration minGap;

  static const _fadeIn = Duration(milliseconds: 180);
  static const _fadeOut = Duration(milliseconds: 450);

  DateTime _lastPlay = DateTime.fromMillisecondsSinceEpoch(0);
  Voice? _loop;

  /// Sounds are preloaded by [AudioEngine.init] at startup.
  @override
  Future<void> init() async {}

  @override
  void play(int note) {
    final now = DateTime.now();
    if (now.difference(_lastPlay) < minGap) return;
    _lastPlay = now;
    final clamped = note.clamp(0, NotePlayer.noteCount - 1);
    _engine.hit('note_$clamped', volume: volume);
  }

  @override
  void startLoop() {
    _loop ??= _engine.loop('drag_loop', volume: loopVolume, fadeIn: _fadeIn);
  }

  @override
  void stopLoop() {
    final loop = _loop;
    if (loop == null) return;
    _loop = null;
    _engine.release(loop, fadeOut: _fadeOut);
  }

  @override
  Future<void> dispose() async => stopLoop();
}
