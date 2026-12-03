// The groove generator: one bar at a time, so the drummer can follow the
// chord sheet live. Ported from Session Drummer's groove engine
// (liamhiggins2011/session-drummer, GPL-3.0-or-later; Echoes' lg-sessdrum
// groove.rs: groove_bar, fill_bar, two_hands, the pocket) with Echoes'
// drummer rules on top (lg-players drummer.rs: section energy, phrase-end
// fills, side-stick when soft, the Snare and Time Feel controls).
import 'dart:math' as math;

import 'api.dart';
import 'styles.dart';

/// What can be struck (finer than the panel's [DrumPiece] mutes).
enum Drum {
  kick,
  snare,
  sideStick,
  rimshot,
  brushTap,
  brushSweep,
  clap,
  hatClosed,
  hatPedal,
  hatOpen,
  hatHalf,
  ride,
  rideBell,
  crash,
  crash2,
  tomHigh,
  tomMid,
  tomFloor,
  tambourine,
  shaker,
  cowbell,
  handClap,

  /// A soft tap with the fingers (the cajón's ghost strokes).
  tap,

  /// A cymbal swell (a soft mallet roll rising into the next bar).
  swell,
}

/// The mute button a drum belongs to.
DrumPiece pieceOf(Drum d) => switch (d) {
  Drum.kick => DrumPiece.kick,
  Drum.snare ||
  Drum.sideStick ||
  Drum.rimshot ||
  Drum.brushTap ||
  Drum.brushSweep ||
  Drum.tap ||
  Drum.clap => DrumPiece.snare,
  Drum.hatClosed ||
  Drum.hatPedal ||
  Drum.hatOpen ||
  Drum.hatHalf => DrumPiece.hiHat,
  Drum.ride ||
  Drum.rideBell ||
  Drum.crash ||
  Drum.crash2 ||
  Drum.swell => DrumPiece.cymbals,
  Drum.tomHigh || Drum.tomMid || Drum.tomFloor => DrumPiece.toms,
  Drum.tambourine ||
  Drum.shaker ||
  Drum.cowbell ||
  Drum.handClap => DrumPiece.percussion,
};

/// One hit in a bar: on sixteenth [step], [offset] sixteenths early (−) or
/// late (+), velocity 1–127.
class DrumHit {
  final int step;
  final Drum drum;
  final double vel;
  final double offset;
  const DrumHit(this.step, this.drum, this.vel, [this.offset = 0]);

  double get at => step + offset;

  @override
  String toString() => '$step:${drum.name}:${vel.round()}';
}

/// The bar's metre: 4/4, 3/4 or 6/8 (all in sixteenths).
enum Meter {
  four,
  three,
  sixEight;

  int get steps => this == four ? 16 : 12;

  /// Sixteenths in a felt beat (a quarter, or a dotted quarter in 6/8).
  int get group => this == sixEight ? 6 : 4;

  List<int> get backbeats => switch (this) {
    four => const [4, 12],
    three => const [8],
    sixEight => const [6],
  };

  List<int> get clicks => switch (this) {
    four => const [0, 4, 8, 12],
    three => const [0, 4, 8],
    sixEight => const [0, 2, 4, 6, 8, 10],
  };

  /// From a song's time signature ("3/4", "6/8"; anything else 4/4).
  static Meter of(String sig) {
    final m = RegExp(r'(\d+)\s*/\s*(\d+)').firstMatch(sig);
    if (m == null) return four;
    final n = int.parse(m[1]!), d = int.parse(m[2]!);
    if (n == 3 && d == 4) return three;
    if ((n == 6 || n == 12) && d == 8) return sixEight;
    if (n == 3 && d == 8) return three;
    return four;
  }
}

/// A small, fast random source (Session Drummer's xorshift).
class DrumRng {
  int _s;
  DrumRng(int seed) : _s = (seed * 0x9E3779B1 ^ 0x2545F491) & 0x7fffffff {
    if (_s == 0) _s = 0x1234567;
    next();
  }

  int next() {
    var x = _s;
    x ^= (x << 13) & 0x7fffffff;
    x ^= x >> 17;
    x ^= (x << 5) & 0x7fffffff;
    _s = x & 0x7fffffff;
    if (_s == 0) _s = 0x1234567;
    return _s;
  }

  /// 0..1
  double f() => next() / 0x7fffffff;
  bool chance(double p) => f() < p;

  /// −1..1
  double pm() => f() * 2 - 1;
}

/// How loud (+) or quiet (−) a section plays (Echoes' section energy).
double sectionEnergy(DrumSection s) => switch (s) {
  DrumSection.intro => -0.15,
  DrumSection.verse => -0.05,
  DrumSection.preChorus => 0.04,
  DrumSection.chorus => 0.1,
  DrumSection.bridge => 0.02,
  DrumSection.instrumental => 0.05,
  DrumSection.breakdown => -0.25,
  DrumSection.outro => 0,
};

double _sectionComplexity(DrumSection s) => switch (s) {
  DrumSection.intro || DrumSection.breakdown => -0.25,
  DrumSection.chorus => 0.08,
  DrumSection.preChorus => 0.04,
  DrumSection.instrumental => 0.05,
  _ => 0,
};

/// The settings as played in a section.
class Perf {
  final double complexity, loudness, fills, swing, ghost;
  const Perf(this.complexity, this.loudness, this.fills, this.swing, this.ghost);

  factory Perf.of(DrumSettings s, DrumSection section) => Perf(
    (s.complexity + _sectionComplexity(section)).clamp(0.0, 1.0),
    (s.loudness + sectionEnergy(section)).clamp(0.0, 1.0),
    s.fills.clamp(0.0, 1.0),
    s.swing.clamp(0.0, 1.0),
    s.ghostNotes.clamp(0.0, 1.0),
  );
}

/// Everything one bar needs.
class BarSpec {
  final StyleDef style;
  final DrumSettings settings;
  final DrumSection section;
  final Meter meter;
  final double bpm;

  /// The bar within its section (0: the section's first).
  final int bar;
  final int seed;

  /// Where a fill takes over (sixteenths; [Meter.steps]: no fill).
  final int fillFrom;

  /// How much louder (+) or quieter (−) the next section is.
  final double trend;

  /// A crash on the downbeat (a new section, or landing a fill).
  final bool crash;
  final bool countIn;

  /// Winding down: 0 no, 1 simpler and softer, 2 nearly gone.
  final int windDown;

  /// The song's first verse (worship styles come in gently through it,
  /// as a live band does: swells and floor tom, the cross-stick later).
  final bool firstVerse;

  const BarSpec({
    required this.style,
    required this.settings,
    required this.section,
    this.meter = Meter.four,
    this.bpm = 90,
    this.bar = 0,
    this.seed = 1,
    int? fillFrom,
    this.trend = 0,
    this.crash = false,
    this.countIn = false,
    this.windDown = 0,
    this.firstVerse = false,
  }) : fillFrom = fillFrom ?? (meter == Meter.four ? 16 : 12);

  bool get hasFill => fillFrom < meter.steps;
}

/// Where a fill starts for a [fills] amount: one beat when few, up to the
/// whole bar when many; into a much bigger section at least two beats.
int fillStart(Meter meter, double fills, {double trend = 0}) {
  final n = meter.steps, g = meter.group;
  if (fills <= 0.04) return n;
  var from = fills < 0.4
      ? n - g
      : fills < 0.7
      ? n - 2 * g
      : fills < 0.88
      ? n - 3 * g
      : 0;
  if (trend > 0.25 && from > n - 2 * g) from = n - 2 * g;
  return math.max(0, from);
}

/// The Fills slider as the pad's complexity shapes it: simple playing
/// all but drops fills, complex playing fills more and longer.
double effectiveFills(double fills, double complexity) =>
    (fills * (0.15 + 1.5 * complexity.clamp(0.0, 1.0))).clamp(0.0, 1.0);

/// Bars between fills at phrase ends (Echoes: 4 when simple, 8 when
/// complex at the default amount, 2 when fills are high).
int phraseLength(double fills, double complexity) => fills > 0.8
    ? 2
    : fills + (1 - complexity) * 0.25 > 0.55
    ? 4
    : 8;

/// A ghost note's velocity: always soft (under the snare's middle layer),
/// a touch softer when the groove is soft, a touch firmer with the slider.
double ghostVel(Perf perf) =>
    (26 + 12 * perf.ghost) * (0.8 + 0.2 * loudCurve(perf.loudness)).clamp(0.0, 1.0);

/// Whether a ghost note plays at this place: a fixed roll per spot (so the
/// slider never re-rolls the rest of the groove), more spots as it rises.
bool ghostAt(BarSpec spec, int step, double chance) =>
    chance > 0 &&
    _hashPm(spec.seed ^ 0x6705, spec.bar * 64 + step) * 0.5 + 0.5 < chance;

/// Loudness → velocity scale: soft stays soft, a calm middle, loud
/// opens up at the top (the Groove pad's soft ↔ loud).
double loudCurve(double loud) =>
    0.42 + 0.6 * math.pow(loud.clamp(0.0, 1.0), 1.35).toDouble();

int _vary(double c) => (c * 4).round().clamp(0, 4);

String _ch(String pat, int i) => pat[i % pat.length];

double _baseVel(String c) => switch (c) {
  'X' => 116,
  'x' || 'o' => 92,
  'H' => 112,
  'h' => 86,
  'g' => 44,
  _ => 0,
};

String _feel(String pat, DrumTimeFeel feel, int bar, int step) {
  final n = pat.length;
  return switch (feel) {
    DrumTimeFeel.normal => _ch(pat, step),
    DrumTimeFeel.double => _ch(pat, step * 2),
    DrumTimeFeel.half =>
      step.isOdd ? '.' : _ch(pat, (step + n * (bar % 2)) ~/ 2),
  };
}

/// The bar's kick, snare and hat patterns in its metre (3/4 and 6/8
/// adapted from the 4/4 ones, as Session Drummer does).
(String, String, String) _patterns(StyleDef st, Meter m, int ki, int kv, int hi) {
  switch (m) {
    case Meter.four:
      return (st.kicks[kv], st.snares[ki], st.hats[hi]);
    case Meter.three:
      final k4 = st.kicks[kv], s4 = st.snares[ki];
      final k = k4.substring(0, 8).split('')..addAll(['.', '.', '.', '.']);
      if (ki >= 3 && k4[10] != '.') k[10] = 'x';
      final sn = List.filled(12, '.');
      for (var i = 0; i < 12; i++) {
        if (s4[i] == 'g' && i != 4 && i != 8) sn[i] = 'g';
      }
      sn[8] = 'X';
      final waltz = st.brush || st.ride || st.style.id == 'songwriter';
      if (waltz) {
        sn[4] = 'x';
        k[4] = '.';
      } else if (s4[4] == 'X' && ki >= 2) {
        sn[4] = 'g';
      }
      return (k.join(), sn.join(), st.hats[hi].substring(0, 12));
    case Meter.sixEight:
      const ks = [
        'x...........',
        'x.........x.',
        'x...x.......',
        'x...x.....x.',
        'x.x.x.....x.',
      ];
      const ss = [
        '......X.....',
        '......X.....',
        '......X...g.',
        '..g...X...g.',
        '..g...X.g.g.',
      ];
      const hs = [
        'X.x.x.X.x.x.',
        'X.x.x.X.x.x.',
        'X.x.x.X.x.o.',
        'X.xxx.X.xxx.',
        'XxxxxxXxxxxo',
      ];
      return (ks[kv], ss[ki], hs[hi]);
  }
}

class _Bar {
  final List<DrumHit> out = [];
  void hit(int step, Drum d, double vel, [double off = 0]) {
    if (vel > 0) out.add(DrumHit(step, d, vel, off));
  }
}

/// One bar of drumming.
List<DrumHit> generateBar(BarSpec spec) {
  final s = spec.settings, m = spec.meter;
  final rng = DrumRng(spec.seed ^ (spec.bar << 11) ^ (spec.section.index << 7));
  final b = _Bar();
  var perf = Perf.of(s, spec.section);
  if (spec.windDown > 0) {
    perf = Perf(
      math.min(perf.complexity, 0.2),
      perf.loudness * (spec.windDown == 1 ? 0.72 : 0.5),
      0,
      perf.swing,
      0,
    );
  }
  // The pad's complexity also sets how many ghost notes there are.
  perf = Perf(
    perf.complexity,
    perf.loudness,
    perf.fills,
    perf.swing,
    (perf.ghost * (0.1 + 1.6 * perf.complexity)).clamp(0.0, 1.0),
  );
  final loudScale = loudCurve(perf.loudness);
  if (spec.countIn) {
    for (final c in m.clicks) {
      b.hit(c, Drum.sideStick, c % m.group == 0 ? 100 : 80);
    }
  } else if (spec.windDown >= 2) {
    _windingDown(spec, perf, b);
  } else {
    if (spec.style.worship) {
      _worship(spec, perf, rng, b);
    } else {
      _groove(spec, perf, rng, b);
    }
    if (spec.hasFill && spec.windDown == 0) {
      _fill(spec, perf, rng, b);
    }
    if (spec.crash && spec.windDown == 0) {
      if (!spec.style.cajon) b.hit(0, Drum.crash, 92 * loudScale);
      b.hit(0, Drum.kick, 106 * loudScale);
    }
  }
  var hits = b.out;
  if (!spec.countIn && spec.windDown < 2) _dynamics(spec, perf, hits);
  _twoHands(hits);
  hits = _dedupe(hits);
  hits = _shape(spec, perf, hits);
  return [
    for (final h in hits)
      if (!s.muted.contains(pieceOf(h.drum))) h,
  ]..sort((a, b) => a.at.compareTo(b.at));
}

/// The backbeat's drum, from the Snare control (Automatic: side-stick when
/// played soft, as Logic's drummer does).
Drum _backbeat(BarSpec spec, Perf perf) {
  final st = spec.style;
  if (st.brush) return Drum.brushTap;
  switch (spec.settings.snare) {
    case DrumSnare.snare:
      return Drum.snare;
    case DrumSnare.sideStick:
      return Drum.sideStick;
    case DrumSnare.rimshot:
      return Drum.rimshot;
    case DrumSnare.automatic:
      if (perf.loudness > 0.86 && st.rimshotLoud) return Drum.rimshot;
      final soft = (perf.loudness < 0.3 && !st.electronic) ||
          (st.softSideStick && perf.loudness < 0.32) ||
          (st.softSideStick &&
              spec.section == DrumSection.intro &&
              perf.loudness < 0.45) ||
          (st.worship &&
              spec.section == DrumSection.verse &&
              perf.loudness < 0.55) ||
          (st.stickIn.contains(spec.section) && perf.loudness < 0.8);
      if (soft && !st.clapSnare) return Drum.sideStick;
      return Drum.snare;
  }
}

/// The pad's loudness changes what plays, not only how hard: played soft,
/// the cymbals drop out and the hats keep only the beats (no toms outside
/// fills); played loud, crashes mark the phrase and the hats open up.
void _dynamics(BarSpec spec, Perf perf, List<DrumHit> hits) {
  final st = spec.style, m = spec.meter, loud = perf.loudness;
  final beat = m == Meter.sixEight ? 6 : 4;
  final n = m.steps;
  if (loud < 0.3) {
    // soft and simple: the hats on one and three only, nothing extra
    final hatEvery = perf.complexity < 0.3 ? beat * 2 : beat;
    hits.removeWhere((h) =>
        const {Drum.ride, Drum.rideBell, Drum.crash, Drum.crash2, Drum.hatOpen, Drum.hatHalf}
            .contains(h.drum) ||
        ((h.drum == Drum.hatClosed || h.drum == Drum.tap) && h.step % hatEvery != 0) ||
        (h.drum == Drum.hatPedal && perf.complexity < 0.3) ||
        (h.drum == Drum.kick && perf.complexity < 0.3 && h.step % beat != 0) ||
        (pieceOf(h.drum) == DrumPiece.toms && h.step < spec.fillFrom && !st.tomGrooveIn.contains(spec.section)));
    return;
  }
  if (loud > 0.75 && spec.windDown == 0 && !st.ride && !st.brush && !st.cajon) {
    final big = spec.section == DrumSection.chorus ||
        spec.section == DrumSection.instrumental ||
        (!st.worship && spec.section != DrumSection.intro);
    if (big && spec.bar % 2 == 0 && !hits.any((h) => h.drum == Drum.crash && h.step == 0)) {
      hits.add(DrumHit(0, Drum.crash, (st.worship ? 80 : 90) * loudCurve(loud)));
      if (!hits.any((h) => h.drum == Drum.kick && h.step == 0)) {
        hits.add(DrumHit(0, Drum.kick, 100 * loudCurve(loud)));
      }
    }
    // the hat opens on the last off-beat
    final i = hits.indexWhere((h) => h.drum == Drum.hatClosed && h.step == n - 2);
    if (i >= 0 && spec.fillFrom >= n) {
      hits[i] = DrumHit(n - 2, Drum.hatOpen, hits[i].vel * 1.1, hits[i].offset);
    }
  }
}

/// Session Drummer's groove_bar: kick and snare, time keeping, accent
/// crashes, toms, percussion.
void _groove(BarSpec spec, Perf perf, DrumRng rng, _Bar b) {
  final st = spec.style, s = spec.settings, m = spec.meter;
  final n = m.steps, bb = m.backbeats, bar = spec.bar;
  final cx = perf.complexity, loud = perf.loudness;
  final loudScale = loudCurve(loud);
  final feel = s.timeFeel;
  final fillFrom = spec.fillFrom;
  final winding = spec.windDown > 0;
  final backbeat = _backbeat(spec, perf);
  final soft = backbeat == Drum.sideStick || backbeat == Drum.brushTap;

  // Kick & snare
  final ki = _vary(cx);
  final kv = bar.isOdd && rng.chance(0.4)
      ? (ki < 4 && (ki == 0 || rng.chance(0.5)) ? ki + 1 : ki - 1)
      : ki;
  // hats: busier with complexity (loudness opens them, see _dynamics)
  final hv = _vary(cx);
  final (kick, snare, hatPat) = _patterns(st, m, ki, kv, hv);
  if (!winding &&
      fillFrom == n &&
      bar % 4 == 3 &&
      rng.chance(0.5 * (0.3 + 0.5 * loud))) {
    if (rng.chance(0.5)) {
      b.hit(n - 1, Drum.kick, 92 * loudScale);
    } else if (!soft) {
      b.hit(n - 2, Drum.snare, 70 * loudScale);
      b.hit(n - 1, Drum.snare, 84 * loudScale);
    }
  }
  // Kick on every beat: worship choruses that drive, and "pulse" builds.
  final pulse = !winding &&
      ((st.worship &&
              spec.section == DrumSection.chorus &&
              loud > 0.6 &&
              m == Meter.four) ||
          (st.pulseIn.contains(spec.section) && loud > 0.35));
  // A tom groove keeps time on the toms: no backbeat under it.
  final tomGroove = !winding &&
      st.tomGrooveIn.contains(spec.section) &&
      !s.muted.contains(DrumPiece.toms);
  final beatSteps = m == Meter.sixEight ? 6 : 4;
  for (var i = 0; i < n; i++) {
    var k = _feel(kick, feel, bar, i);
    if (pulse && i % beatSteps == 0) k = 'x';
    var sn = st.trap || st.halfTime || feel == DrumTimeFeel.half
        ? (i == n ~/ 2 ? 'X' : (_ch(snare, i) == 'g' ? 'g' : '.'))
        : _feel(snare, feel, bar, i);
    if (tomGroove && sn != '.') sn = '.';
    if (i >= fillFrom && i != fillFrom) {
      if (k != '.' && i % 4 == 0) b.hit(i, Drum.kick, 90 * loudScale);
      continue;
    }
    if (k != '.') {
      b.hit(i, Drum.kick, math.max(_baseVel(k), 96) * loudScale);
    } else if (!winding &&
        i % 4 != 0 &&
        sn == '.' &&
        rng.chance(cx * cx * 0.18)) {
      b.hit(i, Drum.kick, 70 * loudScale);
    }
    switch (sn) {
      case 'X' || 'x':
        final v = _baseVel(sn) * loudScale;
        if (st.clapSnare) {
          b.hit(i, Drum.clap, v);
          if (loud > 0.55 || st.trap) b.hit(i, Drum.snare, v * 0.7);
        } else {
          b.hit(i, backbeat, soft ? v * 0.9 : v);
        }
      case 'g':
        if (!soft && ghostAt(spec, i, (0.35 + perf.ghost * 0.65) * (perf.ghost > 0 ? 1 : 0))) {
          b.hit(i, Drum.snare, ghostVel(perf));
        }
      default:
        final w = m != Meter.four
            ? (bb.any((x) => i + 1 == x || i == x + 2)
                  ? 0.9
                  : i.isOdd
                  ? 0.4
                  : 0.15)
            : switch (i) {
                3 || 11 => 1.0,
                7 || 15 => 0.8,
                9 => 0.6,
                6 || 14 => 0.45,
                5 || 13 => 0.25,
                _ => 0.1,
              };
        // (only between the main notes: never where the kick plays, never
        // next to the backbeat's own stroke)
        if (!soft &&
            !st.clapSnare &&
            k == '.' &&
            ghostAt(spec, i, perf.ghost * st.ghosts * cx * 0.4 * w)) {
          b.hit(i, Drum.snare, ghostVel(perf) * 0.95);
        }
    }
  }

  // Brushes: the sweep keeps circling (a long swell every two beats, each
  // fading in over the last), taps between when busy.
  if (st.brush && cx >= 0.5) {
    // busier brushes: taps on the off-beats
    for (var i = 2; i < math.min(fillFrom, n); i += 4) {
      b.hit(i, Drum.brushTap, (34 + 20 * cx) * loudScale);
    }
  }
  if (st.brush) {
    for (var i = 0; i < math.min(fillFrom, n); i += m.group == 6 ? 6 : 8) {
      b.hit(i, Drum.brushSweep, (62 + 14 * loud) * (i == 0 ? 1.05 : 1));
    }
  }

  // Time keeping: hats, or the ride.
  final stop = math.min(fillFrom, n);
  final useRide = st.ride ||
      (st.rideIn.contains(spec.section) && !tomGroove) ||
      ((spec.section == DrumSection.chorus ||
              spec.section == DrumSection.bridge ||
              spec.section == DrumSection.instrumental) &&
          st.rideInChorus * loud > 0.32 &&
          !winding);
  if (tomGroove) {
    // the toms carry the time (X floor-tom accent, x floor, m mid, h high),
    // the hat's foot on the backbeats
    final pat = st.tomPatterns[_vary(cx)];
    for (var i = 0; i < stop; i++) {
      final c = _ch(pat, i);
      final drum = switch (c) {
        'X' || 'x' => Drum.tomFloor,
        'm' => Drum.tomMid,
        'h' => Drum.tomHigh,
        _ => null,
      };
      if (drum != null) {
        b.hit(i, drum, (c == 'X' ? 92 : 72) * loudScale * (i % beatSteps == 0 ? 1 : 0.85));
      }
    }
    for (final i in bb) {
      if (i < stop) b.hit(i, Drum.hatPedal, 50 + 12 * loud);
    }
  } else if (!useRide) {
    final bark = bar.isOdd && !winding && rng.chance(0.35);
    var wasOpen = false;
    final hatOpen = (0.35 + math.max(0, loud - 0.6) * 0.8).clamp(0.0, 1.0);
    for (var i = 0; i < stop; i++) {
      final c = _feel(
        hatPat,
        feel == DrumTimeFeel.half ? DrumTimeFeel.normal : feel,
        bar,
        i,
      );
      var v = _baseVel(c) * loudScale * 0.72 * st.hatLevel;
      if (v <= 0) continue;
      if (st.brush) {
        b.hit(i, Drum.hatPedal, 50 + 14 * loud);
        continue;
      }
      if (st.cajon) {
        // finger taps on the face, a little louder on the beat
        b.hit(i, Drum.tap, v * (i % beatSteps == 0 ? 0.75 : 0.6));
        continue;
      }
      if (bark && i == n - 2 && i.isEven && c != '.') {
        b.hit(i, Drum.hatOpen, v * 1.05);
        wasOpen = true;
        continue;
      }
      if (wasOpen) {
        b.hit(i, Drum.hatPedal, 46 + 14 * loud);
        wasOpen = false;
      }
      if (c == 'H' || c == 'h') {
        b.hit(i, hatOpen < 0.15 ? Drum.hatClosed : Drum.hatHalf, v);
      } else if (c == 'o' && (st.electronic || rng.chance(0.25 + hatOpen * 0.75))) {
        b.hit(i, Drum.hatOpen, v);
        wasOpen = !st.electronic;
      } else {
        if (c != 'g') {
          b.hit(i, Drum.hatClosed, v);
        } else if (ghostAt(spec, i + 32, perf.ghost * 2.5)) {
          // a ghost hat: soft, with the slider
          b.hit(i, Drum.hatClosed, math.min(v * 0.7, 34));
        }
      }
    }
    // Trap: hat rolls (triplets, 32nds) into a beat.
    if (st.trap && !winding && fillFrom == n && rng.chance(0.2 + 0.6 * cx)) {
      final beats = n ~/ 4;
      final k = (rng.f() * beats).floor().clamp(0, beats - 1);
      final start = k * 4 + 2;
      b.out.removeWhere(
        (h) => h.drum == Drum.hatClosed && h.step >= start && h.step < start + 2,
      );
      final triplet = rng.chance(0.5);
      final count = triplet ? 3 : 4;
      for (var j = 0; j < count; j++) {
        // spread over half a beat (two sixteenths)
        final at = j * 2 / count;
        b.hit(
          start + at.floor(),
          Drum.hatClosed,
          (60 + j * 8) * loudScale,
          at - at.floor(),
        );
      }
    }
    if (loud < 0.35 && st.style.group == 'Acoustic' && !st.brush) {
      for (final i in bb) {
        if (i < stop && hatPat.isNotEmpty) b.hit(i, Drum.hatPedal, 52);
      }
    }
  } else {
    // The ride: quarters to the jazz pattern ("ding, ding-a ding").
    // A gentle ride: quarters (eighths only when busy), the beat leaning,
    // the "&" a light touch; the bell now and then, never a layer.
    final eighths = st.ride ? cx >= 0.25 : cx >= 0.6;
    final quiet = spec.section == DrumSection.verse ||
        spec.section == DrumSection.intro;
    for (var i = 0; i < stop; i++) {
      final on = m == Meter.sixEight && !st.ride
          ? (eighths ? i.isEven : i % 6 == 0)
          : st.ride
          ? i % 4 == 0 || (eighths && i % 8 == 6)
          : i % 4 == 0 || (eighths && i % 4 == 2);
      if (!on) continue;
      final down = i % beatSteps == 0;
      final acc = (down ? 82.0 : 52.0) * (quiet ? 0.8 : 1) * (st.ride ? 0.85 : 1);
      if (!st.ride && cx > 0.8 && i == 0 && bar % 4 == 0) {
        b.hit(i, Drum.rideBell, acc * loudScale * 0.8);
      } else {
        b.hit(i, Drum.ride, acc * loudScale);
      }
    }
    for (final i in bb) {
      if (i < stop) b.hit(i, Drum.hatPedal, 55 + 20 * loud);
    }
    if (st.ride && m == Meter.four && !bb.contains(4)) {
      // (jazz: the foot on two and four)
    }
  }

  // Accent crashes in loud sections (a drummer leaning into a chorus).
  final every = winding || loud <= 0.9 ? 0 : 4;
  if (every > 0 &&
      bar % every == 0 &&
      bar > 0 &&
      fillFrom > 0 &&
      !st.ride &&
      !st.cajon) {
    b.hit(0, Drum.crash, (84 + rng.pm() * 6) * loudScale);
    b.hit(0, Drum.kick, 100 * loudScale);
  }

  // Toms: worship builds pulse on the floor tom.
  final useToms =
      !s.muted.contains(DrumPiece.toms) && !winding && !st.cajon;
  if (useToms && st.worship && !tomGroove) {
    if (spec.section == DrumSection.preChorus ||
        spec.section == DrumSection.breakdown ||
        (spec.section == DrumSection.bridge && loud < 0.75)) {
      final eighths = spec.section != DrumSection.breakdown && cx > 0.3;
      for (var i = 0; i < stop; i += eighths ? 2 : 4) {
        b.hit(i, Drum.tomFloor, (i % 4 == 0 ? 86 : 70) * loudScale);
      }
    }
  } else if (useToms && loud > 0.8 && cx > 0.6 && spec.section == DrumSection.chorus) {
    for (final i in [0, n ~/ 2]) {
      if (i < stop) b.hit(i, Drum.tomFloor, 82 * loudScale);
    }
  }

  // Percussion (muted by default; the mute filters it).
  if (!winding) {
    final pv = _vary(cx);
    bool back(int i) => bb.contains(i);
    for (var i = 0; i < n; i++) {
      switch (st.perc) {
        case PercKind.tambourine:
          final on = switch (pv) {
            0 => back(i),
            1 => i % 4 == 0 || back(i),
            2 => i.isEven,
            3 => i.isEven || (i % 4 == 3 && rng.chance(0.5)),
            _ => true,
          };
          if (on) {
            final acc = back(i) ? 100.0 : (i.isEven ? 72.0 : 48.0);
            b.hit(i, Drum.tambourine, acc * loudScale);
          }
        case PercKind.shaker:
          final on = switch (pv) {
            0 => i % 4 == 2,
            1 || 2 => i.isEven,
            _ => true,
          };
          if (on) {
            final acc = i % 4 == 2 ? 90.0 : (i.isEven ? 70.0 : 50.0);
            b.hit(i, Drum.shaker, acc * loudScale);
          }
        case PercKind.clap:
          final on = switch (pv) {
            0 || 1 => back(i),
            2 => back(i) || i == n - 1,
            _ => back(i) || i == n - 1 || i == n ~/ 2 - 1,
          };
          if (on) b.hit(i, Drum.handClap, 95 * loudScale);
        case PercKind.cowbell:
          final on = switch (pv) {
            0 => i % 8 == 0,
            1 => i % 4 == 0,
            _ => i.isEven,
          };
          if (on) b.hit(i, Drum.cowbell, (i % 4 == 0 ? 96 : 70) * loudScale);
      }
    }
  }
}

/// The worship player, by section (how worship drummers shape a song):
/// intros, outros and breakdowns all but empty, cymbal swells and a soft
/// kick; verses sparse, cross-stick or toms, little or no hi-hat; builds
/// on the floor tom getting louder, the kick filling in to quarters; the
/// chorus open but warm (kick, snare, a gentle ride or soft hats); the
/// bridge a long build over eight bars.
void _worship(BarSpec spec, Perf perf, DrumRng rng, _Bar b) {
  final st = spec.style, s = spec.settings, m = spec.meter;
  final n = m.steps, sec = spec.section;
  final six = m == Meter.sixEight;
  final beat = six ? 6 : 4; // a felt beat, in sixteenths
  final cx = perf.complexity, loud = perf.loudness;
  final ls = loudCurve(loud);
  final winding = spec.windDown > 0;
  final stop = math.min(spec.fillFrom, n);
  final back = st.halfTime && !six ? [n ~/ 2] : m.backbeats;
  final toms = !s.muted.contains(DrumPiece.toms) && !winding;
  final snareSoft = _backbeat(spec, perf);
  void kick(int i, double v) {
    if (i < stop || i == 0) b.hit(i, Drum.kick, v * ls);
  }

  // how far into a build (pre-chorus: 4 bars, bridge: 8)
  double ramp(int i) =>
      ((spec.bar + i / n) / (sec == DrumSection.bridge ? 8 : 4)).clamp(0.0, 1.0);
  void hats(double level, {bool eighths = false}) {
    for (var i = 0; i < stop; i += eighths ? 2 : beat) {
      b.hit(i, Drum.hatClosed, (i % beat == 0 ? 62 : 44) * level * st.hatLevel * ls);
    }
  }

  void ride({bool eighths = false, double level = 1}) {
    for (var i = 0; i < stop; i += eighths ? 2 : beat) {
      if (six && eighths && i % beat == 2) continue; // (6/8: "1 . 3 4 . 6")
      b.hit(i, Drum.ride, (i % beat == 0 ? 76 : 46) * level * ls);
    }
  }

  void floorTom(double Function(int i) vel, {bool eighths = true}) {
    if (!toms) return;
    for (var i = 0; i < stop; i += eighths ? 2 : beat) {
      b.hit(i, Drum.tomFloor, vel(i) * (i % beat == 0 ? 1 : 0.82) * ls);
    }
  }

  void backbeat(double v, {Drum? drum}) {
    for (final i in back) {
      if (i < stop) b.hit(i, drum ?? snareSoft, v * ls);
    }
  }

  void timeIn(DrumSection here, {required double level}) {
    if (st.tomGrooveIn.contains(here) && toms) {
      final pat = st.tomPatterns[_vary(cx)];
      for (var i = 0; i < stop; i++) {
        final c = _ch(pat, i);
        final d = switch (c) {
          'X' || 'x' => Drum.tomFloor,
          'm' => Drum.tomMid,
          'h' => Drum.tomHigh,
          _ => null,
        };
        if (d != null) b.hit(i, d, (c == 'X' ? 84 : 62) * level * ls);
      }
      for (final i in m.backbeats) {
        if (i < stop) b.hit(i, Drum.hatPedal, 42);
      }
    } else if (st.rideIn.contains(here)) {
      ride(
        eighths: cx >= (st.rideIn.contains(DrumSection.verse) ? 0.3 : 0.45) &&
            here != DrumSection.verse,
        level: level,
      );
      if (cx >= 0.4) {
        for (final i in back) {
          if (i < stop) b.hit(i, Drum.hatPedal, 42);
        }
      }
    } else if (here != DrumSection.verse || st.verseHats) {
      hats(level, eighths: cx >= (here == DrumSection.verse ? 0.5 : 0.25));
      if (cx >= 0.75 && here != DrumSection.verse) {
        // sixteenth pickups into the next bar
        for (final i in [n - 1, n - 3]) {
          if (i < stop) b.hit(i, Drum.hatClosed, 38 * st.hatLevel * ls);
        }
      }
    }
  }

  switch (sec) {
    case DrumSection.intro || DrumSection.outro || DrumSection.breakdown:
      final every = sec == DrumSection.breakdown ? 4 : 2;
      if (spec.bar % every == 0 && !winding) {
        b.hit(0, Drum.swell, 66 + 18 * loud);
      }
      kick(0, sec == DrumSection.breakdown ? 64 : 74);
      if (sec != DrumSection.breakdown) {
        if (st.tomGrooveIn.contains(DrumSection.intro) && toms) {
          for (var i = beat; i < stop; i += beat) {
            b.hit(i, Drum.tomFloor, 56 * ls);
          }
        } else if (st.rideIn.contains(sec)) {
          ride(level: 0.7);
        }
        if (sec == DrumSection.outro && cx > 0.3) backbeat(60, drum: Drum.sideStick);
      }
    case DrumSection.verse when spec.firstVerse && spec.bar < 2 && !winding:
      // coming in: a swell, the floor tom on the beat, a soft kick
      if (spec.bar == 0) b.hit(0, Drum.swell, 64 + 16 * loud);
      kick(0, 80);
      if (toms) {
        for (var i = 0; i < stop; i += beat) {
          b.hit(i, Drum.tomFloor, (i == 0 ? 60 : 48) * ls);
        }
      }
    case DrumSection.verse:
      kick(0, 92);
      if (cx >= 0.35) kick(8, 76);
      if (cx >= 0.65) kick(10, 68);
      if (cx >= 0.85) kick(six ? 4 : 3, 62);
      if (!st.tomGrooveIn.contains(DrumSection.verse)) {
        if (cx < 0.2) {
          // the sparsest verse: one stroke a bar
          final i = back.last;
          if (i < stop) b.hit(i, snareSoft, 78 * ls);
        } else {
          backbeat(78);
        }
        if (cx >= 0.6) {
          // soft taps between (cross-stick ghosts, with the slider)
          for (final i in six ? [10] : [7, 15]) {
            if (i < stop && ghostAt(spec, i, perf.ghost * 2)) {
              b.hit(i, Drum.sideStick, ghostVel(perf));
            }
          }
        }
      }
      timeIn(DrumSection.verse, level: 0.85);
      if (cx >= 0.75 && !st.verseHats && !st.rideIn.contains(DrumSection.verse)) {
        hats(0.55); // a light quarter-note hat once it gets busy
      }
    case DrumSection.preChorus:
      final pulse = st.pulseIn.contains(sec) || ramp(0) >= 0.5;
      for (var i = 0; i < n; i += beat) {
        if (i == 0 || pulse || i == n ~/ 2) kick(i, i == 0 ? 92 : 80);
      }
      floorTom((i) => 50 + 46 * ramp(i), eighths: cx >= 0.3);
      if (cx >= 0.75 && toms) {
        // sixteenths on the last beat
        for (var i = n - beat + 1; i < stop; i += 2) {
          b.hit(i, Drum.tomFloor, (60 + 30 * ramp(i)) * ls);
        }
      }
      backbeat(st.halfTime ? 84 : 74 + 16 * ramp(0),
          drum: st.stickIn.contains(sec) ? Drum.sideStick : Drum.snare);
      if (!toms) hats(0.8, eighths: true);
    case DrumSection.chorus || DrumSection.instrumental:
      kick(0, 100);
      final pulse = st.pulseIn.contains(DrumSection.chorus) && cx >= 0.3;
      if (pulse) {
        for (var i = beat; i < n; i += beat) {
          kick(i, 84);
        }
      } else {
        if (!six) kick(st.halfTime ? 10 : 8, 90);
        if (cx >= 0.4) kick(six ? 10 : 7, 74);
        if (cx >= 0.7) kick(six ? 4 : 14, 70);
        if (cx >= 0.85) kick(six ? 2 : 3, 66);
      }
      if (cx < 0.25 && !pulse) {
        // simple: one and three only
        b.out.removeWhere((h) => h.drum == Drum.kick && h.step % beat != 0);
      }
      backbeat(100, drum: Drum.snare);
      if (cx >= 0.7) {
        // ghost strokes before the backbeats
        for (final i in six ? [4, 10] : [3, 11, 15]) {
          if (i < stop && ghostAt(spec, i, perf.ghost * 2)) {
            b.hit(i, Drum.snare, ghostVel(perf));
          }
        }
      }
      timeIn(DrumSection.chorus, level: 1);
      if (st.chorusToms && toms) {
        for (var i = 0; i < stop; i += beat * 2) {
          b.hit(i, Drum.tomFloor, 70 * ls);
        }
      }
      if (st.tomGrooveIn.isNotEmpty && toms) {
        // the big tom chorus: floor tom with the kick
        for (var i = 0; i < stop; i += beat) {
          b.hit(i, Drum.tomFloor, 74 * ls);
        }
      }
      if (spec.bar % 4 == 0 && spec.bar > 0 && !winding) {
        b.hit(0, Drum.crash, 76 * ls);
      }
    case DrumSection.bridge:
      // a long build: toms alone, then the kick on every beat and the
      // backbeat, then the chorus feel with toms driving
      final r = ramp(0);
      kick(0, 90);
      if (r >= 0.25) {
        for (var i = beat; i < n; i += beat) {
          kick(i, 70 + 20 * r);
        }
      }
      floorTom((i) => 46 + 50 * ramp(i), eighths: r >= 0.25);
      if (r >= 0.25) backbeat(70 + 30 * r, drum: r >= 0.5 ? Drum.snare : Drum.sideStick);
      if (r >= 0.75) timeIn(DrumSection.chorus, level: 0.9);
      if (spec.bar == 0 && !winding) b.hit(0, Drum.swell, 70);
  }
}

/// The last bar of a wind-down: kick on one (and three), soft time on the
/// beats, everything else gone.
void _windingDown(BarSpec spec, Perf perf, _Bar b) {
  final st = spec.style, m = spec.meter, n = m.steps;
  final v = loudCurve(perf.loudness);
  b.hit(0, Drum.kick, 84 * v);
  if (m == Meter.four) b.hit(n ~/ 2, Drum.kick, 64 * v);
  for (var i = 0; i < n; i += m.group == 6 ? 6 : 4) {
    final fade = 1 - 0.5 * i / n;
    if (st.ride) {
      b.hit(i, Drum.ride, 70 * v * fade);
    } else if (st.brush) {
      b.hit(i, Drum.brushSweep, 54 * v * fade);
    } else {
      b.hit(i, Drum.hatClosed, 68 * v * fade);
    }
  }
}

const _cells = [
  [true, false, false, false],
  [true, false, true, false],
  [true, false, false, true],
  [true, false, true, true],
  [true, true, false, true],
  [true, true, true, true],
];
const _cells6 = [
  [true, false, false, false, false, false],
  [true, false, true, false, true, false],
  [true, false, false, false, true, false],
  [true, false, true, false, true, true],
  [true, true, true, false, true, false],
  [true, true, true, true, true, true],
];

/// Session Drummer's fill_bar: one rhythm cell per beat travelling down the
/// kit, building into a bigger section and easing into a quieter one.
void _fill(BarSpec spec, Perf perf, DrumRng rng, _Bar b) {
  final st = spec.style, m = spec.meter, s = spec.settings;
  final n = m.steps, g = m.group, from = spec.fillFrom;
  final cx = perf.complexity, loud = perf.loudness;
  final loudScale = 0.06 + loudCurve(loud);
  final useToms = st.cajon ||
      (!s.muted.contains(DrumPiece.toms) &&
          rng.chance(st.toms * math.pow(math.max(0, 1.25 - cx), 2) + 0.15));
  final trend = spec.trend;
  final build = trend > 0.15, release = trend < -0.15;
  final beats = math.max(1, ((n - from) / g).ceil());
  final snare = st.brush ? Drum.brushTap : Drum.snare;
  final kit = st.cajon
      ? [Drum.tap, Drum.snare, Drum.sideStick, Drum.kick]
      : [snare, Drum.tomHigh, Drum.tomMid, Drum.tomFloor];
  final startAt = !useToms ? 0 : (rng.chance(0.3) ? 1 : 0);
  Drum drumAt(double pos) => !useToms
      ? snare
      : kit[math.min(3, startAt + (pos * (4 - startAt)).floor())];
  var busy = (0.25 + 0.55 * cx + 0.3 * st.fillBusy).clamp(0.0, 1.0);
  if (build) busy = math.min(1, busy + 0.25);
  if (release) busy *= 0.6;
  final leaveSpace = !build && rng.chance(0.25 + 0.2 * (1 - cx));
  for (var bi = 0; bi < beats; bi++) {
    final beatStart = from - from % g + bi * g;
    var pick = (busy * 5 + rng.pm() * 1.4).round().clamp(0, 5);
    if (bi + 1 == beats) pick = math.max(pick, build ? 3 : 1);
    final cell = g == 6 ? _cells6[pick] : _cells[pick];
    for (var j = 0; j < cell.length; j++) {
      final i = beatStart + j;
      if (!(cell[j] || i == from) || i < from || i >= n) continue;
      if (leaveSpace && i == n - 1 && beats > 1) continue;
      final pos = (i - from) / math.max(1, n - from);
      final accent = j == 0 ? 1.0 : 0.84;
      final shape = build
          ? 62 + 58 * pos
          : release
          ? 98 - 22 * pos
          : 78 + 36 * pos;
      final v = shape * accent * loudScale;
      final d = drumAt(pos);
      if (j == 0 && rng.chance(0.12 + 0.35 * cx * st.fillBusy) && !st.brush) {
        // a flam: a soft grace stroke just before (about 28 ms)
        b.hit(i, d, v * 0.32, -0.23 * spec.bpm / 116);
      }
      b.hit(i, d, v);
      if (j == 0 || (build && pos > 0.5 && j.isEven)) {
        b.hit(i, Drum.kick, (82 + 20 * pos) * loudScale);
      }
    }
  }
  if (from > 0 && from % g == 0 && !st.ride) b.hit(from, Drum.hatPedal, 50);
}

int? _hand(Drum d) => switch (d) {
  Drum.crash || Drum.crash2 || Drum.swell => 0,
  Drum.snare ||
  Drum.sideStick ||
  Drum.rimshot ||
  Drum.brushTap ||
  Drum.brushSweep ||
  Drum.tap => 1,
  Drum.tomHigh || Drum.tomMid || Drum.tomFloor => 2,
  Drum.ride || Drum.rideBell => 3,
  Drum.hatClosed || Drum.hatOpen || Drum.hatHalf => 4,
  _ => null,
};

/// Two hands: at most two drums or cymbals at once (crash first, then
/// snare, toms, ride, hats); a crash takes the time-keeping hand.
void _twoHands(List<DrumHit> hits) {
  final steps = {for (final h in hits) h.step};
  for (final st in steps) {
    if (hits.any((h) => h.step == st && h.drum == Drum.crash)) {
      hits.removeWhere(
        (h) =>
            h.step == st &&
            const {
              Drum.hatClosed,
              Drum.hatOpen,
              Drum.hatHalf,
              Drum.ride,
              Drum.rideBell,
            }.contains(h.drum),
      );
    }
    // (a ghost note gives way to everything else)
    int? rank(DrumHit h) {
      final r = _hand(h.drum);
      return r == 1 && h.vel < 46 ? 5 : r;
    }

    final ranks = <int>{
      for (final h in hits)
        if (h.step == st && h.offset >= 0 && rank(h) != null) rank(h)!,
    }.toList()..sort();
    if (ranks.length > 2) {
      final keep = ranks.take(2).toSet();
      hits.removeWhere((h) {
        final r = rank(h);
        return h.step == st && r != null && !keep.contains(r);
      });
    }
  }
}

/// The same drum twice on a sixteenth plays once, the loudest (grace
/// notes kept).
List<DrumHit> _dedupe(List<DrumHit> hits) {
  final best = <String, DrumHit>{};
  for (final h in hits) {
    final k = '${h.step}|${h.drum.index}|${h.offset < 0}|${h.offset.toStringAsFixed(3)}';
    final have = best[k];
    if (have == null || h.vel > have.vel) best[k] = h;
  }
  return best.values.toList();
}

double _hashPm(int seed, int i) {
  var x = (seed ^ (i * 0x9E3779B1)) & 0xffffffff;
  x = ((x ^ (x >> 16)) * 0x45d9f3b) & 0xffffffff;
  x = ((x ^ (x >> 16)) * 0x45d9f3b) & 0xffffffff;
  x ^= x >> 16;
  return (x & 0xffffff) / 0x800000 - 1;
}

double _smooth(int seed, double pos, double period) {
  final x = pos / period;
  final i = x.floor();
  var f = x - i;
  f = f * f * (3 - 2 * f);
  final a = _hashPm(seed, i), c = _hashPm(seed, i + 1);
  return a + (c - a) * f;
}

/// Timing and touch: swing, the style's pocket, a drummer's slow drift,
/// accent shapes; then velocities into 1..127.
List<DrumHit> _shape(BarSpec spec, Perf perf, List<DrumHit> hits) {
  final st = spec.style, m = spec.meter;
  final who = st.style.id.codeUnits.fold(0x811c9dc5, (h, c) => ((h ^ c) * 0x01000193) & 0xffffffff);
  const humanize = 0.35;
  final barStep = spec.bar * m.steps;
  final out = <DrumHit>[];
  for (final h in hits) {
    // (each hit's own small variation: adding or removing a note, a ghost
    // say, never moves the others)
    final rng = DrumRng(
      spec.seed * 31 + spec.bar * 977 + h.step * 131 + h.drum.index * 17 +
          (h.offset < 0 ? 7 : 0),
    );
    final i = h.step;
    var t = h.offset;
    final swung = m != Meter.sixEight &&
        (st.swing16 ? i.isOdd : i % 4 == 2) &&
        h.offset == 0;
    if (swung) t += perf.swing * (st.swing16 ? 1 / 3 : 2 / 3);
    final hand = _hand(h.drum);
    // the pocket: hats a touch ahead, the backbeat a touch behind
    t += switch (h.drum) {
      Drum.snare || Drum.clap || Drum.sideStick || Drum.brushTap
          when i % 4 == 0 =>
        (5 + st.pocket * 120) / 120 * humanize,
      Drum.hatClosed || Drum.hatOpen || Drum.hatHalf || Drum.ride =>
        -2.5 / 120 * humanize,
      Drum.kick => 1 / 120 * humanize,
      _ => 0,
    };
    final gpos = (barStep + i).toDouble();
    if (hand != null) t += _hashPm(who, i % 4 + 10 * hand) * 3 / 120 * humanize;
    t += (_smooth(who, gpos, 6) * 0.6 + _smooth(who ^ 0xA5, gpos, 40)) *
        16 / 120 * humanize;
    t += (rng.pm() + rng.pm()) * 0.5 * humanize * 5 / 120;
    var v = h.vel;
    if (const {Drum.hatClosed, Drum.hatOpen, Drum.hatHalf, Drum.ride}.contains(h.drum)) {
      v *= 1 + 0.05 * _hashPm(who ^ 7, i % 4);
      if (i % 4 != 0 && i.isEven) {
        v *= 0.84;
      } else if (i.isOdd) {
        v *= 0.7;
      }
    }
    if (h.drum == Drum.kick && i % m.group != 0) v *= i.isEven ? 0.92 : 0.84;
    if (i == 0 && spec.bar % 4 == 0) v *= 1.06;
    if (spec.hasFill && i >= m.steps ~/ 2) {
      final k = (i - m.steps / 2) / (m.steps / 2);
      v *= 1 + (0.04 + 0.25 * spec.trend.clamp(-0.6, 0.6)) * k;
    }
    v = 70 + (v - 70) * 1.0 + (rng.pm() + rng.pm()) * 0.5 * humanize * 7;
    // (nothing before the bar's start: the bar is planned as it begins)
    if (i == 0 && t < 0 && h.offset >= 0) t = 0;
    out.add(DrumHit(i, h.drum, v.clamp(1.0, 127.0), t));
  }
  return out;
}
