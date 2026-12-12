// Generates soft pentatonic notes as 16-bit mono WAV files.
// Run: dart run tool/gen_tones.dart [name prefix ...]
// With prefixes (e.g. `inst_guitar inst_bell`) only matching sounds are rewritten.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'scene_sounds.dart';

const sampleRate = 44100;
const durationSec = 0.6;

// C major pentatonic across ~1.5 octaves: C5 D5 E5 G5 A5 C6 D6 E6.
const frequencies = [
  523.25,
  587.33,
  659.25,
  783.99,
  880.00,
  1046.50,
  1174.66,
  1318.51,
];

void main(List<String> prefixes) {
  final outDir = Directory('assets/sounds')..createSync(recursive: true);
  bool wanted(String name) =>
      prefixes.isEmpty || prefixes.any((p) => name.startsWith(p));
  var written = 0;
  void write(String name, List<double> Function() samples) {
    if (!wanted(name)) return;
    File('${outDir.path}/$name.wav').writeAsBytesSync(_wav(samples()));
    written++;
  }

  for (var i = 0; i < frequencies.length; i++) {
    write('note_$i', () => _note(frequencies[i]));
  }
  write('drag_loop', _dragLoop);
  sceneSounds().forEach((name, samples) => write(name, () => samples));
  stdout.writeln('Generated $written sounds in ${outDir.path}');
}

/// Soft shimmering pad for drags. Every component completes a whole number of cycles
/// in [loopSec], so the file loops without a click.
List<double> _dragLoop() {
  const loopSec = 4.0;
  // (frequency Hz, amplitude-modulation rate Hz, phase, weight). freq * loopSec and
  // rate * loopSec are integers, which keeps the loop seamless.
  const partials = [
    (523.25, 0.5, 0.0, 1.0), // C5
    (659.25, 0.75, 1.3, 0.8), // E5
    (784.0, 1.0, 2.1, 0.7), // G5
    (1046.5, 1.25, 0.7, 0.4), // C6
    (1318.5, 2.0, 2.9, 0.15), // E6 sparkle
  ];
  final n = (sampleRate * loopSec).round();
  final out = List<double>.filled(n, 0);
  var peak = 0.0;
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    var v = 0.0;
    for (final (f, rate, phase, w) in partials) {
      final breathe = 0.55 + 0.45 * sin(2 * pi * rate * t + phase);
      v += w * breathe * sin(2 * pi * f * t);
    }
    out[i] = v;
    peak = max(peak, v.abs());
  }
  return [for (final v in out) v / peak * 0.3];
}

List<double> _note(double freq) {
  final n = (sampleRate * durationSec).round();
  final out = List<double>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    // Fast attack (10 ms), exponential decay: a gentle "bell/marimba" feel.
    final attack = min(1.0, t / 0.01);
    final decay = exp(-t * 6);
    // Fundamental plus a soft octave harmonic for warmth.
    final s = sin(2 * pi * freq * t) + 0.25 * sin(2 * pi * freq * 2 * t);
    final v = (s / 1.25) * attack * decay * 0.5; // 0.5 = keep it quiet
    out[i] = v;
  }
  return out;
}

/// Encodes samples in [-1, 1] as a 16-bit mono PCM WAV file.
Uint8List _wav(List<double> samples) {
  final n = samples.length;
  final pcm = ByteData(n * 2);
  for (var i = 0; i < n; i++) {
    pcm.setInt16(
      i * 2,
      (samples[i] * 32767).round().clamp(-32768, 32767),
      Endian.little,
    );
  }

  final dataLen = n * 2;
  final header = ByteData(44);
  void ascii(int off, String s) {
    for (var i = 0; i < s.length; i++) {
      header.setUint8(off + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  header.setUint32(4, 36 + dataLen, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  header.setUint32(16, 16, Endian.little); // PCM chunk size
  header.setUint16(20, 1, Endian.little); // PCM format
  header.setUint16(22, 1, Endian.little); // mono
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little); // byte rate
  header.setUint16(32, 2, Endian.little); // block align
  header.setUint16(34, 16, Endian.little); // bits per sample
  ascii(36, 'data');
  header.setUint32(40, dataLen, Endian.little);

  return Uint8List.fromList([
    ...header.buffer.asUint8List(),
    ...pcm.buffer.asUint8List(),
  ]);
}
