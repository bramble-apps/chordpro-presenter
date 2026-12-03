// The kits' sounds: recorded hits from the bundled packs
// (assets/drums/*.drk, made by tool/make_drum_kits.py; credits in
// assets/drums/CREDITS.txt) for SoCal, Bluebird and Speakeasy, synthesised
// ones for 808 and After Party (Echoes' drum voice, lg-synth drums.rs: its
// Analog 808 and Electronic Pop recipes), and the mixer that lays the hits
// into a stereo stream.
import 'dart:math' as math;
import 'dart:typed_data';

import 'groove.dart';

/// One recorded (or rendered) layer of a drum, at the output rate.
class DrumSound {
  /// The velocity it was played at (1..127).
  final int level;
  final Float32List data;
  const DrumSound(this.level, this.data);
}

/// A kit's sounds, ready to play at [rate].
class KitSounds {
  final int rate;
  final Map<Drum, List<DrumSound>> sounds;
  final Map<Drum, int> _rr = {};
  KitSounds(this.rate, this.sounds) {
    // Every layer to the loudness its velocity calls for (its first
    // 120 ms), the same curve as [pick]'s: so kits whose soft layers were
    // recorded quiet and kits whose layers were all normalised play alike,
    // and [mixLevel] sets the balance whatever kit it is.
    for (final e in sounds.entries.toList()) {
      sounds[e.key] = [
        for (final x in e.value) DrumSound(x.level, _levelled(x, rate)),
      ];
    }
    // Crashes shorter (a softer, quicker wash), and the swell made from the
    // kit's own crash: a mallet roll rising over about a second.
    final crash = sounds[Drum.crash];
    if (crash != null && crash.isNotEmpty && sounds[Drum.swell] == null) {
      sounds[Drum.swell] = [DrumSound(90, _swellOf(crash.first.data, rate))];
    }
    for (final d in const [Drum.crash, Drum.crash2]) {
      final list = sounds[d];
      if (list == null) continue;
      sounds[d] = [
        for (final s in list) DrumSound(s.level, _shorten(s.data, rate, 1.5)),
      ];
    }
  }

  static Float32List _levelled(DrumSound x, int rate) {
    final n = math.min(x.data.length, (0.12 * rate).round());
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      sum += x.data[i] * x.data[i];
    }
    final rms = n == 0 ? 0.0 : math.sqrt(sum / n);
    if (rms < 1e-5) return x.data;
    final want = 0.2 * math.pow(x.level / 127, 1.25);
    final g = (want / rms).clamp(0.02, 50.0);
    return Float32List.fromList([for (final v in x.data) v * g]);
  }

  static Float32List _shorten(Float32List x, int rate, double seconds) {
    final n = math.min(x.length, (seconds * rate).round());
    final out = Float32List.fromList(x.sublist(0, n));
    final fade = math.min(n, (0.6 * rate).round());
    for (var i = 0; i < fade; i++) {
      final g = i / fade;
      out[n - 1 - i] *= g * g;
    }
    return out;
  }

  /// A swell: the crash's wash (past its stick attack), many soft strokes
  /// overlapping, rising over [attack] then dying away.
  static Float32List _swellOf(Float32List crash, int rate) {
    const attack = 1.1, length = 2.0;
    final n = (length * rate).round();
    final out = Float32List(n);
    final skip = math.min(crash.length ~/ 4, (0.04 * rate).round());
    final strokes = 12;
    for (var k = 0; k < strokes; k++) {
      final at = (k * attack * rate / strokes).round();
      final g = 0.12 + 0.88 * k / (strokes - 1);
      for (var i = 0; at + i < n && skip + i < crash.length; i++) {
        out[at + i] += crash[skip + i] * g * 0.35;
      }
    }
    // a smooth rise (the strokes blur together), then the tail
    final a = (attack * rate).round();
    for (var i = 0; i < n; i++) {
      final up = i < a ? math.pow(i / a, 1.6).toDouble() : 1.0;
      final down = i > a ? math.max(0.0, 1 - (i - a) / (n - a)) : 1.0;
      out[i] *= up * down * down;
    }
    return out;
  }

  /// The sound for [drum] at [vel] and how loud to play it (null: the kit
  /// has nothing for it).
  (Float32List, double)? pick(Drum drum, double vel) {
    var d = drum;
    var gain = 1.0;
    var list = sounds[d];
    if (list == null || list.isEmpty) {
      final (sub, g) = _stand(d);
      if (sub == null) return null;
      d = sub;
      gain = g;
      list = sounds[d];
      if (list == null || list.isEmpty) return null;
    }
    // the nearest layer, then the takes in turn
    var best = list.first.level;
    for (final s in list) {
      if ((math.log(s.level / vel)).abs() < (math.log(best / vel)).abs()) {
        best = s.level;
      }
    }
    final takes = [for (final s in list) if (s.level == best) s];
    final i = (_rr[d] = ((_rr[d] ?? -1) + 1)) % takes.length;
    final g = math.pow((vel / best).clamp(0.05, 1.4), 1.25).toDouble();
    return (takes[i].data, gain * g * mixLevel(drum));
  }

  /// Pieces a kit may lack, played on another (with a gain).
  static (Drum?, double) _stand(Drum d) => switch (d) {
    Drum.brushTap => (Drum.snare, 0.55),
    Drum.brushSweep => (Drum.shaker, 0.5),
    Drum.clap => (Drum.handClap, 1),
    Drum.handClap => (Drum.clap, 1),
    Drum.tap => (Drum.sideStick, 0.45),
    Drum.crash2 => (Drum.crash, 0.8),
    Drum.hatHalf => (Drum.hatOpen, 0.6),
    Drum.rimshot => (Drum.snare, 1.15),
    Drum.rideBell => (Drum.ride, 1.1),
    Drum.tomMid => (Drum.tomHigh, 1),
    _ => (null, 0),
  };
}

/// Each drum's place in the mix.
double mixLevel(Drum d) => switch (d) {
  Drum.kick => 0.85,
  Drum.snare => 0.85,
  Drum.sideStick => 0.6,
  Drum.rimshot => 0.9,
  Drum.brushTap => 0.8,
  Drum.brushSweep => 0.45,
  Drum.clap => 0.7,
  // (cymbals well under kick and snare)
  Drum.hatClosed => 0.3,
  Drum.hatPedal => 0.26,
  Drum.hatOpen => 0.24,
  Drum.hatHalf => 0.26,
  Drum.ride => 0.2,
  Drum.rideBell => 0.16,
  Drum.crash => 0.3,
  Drum.crash2 => 0.26,
  Drum.swell => 0.32,
  Drum.tomHigh || Drum.tomMid || Drum.tomFloor => 0.75,
  Drum.tambourine => 0.32,
  Drum.shaker => 0.28,
  Drum.cowbell => 0.32,
  Drum.handClap => 0.5,
  Drum.tap => 0.55,
};

/// Where each drum sits, left (−1) to right, as the audience hears it.
double panOf(Drum d) => switch (d) {
  Drum.hatClosed || Drum.hatPedal || Drum.hatOpen || Drum.hatHalf => -0.3,
  Drum.ride || Drum.rideBell => 0.35,
  Drum.crash || Drum.swell => -0.4,
  Drum.crash2 => 0.4,
  Drum.tomHigh => -0.25,
  Drum.tomMid => 0.05,
  Drum.tomFloor => 0.3,
  Drum.tambourine || Drum.shaker || Drum.cowbell || Drum.handClap => 0.4,
  _ => 0,
};

// ---- The bundled packs ----

double _ulaw(int b) {
  final y = b / 255 * 2 - 1;
  return y.sign * (math.pow(256, y.abs()) - 1) / 255;
}

final Float32List _ulawTable = Float32List.fromList([
  for (var i = 0; i < 256; i++) _ulaw(i),
]);

/// Reads a pack ([bytes] of a .drk file) into sounds at [rate].
Map<Drum, List<DrumSound>> readPack(ByteData bytes, int rate) {
  final out = <Drum, List<DrumSound>>{};
  if (bytes.lengthInBytes < 6) return out;
  final magic = String.fromCharCodes([
    for (var i = 0; i < 4; i++) bytes.getUint8(i),
  ]);
  // DRK2: 16-bit samples; DRK1 (older packs): 8-bit mu-law.
  if (magic != 'DRK2' && magic != 'DRK1') return out;
  final pcm = magic == 'DRK2';
  final count = bytes.getUint16(4, Endian.little);
  final names = Drum.values.asNameMap();
  var p = 6;
  for (var k = 0; k < count; k++) {
    final len = bytes.getUint8(p);
    final name = String.fromCharCodes([
      for (var i = 0; i < len; i++) bytes.getUint8(p + 1 + i),
    ]);
    p += 1 + len;
    final level = bytes.getUint8(p);
    final srcRate = bytes.getUint32(p + 1, Endian.little);
    final frames = bytes.getUint32(p + 5, Endian.little);
    p += 9;
    final src = Float32List(frames);
    if (pcm) {
      for (var i = 0; i < frames; i++) {
        src[i] = bytes.getInt16(p + 2 * i, Endian.little) / 32768;
      }
      p += 2 * frames;
    } else {
      for (var i = 0; i < frames; i++) {
        src[i] = _ulawTable[bytes.getUint8(p + i)];
      }
      p += frames;
    }
    final drum = names[name];
    if (drum == null) continue;
    (out[drum] ??= []).add(DrumSound(level, resample(src, srcRate, rate)));
  }
  return out;
}

/// [x] from [from] Hz to [to] Hz (linear; drums don't mind).
Float32List resample(Float32List x, int from, int to) {
  if (from == to || x.isEmpty) return x;
  final n = (x.length * to / from).floor();
  final out = Float32List(n);
  final step = from / to;
  for (var i = 0; i < n; i++) {
    final p = i * step;
    final a = p.floor();
    final f = p - a;
    final b = math.min(a + 1, x.length - 1);
    out[i] = x[a] + (x[b] - x[a]) * f;
  }
  return out;
}

// ---- Synthesised kits (808, After Party) ----

class _Svf {
  final double a1, a2, a3, k;
  final int mode; // 0 low, 1 high, 2 band
  double _ic1 = 0, _ic2 = 0;
  _Svf._(this.a1, this.a2, this.a3, this.k, this.mode);

  factory _Svf(int mode, double hz, double q, int rate) {
    final g = math.tan(math.pi * math.min(hz, rate * 0.45) / rate);
    final k = 1 / math.max(q, 0.05);
    final a1 = 1 / (1 + g * (g + k));
    return _Svf._(a1, g * a1, g * g * a1, k, mode);
  }

  double run(double x) {
    final v3 = x - _ic2;
    final v1 = a1 * _ic1 + a2 * v3;
    final v2 = _ic2 + a2 * _ic1 + a3 * v3;
    _ic1 = 2 * v1 - _ic1;
    _ic2 = 2 * v2 - _ic2;
    return switch (mode) {
      0 => v2,
      1 => x - k * v1 - v2,
      _ => v1,
    };
  }
}

double _t60(double seconds, int rate) =>
    math.exp(math.log(0.001) / math.max(1e-4, seconds * rate));

/// A synthesised hit (Echoes' Hit: tones, noise, click, metal, bursts).
class _Hit {
  /// (start Hz, end Hz, glide seconds, amplitude, T60)
  final List<(double, double, double, double, double)> tones;

  /// (amplitude, T60, mode, Hz, Q, attack seconds)
  final (double, double, int, double, double, double)? noise, noise2;

  /// (amplitude, T60, band-pass Hz)
  final (double, double, double)? click;

  /// (amplitude, T60, frequency multiplier, band-pass Hz, high-pass Hz)
  final (double, double, double, double, double)? metal;

  /// (count, spacing seconds)
  final (int, double)? bursts;
  final double drive, gain, seconds;
  const _Hit({
    this.tones = const [],
    this.noise,
    this.noise2,
    this.click,
    this.metal,
    this.bursts,
    this.drive = 0,
    this.gain = 1,
    this.seconds = 0.5,
  });
}

const _metalHz = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0];

Float32List _render(_Hit h, int rate, int seed) {
  final n = (h.seconds * rate).round();
  final out = Float32List(n);
  final rnd = math.Random(seed);
  // tones
  for (final (f0, f1, glide, amp, t60) in h.tones) {
    final dec = _t60(t60, rate);
    final gk = math.exp(-1 / math.max(1e-4, glide * rate));
    var env = amp, g = f0 - f1, ph = 0.0;
    for (var i = 0; i < n; i++) {
      ph += (f1 + g) / rate;
      g *= gk;
      out[i] += math.sin(2 * math.pi * ph) * env;
      env *= dec;
    }
  }
  void noise((double, double, int, double, double, double)? nz, {bool bursts = false}) {
    if (nz == null) return;
    final (amp, t60, mode, hz, q, attack) = nz;
    final f = _Svf(mode, hz, q, rate);
    final dec = _t60(t60, rate);
    var env = amp;
    final atk = attack > 0 ? 1 / (attack * rate) : 1.0;
    var a = attack > 0 ? 0.0 : 1.0;
    var left = bursts && h.bursts != null ? h.bursts!.$1 - 1 : 0;
    final gap = bursts && h.bursts != null ? (h.bursts!.$2 * rate).round() : 0;
    var next = gap;
    for (var i = 0; i < n; i++) {
      if (left > 0 && i == next) {
        env = amp;
        left--;
        next += gap;
      }
      a = math.min(1, a + atk);
      out[i] += f.run(rnd.nextDouble() * 2 - 1) * env * a;
      env *= dec;
    }
  }

  noise(h.noise, bursts: true);
  noise(h.noise2);
  if (h.click case (final amp, final t60, final hz)) {
    final f = _Svf(2, hz, 0.8, rate);
    final dec = _t60(t60, rate);
    var env = amp * 3;
    for (var i = 0; i < math.min(n, rate ~/ 10); i++) {
      out[i] += f.run(i == 0 ? 1.0 : rnd.nextDouble() * 2 - 1) * env;
      env *= dec;
    }
  }
  if (h.metal case (final amp, final t60, final mul, final bp, final hp)) {
    if (amp > 0) {
      final fb = _Svf(2, bp, 1.2, rate), fh = _Svf(1, hp, 0.7, rate);
      final dec = _t60(t60, rate);
      final ph = [for (var k = 0; k < 6; k++) rnd.nextDouble()];
      final inc = [for (final hz in _metalHz) hz * mul / rate];
      var env = amp;
      for (var i = 0; i < n; i++) {
        var x = 0.0;
        for (var k = 0; k < 6; k++) {
          ph[k] += inc[k];
          if (ph[k] >= 1) ph[k] -= 1;
          x += ph[k] < 0.5 ? 1 : -1;
        }
        out[i] += fh.run(fb.run(x / 6)) * env;
        env *= dec;
      }
    }
  }
  final drive = h.drive;
  for (var i = 0; i < n; i++) {
    var x = out[i];
    if (drive > 0) {
      x = _tanh(x * (1 + drive * 3)) / (1 + drive);
    }
    out[i] = x * h.gain;
  }
  // a short fade at the end
  final fade = math.min(n, rate ~/ 50);
  for (var i = 0; i < fade; i++) {
    out[n - 1 - i] *= i / fade;
  }
  return out;
}

double _tanh(double x) {
  if (x > 20) return 1;
  if (x < -20) return -1;
  final e = math.exp(2 * x);
  return (e - 1) / (e + 1);
}

/// The hit recipes: kit 4 (Analog 808) and 6 (Electronic Pop) of Echoes'
/// drum synth, as [_Hit]s.
_Hit? _recipe(bool k808, Drum d) {
  (double, double, int, double, double, double) nz(
    double a,
    double t,
    int mode,
    double f,
    double q, [
    double atk = 0,
  ]) => (a, t, mode, f, q, atk);
  switch (d) {
    case Drum.kick:
      return k808
          ? const _Hit(
              tones: [(58 * 1.6, 52, 0.012, 1, 1.1)],
              click: (0.27, 0.006, 1500),
              gain: 0.9,
              seconds: 1.2,
            )
          : const _Hit(
              tones: [(160, 50, 0.03, 1, 0.7)],
              click: (0.45, 0.01, 2500),
              drive: 0.5,
              gain: 0.85,
              seconds: 0.8,
            );
    case Drum.snare || Drum.rimshot:
      return k808
          ? _Hit(
              tones: const [(238, 238, 0.01, 0.6, 0.12), (476, 476, 0.01, 0.35, 0.07)],
              noise: nz(0.75, 0.17, 2, 1800, 0.6),
              gain: 0.6,
              seconds: 0.4,
            )
          : _Hit(
              tones: const [(250, 200, 0.02, 0.5, 0.1)],
              noise: nz(0.7, 0.18, 1, 3500, 0.8),
              noise2: nz(0.25, 0.4, 2, 1200, 0.5),
              drive: 0.4,
              gain: 0.6,
              seconds: 0.45,
            );
    case Drum.sideStick:
      return const _Hit(
        tones: [(1700, 1700, 0.01, 0.4, 0.025), (480, 480, 0.01, 0.3, 0.03)],
        click: (0.8, 0.01, 2200),
        gain: 0.5,
        seconds: 0.12,
      );
    case Drum.clap || Drum.handClap:
      return _Hit(
        noise: nz(0.9, 0.012, 2, 1150, 2.2),
        noise2: nz(0.4, 0.18, 2, 1250, 1.6),
        bursts: (4, 0.0095),
        gain: 0.6,
        seconds: 0.35,
      );
    case Drum.brushTap:
      return _Hit(noise: nz(0.6, 0.12, 2, 2500, 0.7, 0.008), gain: 0.4, seconds: 0.2);
    case Drum.brushSweep:
      return _Hit(noise: nz(0.4, 0.5, 2, 4000, 0.6, 0.08), gain: 0.35, seconds: 0.5);
    case Drum.hatClosed || Drum.hatPedal || Drum.hatHalf || Drum.hatOpen:
      final t = switch (d) {
        Drum.hatClosed => 0.07,
        Drum.hatPedal => 0.05,
        Drum.hatHalf => 0.28,
        _ => 0.75,
      };
      return k808
          ? _Hit(metal: (0.7, t, 1.0, 10000, 7000), gain: 1.1, seconds: t + 0.05)
          : _Hit(
              metal: (0.7, t, 1.0, 11000, 8000),
              noise: nz(0.3, t, 1, 9000, 0.7),
              gain: 0.7,
              seconds: t + 0.05,
            );
    case Drum.crash || Drum.crash2 || Drum.swell:
      return _Hit(
        metal: (0.5, 2.4 * 0.7, 1.4, 7000, 4500),
        noise: nz(0.35, 2.4 * 0.6, 1, 6000, 0.6),
        gain: 0.5,
        seconds: 1.8,
      );
    case Drum.ride || Drum.rideBell:
      final bell = d == Drum.rideBell;
      return _Hit(
        metal: (
          0.45,
          bell ? 0.9 : 1.2,
          bell ? 2.6 : 1.7,
          bell ? 3500 : 8000,
          bell ? 1500 : 4000,
        ),
        gain: 0.9,
        seconds: 1.2,
      );
    case Drum.tomHigh || Drum.tomMid || Drum.tomFloor:
      final idx = switch (d) {
        Drum.tomFloor => 0,
        Drum.tomMid => 2,
        _ => 4,
      };
      final f = 65.0 * math.pow(2, idx * 0.42);
      return _Hit(
        tones: [(f * 1.5, f, 0.05, 1, k808 ? 0.5 : 0.35)],
        noise: nz(0.1, 0.03, 2, 3000, 0.7),
        gain: 0.65,
        seconds: 0.7,
      );
    case Drum.tambourine:
      return _Hit(noise: nz(0.5, 0.18, 2, 8000, 1.0), metal: (0.3, 0.2, 2.2, 9000, 6000), gain: 0.4, seconds: 0.3);
    case Drum.shaker:
      return _Hit(noise: nz(0.7, 0.06, 1, 6000, 0.8, 0.012), gain: 0.35, seconds: 0.12);
    case Drum.tap:
      return _Hit(noise: nz(0.5, 0.05, 2, 1800, 0.9, 0.002), gain: 0.35, seconds: 0.1);
    case Drum.cowbell:
      return const _Hit(
        tones: [(540, 540, 0.01, 0.5, 0.3), (800, 800, 0.01, 0.5, 0.25)],
        drive: 0.5,
        gain: 0.4,
        seconds: 0.35,
      );
  }
}

/// The 808 or After Party kit, rendered at [rate].
Map<Drum, List<DrumSound>> synthKit(String kitId, int rate) {
  final k808 = kitId == '808';
  final out = <Drum, List<DrumSound>>{};
  for (final d in Drum.values) {
    final h = _recipe(k808, d);
    if (h == null) continue;
    // (each kit's own trim, as Echoes' kit_trim)
    final data = _render(h, rate, d.index * 7 + (k808 ? 1 : 2));
    final trim = k808 ? 1.0 : 1.05;
    for (var i = 0; i < data.length; i++) {
      data[i] *= trim;
    }
    out[d] = [DrumSound(110, data)];
  }
  return out;
}

// ---- The mixer ----

/// Lays hits into a stereo stream: [add] a sound at an absolute frame
/// (from [head] on), [take] the next frames in order.
class DrumMixer {
  final int rate;
  final Float32List _l, _r;
  int head = 0;

  DrumMixer(this.rate, {double seconds = 4})
    : _l = Float32List((rate * seconds).round()),
      _r = Float32List((rate * seconds).round());

  int get capacity => _l.length;

  void add(int frame, Float32List data, double gain, double pan) {
    if (gain <= 0) return;
    final start = math.max(frame, head);
    final skip = start - frame;
    final n = math.min(data.length - skip, capacity - (start - head));
    if (n <= 0) return;
    final angle = (pan.clamp(-1.0, 1.0) + 1) * math.pi / 4;
    final gl = math.cos(angle) * math.sqrt2 * gain;
    final gr = math.sin(angle) * math.sqrt2 * gain;
    var at = start % capacity;
    for (var i = 0; i < n; i++) {
      final x = data[skip + i];
      _l[at] += x * gl;
      _r[at] += x * gr;
      if (++at == capacity) at = 0;
    }
  }

  /// The room: 0 dry .. 1 a big hall (the level glides there, so moving
  /// the slider never clicks; the tail keeps ringing across bars).
  double reverb = 0;
  double _wet = 0;
  DrumReverb? _room;

  /// The next [frames] (with the room, soft-limited), cleared behind.
  (Float32List, Float32List) take(
    int frames, {
    double level = 1,
    double? levelEnd,
  }) {
    final step = levelEnd == null ? 0.0 : (levelEnd - level) / frames;
    final l = Float32List(frames), r = Float32List(frames);
    var at = head % capacity;
    final target = reverb.clamp(0.0, 1.0);
    final glide = 1 - math.exp(-1 / (0.05 * rate));
    final useRoom = target > 0.0005 || _wet > 0.0005;
    final room = useRoom ? (_room ??= DrumReverb(rate)) : _room;
    for (var i = 0; i < frames; i++) {
      var dl = _l[at], dr = _r[at];
      if (useRoom) {
        _wet += (target - _wet) * glide;
        room!.size = 0.55 + 0.4 * target;
        final (wl, wr) = room.run(dl, dr);
        // (wet up; the dry a little down as the room grows)
        final w = _wet * 1.6;
        dl = dl * (1 - 0.2 * _wet) + wl * w;
        dr = dr * (1 - 0.2 * _wet) + wr * w;
      } else if (room != null && _wet != 0) {
        _wet = 0;
        room.clear();
      }
      final g = level + step * i;
      l[i] = _limit(dl * g);
      r[i] = _limit(dr * g);
      _l[at] = 0;
      _r[at] = 0;
      if (++at == capacity) at = 0;
    }
    head += frames;
    return (l, r);
  }

  void clear() {
    _l.fillRange(0, capacity, 0);
    _r.fillRange(0, capacity, 0);
  }

  static double _limit(double x) {
    final a = x.abs();
    if (a <= 0.8) return x;
    return x.sign * (0.8 + 0.2 * _tanh((a - 0.8) / 0.2));
  }
}

/// A room for the drums: Freeverb's damped combs and allpasses (stereo,
/// the right side's delays a little longer), fed through a high-pass so
/// the kick stays dry and tight. [size] 0..1 sets how long it rings.
class DrumReverb {
  final List<_Comb> _cl, _cr;
  final List<_Allpass> _al, _ar;
  double _hpL = 0, _hpR = 0, _xl = 0, _xr = 0;
  final double _hp;
  double size = 0.7;

  static const _combs = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617];
  static const _alls = [556, 441, 341, 225];

  DrumReverb(int rate)
    : _cl = [for (final d in _combs) _Comb(_scale(d, rate))],
      _cr = [for (final d in _combs) _Comb(_scale(d + 23, rate))],
      _al = [for (final d in _alls) _Allpass(_scale(d, rate))],
      _ar = [for (final d in _alls) _Allpass(_scale(d + 23, rate))],
      _hp = math.exp(-2 * math.pi * 220 / rate);

  static int _scale(int d, int rate) => math.max(1, (d * rate / 44100).round());

  (double, double) run(double l, double r) {
    // one-pole high-pass on the send
    _hpL = _hp * (_hpL + l - _xl);
    _hpR = _hp * (_hpR + r - _xr);
    _xl = l;
    _xr = r;
    final x = (_hpL + _hpR) * 0.012;
    final fb = 0.7 + 0.26 * size.clamp(0.0, 1.0);
    var wl = 0.0, wr = 0.0;
    for (final c in _cl) {
      wl += c.run(x, fb);
    }
    for (final c in _cr) {
      wr += c.run(x, fb);
    }
    for (final a in _al) {
      wl = a.run(wl);
    }
    for (final a in _ar) {
      wr = a.run(wr);
    }
    return (wl, wr);
  }

  void clear() {
    for (final c in [..._cl, ..._cr]) {
      c.clear();
    }
    for (final a in [..._al, ..._ar]) {
      a.clear();
    }
  }
}

class _Comb {
  final Float32List _buf;
  int _i = 0;
  double _low = 0;
  _Comb(int size) : _buf = Float32List(size);

  double run(double x, double feedback) {
    final y = _buf[_i];
    _low = y * 0.6 + _low * 0.4; // damping: the tail darkens
    _buf[_i] = x + _low * feedback;
    if (++_i == _buf.length) _i = 0;
    return y;
  }

  void clear() {
    _buf.fillRange(0, _buf.length, 0);
    _low = 0;
  }
}

class _Allpass {
  final Float32List _buf;
  int _i = 0;
  _Allpass(int size) : _buf = Float32List(size);

  double run(double x) {
    final b = _buf[_i];
    _buf[_i] = x + b * 0.5;
    if (++_i == _buf.length) _i = 0;
    return b - x;
  }

  void clear() => _buf.fillRange(0, _buf.length, 0);
}
