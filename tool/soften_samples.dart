// Makes the recorded animal voices and pops gentler and evenly loud for small children.
// Reads the CC0 originals in tool/sample_sources/ and writes assets/sounds/.
// Run: dart run tool/soften_samples.dart
//
// Per file: remove rumble (high-pass), tame harsh/saturated highs (low-pass), then match
// perceived loudness (loudest 300 ms RMS) to a shared target, capping the peak.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const _sr = 44100;

/// Loudness target for the loudest 300 ms window, in dBFS.
const _voiceTarget = -20.0;
const _popTarget = -18.0;
const _peakCap = 0.7;

void main() {
  final src = Directory('tool/sample_sources');
  final out = Directory('assets/sounds');
  final files = src.listSync().whereType<File>().where((f) => f.path.endsWith('.wav')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final name = f.uri.pathSegments.last;
    var x = _readWav(f.readAsBytesSync());
    final pop = name.startsWith('pop_');
    x = _highPass(x, pop ? 300 : 140);
    // Only a gentle top-end trim: the cartoon/toy/voice sources are already soft, and
    // whistles and squeaks need their brightness.
    x = _lowPass(x, 7000);
    final before = _loudness(x);
    final target = pop ? _popTarget : _voiceTarget;
    var gain = pow(10, (target - before) / 20).toDouble();
    final peak = x.fold<double>(0, (m, v) => max(m, v.abs())) * gain;
    if (peak > _peakCap) gain *= _peakCap / peak;
    x = [for (final v in x) v * gain];
    _fade(x);
    File('${out.path}/$name').writeAsBytesSync(_writeWav(x));
    stdout.writeln(
      '${name.padRight(20)} ${before.toStringAsFixed(1)} -> ${_loudness(x).toStringAsFixed(1)} dBFS',
    );
  }
}

double _loudness(List<double> x) {
  final win = (0.3 * _sr).round();
  var best = 0.0;
  for (var i = 0; i < max(1, x.length - win); i += 2205) {
    var sum = 0.0;
    final end = min(x.length, i + win);
    for (var k = i; k < end; k++) {
      sum += x[k] * x[k];
    }
    best = max(best, sqrt(sum / (end - i)));
  }
  return 20 * log(best + 1e-9) / ln10;
}

/// RBJ biquad low-pass (Butterworth Q).
List<double> _lowPass(List<double> x, double fc) => _biquad(x, fc, low: true);
List<double> _highPass(List<double> x, double fc) => _biquad(x, fc, low: false);

List<double> _biquad(List<double> x, double fc, {required bool low}) {
  final w0 = 2 * pi * fc / _sr;
  final alpha = sin(w0) / (2 * sqrt1_2);
  final c = cos(w0);
  final b0 = low ? (1 - c) / 2 : (1 + c) / 2;
  final b1 = low ? 1 - c : -(1 + c);
  final b2 = b0;
  final a0 = 1 + alpha, a1 = -2 * c, a2 = 1 - alpha;
  final y = List<double>.filled(x.length, 0);
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
  for (var i = 0; i < x.length; i++) {
    final v = (b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0;
    x2 = x1;
    x1 = x[i];
    y2 = y1;
    y1 = v;
    y[i] = v;
  }
  return y;
}

void _fade(List<double> x) {
  final fadeIn = min(x.length, (0.01 * _sr).round());
  final fadeOut = min(x.length, (0.04 * _sr).round());
  for (var i = 0; i < fadeIn; i++) {
    x[i] *= i / fadeIn;
  }
  for (var i = 0; i < fadeOut; i++) {
    x[x.length - 1 - i] *= i / fadeOut;
  }
}

/// Reads a 16-bit PCM mono WAV (the format of every source file).
List<double> _readWav(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  var off = 12;
  while (off + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(off, off + 4));
    final len = data.getUint32(off + 4, Endian.little);
    if (id == 'data') {
      final n = len ~/ 2;
      return [for (var i = 0; i < n; i++) data.getInt16(off + 8 + i * 2, Endian.little) / 32768];
    }
    off += 8 + len + (len.isOdd ? 1 : 0);
  }
  throw const FormatException('no data chunk');
}

Uint8List _writeWav(List<double> x) {
  final n = x.length;
  final b = ByteData(44 + n * 2);
  void ascii(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      b.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  b.setUint32(4, 36 + n * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, _sr, Endian.little);
  b.setUint32(28, _sr * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  b.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    b.setInt16(44 + i * 2, (x[i] * 32767).round().clamp(-32768, 32767), Endian.little);
  }
  return b.buffer.asUint8List();
}
