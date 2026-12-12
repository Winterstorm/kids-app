// Generates the menu background music: a slow, gentle music-box waltz over a soft pad.
// The loop is seamless (note tails wrap around to the start).
// Run: dart run tool/gen_music.dart
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const _sr = 44100;

/// Beats per minute (3/4 time).
const _bpm = 76.0;
const _beat = 60 / _bpm;
const _bar = 3 * _beat;

/// MIDI note to Hz.
double _hz(int midi) => 440 * pow(2, (midi - 69) / 12).toDouble();

// Note names used below (MIDI numbers).
const c3 = 48, d3 = 50, e3 = 52, f3 = 53, g3 = 55, a3 = 57;
const c4 = 60, d4 = 62, e4 = 64, f4 = 65, g4 = 67, a4 = 69, b4 = 71;
const c5 = 72, d5 = 74, e5 = 76, g5 = 79, a5 = 81, c6 = 84;

/// One chord per bar: (bass, [chord tones for the broken accompaniment]).
const _chords = [
  (c3, [e4, g4]), // C
  (a3, [c4, e4]), // Am
  (f3, [a4, c5]), // F
  (g3, [b4, d5]), // G
  (c3, [e4, g4]), // C
  (e3, [g4, b4]), // Em
  (f3, [a4, c5]), // F
  (c3, [e4, g4]), // C
  (a3, [c4, e4]), // Am
  (f3, [a4, c5]), // F
  (c3, [e4, g4]), // C
  (g3, [b4, d5]), // G
  (f3, [a4, c5]), // F
  (c3, [e4, g4]), // C
  (g3, [b4, d5]), // G
  (c3, [e4, g4]), // C
];

/// Melody per bar: (midi, beats). Each bar adds up to 3 beats.
const _melody = [
  [(e5, 2), (g5, 1)],
  [(a5, 2), (g5, 1)],
  [(a5, 1), (g5, 1), (e5, 1)],
  [(d5, 3)],
  [(e5, 2), (g5, 1)],
  [(g5, 1), (e5, 1), (d5, 1)],
  [(c5, 1), (d5, 1), (e5, 1)],
  [(c5, 3)],
  [(a5, 2), (c6, 1)],
  [(a5, 2), (g5, 1)],
  [(e5, 1), (g5, 1), (e5, 1)],
  [(d5, 3)],
  [(a5, 2), (g5, 1)],
  [(e5, 2), (d5, 1)],
  [(d5, 1), (e5, 1), (d5, 1)],
  [(c5, 3)],
];

void main() {
  final n = (_chords.length * _bar * _sr).round();
  final out = List<double>.filled(n, 0);

  for (var b = 0; b < _chords.length; b++) {
    final start = b * _bar;
    final (bass, tones) = _chords[b];
    // Soft bass on the downbeat, broken chord on beats 2 and 3 (music-box style).
    _add(out, start, _hz(bass + 12), 0.32, decay: 1.2, len: _bar + 0.8);
    _add(out, start + _beat, _hz(tones[0]), 0.16, decay: 2.2, len: 2.2);
    _add(out, start + 2 * _beat, _hz(tones[1]), 0.16, decay: 2.2, len: 2.2);
    // Sustained pad under the whole bar.
    _pad(out, start, _bar, [bass + 12, ...tones.map((t) => t - 12)]);

    var beat = 0;
    for (final (midi, beats) in _melody[b]) {
      _add(out, start + beat * _beat, _hz(midi), 0.42, decay: 2.0, len: 3.0);
      beat += beats;
    }
  }

  // Normalize to a gentle peak; the app also plays it at reduced volume.
  final peak = out.fold(1e-9, (m, v) => max(m, v.abs()));
  final samples = [for (final v in out) v / peak * 0.5];
  File('assets/sounds/menu_music.wav').writeAsBytesSync(_wav(samples));
  stdout.writeln(
    'menu_music.wav: ${(n / _sr).toStringAsFixed(1)} s, seamless loop',
  );
}

/// Adds a music-box note (sine plus quickly fading bright partials), wrapping at the end.
void _add(
  List<double> out,
  double at,
  double f,
  double amp, {
  required double decay,
  required double len,
}) {
  final s0 = (at * _sr).round();
  final count = (len * _sr).round();
  for (var k = 0; k < count; k++) {
    final t = k / _sr;
    final env =
        min(1.0, t / 0.004) * exp(-t * decay) * min(1.0, (len - t) / 0.3);
    final v =
        sin(2 * pi * f * t) +
        0.25 * sin(2 * pi * f * 2 * t) * exp(-t * 6) +
        0.08 * sin(2 * pi * f * 3.01 * t) * exp(-t * 12);
    out[(s0 + k) % out.length] += amp * env * v;
  }
}

/// Very quiet sustained chord that swells in and out over [len], overlapping the next bar.
void _pad(List<double> out, double at, double len, List<int> notes) {
  final s0 = (at * _sr).round();
  final total = len + 0.6;
  final count = (total * _sr).round();
  for (var k = 0; k < count; k++) {
    final t = k / _sr;
    final env = pow(sin(pi * t / total), 2).toDouble();
    var v = 0.0;
    for (final m in notes) {
      final f = _hz(m);
      v += sin(2 * pi * f * t) + 0.3 * sin(2 * pi * f * 1.003 * t + 1);
    }
    out[(s0 + k) % out.length] += 0.035 * env * v;
  }
}

/// Encodes samples in [-1, 1] as a 16-bit mono PCM WAV file.
Uint8List _wav(List<double> samples) {
  final n = samples.length;
  final data = ByteData(44 + n * 2);
  void ascii(int off, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(off + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, 36 + n * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, _sr, Endian.little);
  data.setUint32(28, _sr * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  data.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    data.setInt16(
      44 + i * 2,
      (samples[i] * 32767).round().clamp(-32768, 32767),
      Endian.little,
    );
  }
  return data.buffer.asUint8List();
}
