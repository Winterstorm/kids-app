// Procedural sounds for the scenes (instruments, synth loops, mesh, field, animal voices).
// Used by tool/gen_tones.dart; every sound is normalized to a gentle peak.
import 'dart:math';

const _sr = 44100;

/// Instrument notes: C major pentatonic from C4 to E5 (8 notes).
const instrumentFreqs = [
  261.63,
  293.66,
  329.63,
  392.00,
  440.00,
  523.25,
  587.33,
  659.25,
];

/// Drum pitches (Hz), low to high.
// Phone speakers barely reproduce < 150 Hz, so the drums sit higher and carry overtones.
const drumFreqs = [150.0, 180.0, 215.0, 255.0, 300.0];

Map<String, List<double>> sceneSounds() {
  final out = <String, List<double>>{};
  for (var i = 0; i < instrumentFreqs.length; i++) {
    final f = instrumentFreqs[i];
    out['inst_marimba_$i'] = _norm(_marimba(f), 0.55);
    out['inst_flute_$i'] = _norm(_flute(f * 2, i), 0.45);
    out['inst_bell_$i'] = _norm(_bell(f), 0.4);
    out['inst_guitar_$i'] = _norm(_guitar(f / 2, i), 0.45);
  }
  for (var i = 0; i < drumFreqs.length; i++) {
    out['inst_drum_$i'] = _norm(_drum(drumFreqs[i], i), 0.9);
  }
  out['synth_loop'] = _norm(_synthLoop(), 0.5);
  out['drone_loop'] = _norm(_droneLoop(), 0.5);
  out['slime_squish'] = _norm(_squish(), 0.55);
  out['slime_loop'] = _norm(_slimeLoop(), 0.45);
  out['slime_blop'] = _norm(_blop(), 0.5);
  out['breeze'] = _norm(_breeze(), 0.4);
  out['pop'] = _norm(_pop(), 0.4);
  out['voice_duck'] = _norm(_duck(), 0.5);
  out['voice_cat'] = _norm(_cat(), 0.5);
  out['voice_dog'] = _norm(_dog(), 0.5);
  out['voice_bird'] = _norm(_bird(), 0.4);
  out['voice_cow'] = _norm(_cow(), 0.55);
  return out;
}

List<double> _norm(List<double> s, double peak) {
  var m = 1e-9;
  for (final v in s) {
    m = max(m, v.abs());
  }
  return [for (final v in s) v / m * peak];
}

List<double> _render(double seconds, double Function(double t) f) =>
    List.generate((seconds * _sr).round(), (i) => f(i / _sr));

double _attack(double t, double a) => min(1.0, t / a);

/// Short fade at the very end so one-shots never click.
double _tail(double t, double len) => min(1.0, (len - t) / 0.02).clamp(0, 1);

List<double> _marimba(double f) => _render(0.9, (t) {
  final env = _attack(t, 0.002) * _tail(t, 0.9);
  return env *
      (sin(2 * pi * f * t) * exp(-t * 6) +
          0.35 * sin(2 * pi * f * 4 * t) * exp(-t * 18) +
          0.08 * sin(2 * pi * f * 10 * t) * exp(-t * 40));
});

List<double> _flute(double f, int seed) {
  final rnd = Random(seed + 7);
  var noise = 0.0;
  return _render(0.9, (t) {
    noise = noise * 0.97 + (rnd.nextDouble() - 0.5) * 0.03;
    final vib = 1 + 0.006 * sin(2 * pi * 5 * t) * min(1.0, t / 0.25);
    final ph = 2 * pi * f * vib * t;
    final env =
        _attack(t, 0.07) * exp(-max(0.0, t - 0.25) * 3.5) * _tail(t, 0.9);
    return env *
        (sin(ph) + 0.15 * sin(2 * ph) + 0.05 * sin(3 * ph) + noise * 2);
  });
}

/// Soft celesta-like bell: one octave lower than a glockenspiel, mostly fundamental,
/// with faint overtones that fade out fast so the strike never sounds piercing.
List<double> _bell(double f) {
  const ratios = [1.0, 2.0, 2.76, 5.4];
  const amps = [1.0, 0.3, 0.12, 0.03];
  const decays = [2.2, 5.0, 8.0, 14.0];
  return _render(1.6, (t) {
    var v = 0.0;
    for (var k = 0; k < ratios.length; k++) {
      v += amps[k] * sin(2 * pi * f * ratios[k] * t) * exp(-t * decays[k]);
    }
    return v * _attack(t, 0.008) * _tail(t, 1.6);
  });
}

/// Karplus-Strong plucked string: a noise burst through a damped delay line.
List<double> _guitar(double f, int seed) {
  final rnd = Random(seed + 101);
  final period = (_sr / f).round();
  final line = List<double>.generate(period, (_) => rnd.nextDouble() * 2 - 1);
  // Soften the pluck so it sounds like a nylon string plucked with the thumb, not a
  // harpsichord: a heavily smoothed excitation has few high harmonics to begin with.
  for (var k = 0; k < 8; k++) {
    for (var i = 1; i < period; i++) {
      line[i] = (line[i] + line[i - 1]) / 2;
    }
  }
  var idx = 0;
  var lp = 0.0;
  return _render(1.6, (t) {
    final next = (idx + 1) % period;
    final v = line[idx];
    line[idx] = 0.995 * 0.5 * (line[idx] + line[next]);
    idx = next;
    // Gentle low-pass on the output takes the remaining edge off the attack.
    lp += (v - lp) * 0.35;
    return lp * _attack(t, 0.006) * _tail(t, 1.6);
  });
}

List<double> _drum(double f, int seed) {
  final rnd = Random(seed + 31);
  var phase = 0.0;
  var lp = 0.0;
  return _render(0.5, (t) {
    final freq = f * (1 + 0.5 * exp(-t * 35));
    phase += 2 * pi * freq / _sr;
    // Membrane modes (1, 1.59, 2.14) give the hand-drum "tok" the speaker can play.
    final body =
        sin(phase) * exp(-t * 9) +
        0.5 * sin(phase * 1.59) * exp(-t * 14) +
        0.25 * sin(phase * 2.14) * exp(-t * 20);
    lp += ((rnd.nextDouble() - 0.5) - lp) * 0.3;
    final slap = lp * exp(-t * 60) * 0.9;
    return (body + slap) * _attack(t, 0.001) * _tail(t, 0.5);
  });
}

/// Warm, slightly detuned saw-like pad at 220 Hz. Every partial completes a whole number
/// of cycles in 2 s, so it loops seamlessly and can be pitched with playback speed.
List<double> _synthLoop() => _render(2.0, (t) {
  var v = 0.0;
  for (var n = 1; n <= 8; n++) {
    final a = 1 / pow(n, 1.3);
    v += a * sin(2 * pi * 220 * n * t);
    v += a * 0.6 * sin(2 * pi * 220.5 * n * t + n);
  }
  return v;
});

/// Deep, slowly breathing drone (55/110/165 Hz), seamless over 4 s.
List<double> _droneLoop() => _render(4.0, (t) {
  final breathe = 0.75 + 0.25 * sin(2 * pi * 0.5 * t);
  return breathe *
      (sin(2 * pi * 55 * t) +
          0.6 * sin(2 * pi * 110 * t + 0.4) +
          0.25 * sin(2 * pi * 165 * t + 1.1));
});

/// Wet "squish": a pitch-dropping blorp under a low-passed noise smear.
List<double> _squish() {
  final rnd = Random(5);
  var phase = 0.0;
  var lp = 0.0;
  return _render(0.4, (t) {
    final freq =
        90 + 170 * exp(-t * 12) + 15 * sin(2 * pi * 18 * t) * exp(-t * 6);
    phase += 2 * pi * freq / _sr;
    final cutoff = 0.02 + 0.25 * exp(-t * 14);
    lp += ((rnd.nextDouble() - 0.5) - lp) * cutoff;
    return (sin(phase) * 0.8 + lp * 2.2) *
        exp(-t * 7) *
        _attack(t, 0.006) *
        _tail(t, 0.4);
  });
}

/// Gloopy bubbling while the finger moves through the slime. Every blip decays inside the
/// loop and the noise bed's modulation completes whole cycles, so it loops seamlessly.
List<double> _slimeLoop() {
  const loopSec = 2.0;
  final rnd = Random(12);
  final n = (loopSec * _sr).round();
  final out = List<double>.filled(n, 0);
  var lp = 0.0;
  for (var i = 0; i < n; i++) {
    final t = i / _sr;
    lp += ((rnd.nextDouble() - 0.5) - lp) * 0.015;
    out[i] = lp * 3 * (0.6 + 0.4 * sin(2 * pi * 4 * t));
  }
  // Bubbly blips with rising pitch, like air escaping through goo.
  for (var k = 0; k < 9; k++) {
    final start = (k / 9 * loopSec + rnd.nextDouble() * 0.08) * _sr;
    final f0 = 140 + rnd.nextDouble() * 120;
    var phase = 0.0;
    for (var j = 0; j < (0.16 * _sr).round(); j++) {
      final t = j / _sr;
      phase += 2 * pi * f0 * (1 + 2.5 * t / 0.16) / _sr;
      final idx = (start.round() + j) % n;
      out[idx] += 0.5 * sin(phase) * exp(-t * 28) * min(1.0, t / 0.004);
    }
  }
  return out;
}

/// Little drop-like "blop" when a gap in the slime closes.
List<double> _blop() {
  var phase = 0.0;
  return _render(0.18, (t) {
    phase += 2 * pi * (260 + 900 * t) / _sr;
    return sin(phase) * exp(-t * 22) * _attack(t, 0.003) * _tail(t, 0.18);
  });
}

List<double> _breeze() {
  final rnd = Random(9);
  var lp = 0.0;
  return _render(1.8, (t) {
    final cutoff = 0.02 + 0.03 * sin(pi * t / 1.8);
    lp += ((rnd.nextDouble() - 0.5) - lp) * cutoff;
    final env = sin(pi * t / 1.8);
    return lp * env * env;
  });
}

List<double> _pop() {
  var phase = 0.0;
  return _render(0.12, (t) {
    phase += 2 * pi * (500 + 5000 * t) / _sr;
    return sin(phase) * exp(-t * 30) * _attack(t, 0.002) * _tail(t, 0.12);
  });
}

/// Harmonic "voice" with a pitch contour [freq] and amplitude contour [amp].
List<double> _voice(
  double seconds,
  double Function(double t) freq,
  double Function(double t) amp, {
  int harmonics = 6,
  double tilt = 1.2,
}) {
  var phase = 0.0;
  return _render(seconds, (t) {
    phase += 2 * pi * freq(t) / _sr;
    var v = 0.0;
    for (var n = 1; n <= harmonics; n++) {
      v += sin(phase * n) / pow(n, tilt);
    }
    return v * amp(t) * _tail(t, seconds);
  });
}

double _bump(double t, double start, double len) {
  if (t < start || t > start + len) return 0;
  return sin(pi * (t - start) / len);
}

List<double> _duck() => _voice(
  0.5,
  (t) => t < 0.22 ? 520 - t * 400 : 500 - (t - 0.25) * 400,
  (t) => _bump(t, 0, 0.18) + _bump(t, 0.25, 0.2),
  harmonics: 9,
  tilt: 0.7,
);

List<double> _cat() => _voice(
  0.7,
  (t) => 480 + 280 * sin(pi * min(1.0, t / 0.7)) - t * 120,
  (t) => _bump(t, 0, 0.68),
  harmonics: 5,
);

List<double> _dog() => _voice(
  0.5,
  (t) => 260 - ((t % 0.25) * 320),
  (t) => _bump(t, 0, 0.16) + 0.9 * _bump(t, 0.26, 0.16),
  harmonics: 10,
  tilt: 0.9,
);

List<double> _bird() => _voice(
  0.45,
  (t) => 2200 + 1200 * ((t % 0.15) / 0.15),
  (t) => _bump(t, 0, 0.1) + _bump(t, 0.15, 0.1) + 0.8 * _bump(t, 0.3, 0.12),
  harmonics: 2,
  tilt: 2,
);

List<double> _cow() => _voice(
  1.1,
  (t) => 150 - t * 25 + 3 * sin(2 * pi * 5 * t),
  (t) => _attack(t, 0.15) * _bump(t, 0, 1.1),
  harmonics: 12,
  tilt: 1.0,
);
