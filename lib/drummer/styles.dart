// The drummer's styles and kits. The patterns come from Session Drummer's
// drummers (liamhiggins2011/session-drummer, GPL-3.0-or-later, as ported in
// Echoes' lg-sessdrum), the style leanings from Echoes' own drummer
// (lg-players character.rs); Modern Worship, Brushes, Trap and Electronic
// Pop are written here in the same pattern language.
//
// Pattern letters (one per sixteenth of a 4/4 bar): X accent, x normal,
// g ghost, o open hat, H/h half-open hat, . rest. Each style has five
// variations of each, simple to busy, picked from the Groove pad.
import 'api.dart';

/// What the percussion piece plays.
enum PercKind { tambourine, shaker, clap, cowbell }

/// A style's playing: patterns and habits.
class StyleDef {
  final DrumStyle style;

  /// The tempo it was written for.
  final double tempo;

  /// Default swing (0..1) and whether sixteenths (not eighths) swing.
  final double swing;
  final bool swing16;
  final List<String> kicks, snares, hats;
  final PercKind perc;

  /// The ride, not the hats, keeps time (jazz).
  final bool ride;

  /// The ride in loud choruses and bridges (0 never .. 1 always).
  final double rideInChorus;

  /// A clap plays the backbeat (electronic).
  final bool clapSnare;

  /// Side-stick when played soft.
  final bool softSideStick;

  /// How busy fills are (0..1) and how far they go round the toms.
  final double fillBusy, toms;

  /// Ghost-note habit (scales the Ghosts slider).
  final double ghosts;

  /// Brushes: a sweep on the snare keeps time.
  final bool brush;

  /// Trap: half-time backbeat, hi-hat rolls.
  final bool trap;

  /// Modern worship: floor-tom pulses in builds, driving choruses.
  final bool worship;

  /// The timing pocket: + behind the beat, − ahead (in sixteenths).
  final double pocket;

  const StyleDef(
    this.style, {
    required this.tempo,
    this.swing = 0,
    this.swing16 = true,
    required this.kicks,
    required this.snares,
    required this.hats,
    this.perc = PercKind.tambourine,
    this.ride = false,
    this.rideInChorus = 0.3,
    this.clapSnare = false,
    this.softSideStick = false,
    this.fillBusy = 0.5,
    this.toms = 0.6,
    this.ghosts = 1,
    this.brush = false,
    this.trap = false,
    this.worship = false,
    this.pocket = 0,
  });

  bool get electronic => style.group == 'Electronic';
}

const drumKits = [
  DrumKit('socal', 'SoCal', 'Acoustic'),
  DrumKit('bluebird', 'Bluebird', 'Acoustic'),
  DrumKit('speakeasy', 'Speakeasy', 'Acoustic'),
  DrumKit('808', '808', 'Electronic'),
  DrumKit('after-party', 'After Party', 'Electronic'),
];

const styleDefs = [
  // Echoes' Pop Rock (Kyle, SoCal), on Session Drummer's rock patterns.
  StyleDef(
    DrumStyle('pop-rock', 'Pop Rock', 'Acoustic', 'socal'),
    tempo: 110,
    kicks: [
      'x.......x.......',
      'x.......x.x.....',
      'x......xx.x.....',
      'x..x....x.x.....',
      'x..x..x.x.x...x.',
    ],
    snares: [
      '....X.......X...',
      '....X.......X...',
      '....X.......X..g',
      '....X..g....X...',
      '....X..g.g..X.g.',
    ],
    hats: [
      'X...x...X...x...',
      'X.x.X.x.X.x.X.x.',
      'X.x.X.x.X.x.X.o.',
      'XxxxXxxxXxxxXxxx',
      'XxxoXxxxXxxoXxox',
    ],
    rideInChorus: 0.35,
    fillBusy: 0.55,
    toms: 0.55,
  ),
  // Session Drummer's Acoustic Ballad (Ruth).
  StyleDef(
    DrumStyle('songwriter', 'Songwriter', 'Acoustic', 'bluebird'),
    tempo: 76,
    swing: 0.12,
    kicks: [
      'x.......x.......',
      'x.......x.....x.',
      'x......x..x.....',
      'x.....x...x...x.',
      'x..x..x...x..x..',
    ],
    snares: [
      '....x.......x...',
      '....x.......x...',
      '....x.......x..g',
      '....x..g....x...',
      '.g..x..g.g..x.g.',
    ],
    hats: [
      'x...x...x...x...',
      'x.x.x.x.x.x.x.x.',
      'x.g.x.g.x.g.x.o.',
      'xgggxgggxgggxggg',
      'xggoxgggxggoxggg',
    ],
    perc: PercKind.shaker,
    rideInChorus: 0.5,
    softSideStick: true,
    fillBusy: 0.35,
    toms: 0.45,
  ),
  // Worship pop: eighth hats, side-stick verses, floor-tom builds, driving
  // four-on-the-floor kicks and ride in big choruses.
  StyleDef(
    DrumStyle('modern-worship', 'Modern Worship', 'Acoustic', 'socal'),
    tempo: 72,
    kicks: [
      'x.......x.......',
      'x.......x.x.....',
      'x...x...x...x...',
      'x...x...x...x..x',
      'x..xx...x.x.x...',
    ],
    snares: [
      '....X.......X...',
      '....X.......X...',
      '....X.......X...',
      '....X.......X..g',
      '....X..g....X.g.',
    ],
    hats: [
      'x...x...x...x...',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.o.',
      'xxx.xxx.xxx.xxx.',
      'x.xxx.xxx.xxx.xo',
    ],
    rideInChorus: 0.7,
    softSideStick: true,
    fillBusy: 0.4,
    toms: 0.8,
    ghosts: 0.5,
    worship: true,
  ),
  // Session Drummer's Neo Soul (Dex).
  StyleDef(
    DrumStyle('neo-soul', 'Neo Soul', 'Acoustic', 'bluebird'),
    tempo: 86,
    swing: 0.42,
    kicks: [
      'x.........x.....',
      'x.....x...x.....',
      'x..x......x..x..',
      'x..x..x...x..x..',
      'xx.x..x..xx..x..',
    ],
    snares: [
      '....X.......X...',
      '....X..g....X...',
      '.g..X..g.g..X..g',
      '.g..X.gg.g..X.gg',
      'gg.gXg.ggg.gX.gg',
    ],
    hats: [
      'x.x.x.x.x.x.x.x.',
      'XxXxXxXxXxXxXxXx',
      'XgxgXgxgXgxgXgxo',
      'XgxgXgxgXgxgXgxg',
      'XgxoXgxgXgxoXgxg',
    ],
    perc: PercKind.shaker,
    rideInChorus: 0.2,
    softSideStick: true,
    fillBusy: 0.45,
    toms: 0.4,
    ghosts: 1.4,
    pocket: 0.12,
  ),
  // Echoes' brush drummers (Roots / Pop Brush): the sweep keeps time, taps
  // on two and four, a feathered kick, the hat's foot on the backbeat.
  StyleDef(
    DrumStyle('brushes', 'Brushes', 'Acoustic', 'speakeasy'),
    tempo: 75,
    swing: 0.25,
    swing16: false,
    kicks: [
      'x.......x.......',
      'x.......x.......',
      'x.......x.....x.',
      'x.....x.x.......',
      'x..x....x.....x.',
    ],
    snares: [
      '....x.......x...',
      '....x.......x...',
      '....x.......x..g',
      '....x..g....x...',
      '.g..x..g..g.x...',
    ],
    hats: [
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      'x...x...x...x...',
      'x...x...x...x...',
    ],
    perc: PercKind.shaker,
    softSideStick: false,
    fillBusy: 0.3,
    toms: 0.2,
    ghosts: 0.8,
    brush: true,
    pocket: 0.08,
  ),
  // Session Drummer's Swing Jazz (Ellis).
  StyleDef(
    DrumStyle('swing-jazz', 'Swing Jazz', 'Acoustic', 'speakeasy'),
    tempo: 140,
    swing: 0.65,
    swing16: false,
    kicks: [
      'x...............',
      'x.......x.......',
      'x.........x.....',
      'x..x......x.....',
      'x.....x..x...x..',
    ],
    snares: [
      '................',
      '..........g.....',
      '...g......g..g..',
      '.g....g...g..g..',
      '...gx.g..g.gx..g',
    ],
    hats: [
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      'x...x...x...x...',
      'x...x...x...x...',
    ],
    perc: PercKind.shaker,
    ride: true,
    softSideStick: true,
    fillBusy: 0.5,
    toms: 0.5,
  ),
  // Session Drummer's Boom Bap (Kito).
  StyleDef(
    DrumStyle('hip-hop', 'Hip Hop', 'Electronic', '808'),
    tempo: 90,
    swing: 0.5,
    kicks: [
      'x.........x.....',
      'x.......x.x.....',
      'x..x......x.....',
      'x..x....x.x..x..',
      'xx.x....x.xx.x..',
    ],
    snares: [
      '....X.......X...',
      '....X.......X...',
      '....X.......X..g',
      '....X..g....X...',
      '.g..X..g....X.g.',
    ],
    hats: [
      'x.x.x.x.x.x.x.x.',
      'X.x.X.x.X.x.X.x.',
      'XxXxXxXxXxXxXxXx',
      'XxXxXxXxXxXxXxxx',
      'XxxxXxXxXxxxXxox',
    ],
    perc: PercKind.clap,
    rideInChorus: 0,
    fillBusy: 0.3,
    toms: 0.2,
    ghosts: 0.6,
  ),
  // Echoes' Trap (Dez): half-time clap and snare on three, sixteenth hats
  // with triplet and 32nd rolls, a syncopated kick.
  StyleDef(
    DrumStyle('trap', 'Trap', 'Electronic', '808'),
    tempo: 70,
    kicks: [
      'x.........x.....',
      'x......x..x.....',
      'x.....x...x..x..',
      'x..x..x...x..x..',
      'x..x.xx...x..xx.',
    ],
    snares: [
      '........X.......',
      '........X.......',
      '........X......g',
      '........X..g....',
      '........X..g..g.',
    ],
    hats: [
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.x.',
      'xxxxxxxxxxxxxxxx',
      'xxxxxxxxxxxxxxxx',
      'XxxxXxxxXxxxXxxx',
    ],
    perc: PercKind.clap,
    rideInChorus: 0,
    clapSnare: true,
    fillBusy: 0.25,
    toms: 0.1,
    ghosts: 0.3,
    trap: true,
  ),
  // Synth-pop backbeat (Echoes' Modern 80's / Synthpop) with claps.
  StyleDef(
    DrumStyle('electronic-pop', 'Electronic Pop', 'Electronic', 'after-party'),
    tempo: 118,
    swing: 0.05,
    kicks: [
      'x.......x.......',
      'x.......x.x.....',
      'x...x...x...x...',
      'x..x..x.x.......',
      'x..x..x.x.x...x.',
    ],
    snares: [
      '....X.......X...',
      '....X.......X...',
      '....X.......X...',
      '....X.......X..g',
      '....X..g....X.g.',
    ],
    hats: [
      '..o...o...o...o.',
      'x.x.x.x.x.x.x.x.',
      'x.o.x.o.x.o.x.o.',
      'xxoxxxoxxxoxxxox',
      'xxxxxxoxxxxxxxxo',
    ],
    perc: PercKind.shaker,
    rideInChorus: 0,
    clapSnare: true,
    fillBusy: 0.4,
    toms: 0.4,
    ghosts: 0.2,
  ),
];

StyleDef styleDef(String id) =>
    styleDefs.firstWhere((s) => s.style.id == id, orElse: () => styleDefs.first);

DrumKit kitOf(String id) =>
    drumKits.firstWhere((k) => k.id == id, orElse: () => drumKits.first);
