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

  /// How hard the hats are played (worship styles keep them light).
  final double hatLevel;

  /// Sections where the ride keeps time (any loudness), where the backbeat
  /// is a cross-stick (Snare: Automatic), where the kick plays every beat
  /// (a "pulse"), and where the toms keep time instead of hats and snare.
  final Set<DrumSection> rideIn, stickIn, pulseIn, tomGrooveIn;

  /// The toms' patterns for [tomGrooveIn] (X floor accent, x floor, m mid,
  /// h high), simple to busy.
  final List<String> tomPatterns;

  /// The backbeat on three (half time).
  final bool halfTime;

  /// Plays a song in 4/4 as 6/8 (the song's beat a dotted quarter).
  final bool compound;

  /// Light hats in the verse (worship styles otherwise leave them out).
  final bool verseHats;

  /// Played loud, the backbeat becomes a rimshot.
  final bool rimshotLoud;

  /// The floor tom joins the kick on one and three in the chorus.
  final bool chorusToms;

  /// The Ghosts slider when this style is picked (most play none).
  final double ghostDefault;

  /// A cajón player: bass (the kick), slap (the snare) and finger taps (the
  /// hats' pattern); no cymbals or toms; fills roll between slap and tone.
  final bool cajon;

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
    this.hatLevel = 1,
    this.rideIn = const {},
    this.stickIn = const {},
    this.pulseIn = const {},
    this.tomGrooveIn = const {},
    this.tomPatterns = const [],
    this.halfTime = false,
    this.compound = false,
    this.cajon = false,
    this.verseHats = false,
    this.rimshotLoud = false,
    this.chorusToms = false,
    this.ghostDefault = 0,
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
  DrumKit('cajon', 'Cajón', 'Percussion'),
];

const styleDefs = [
  // Echoes' Pop Rock (Kyle, SoCal), on Session Drummer's rock patterns.
  StyleDef(
    DrumStyle('pop-rock', 'Pop Rock', 'Acoustic', 'socal'),
    tempo: 110,
    ghostDefault: 0.1,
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
    rimshotLoud: true,
  ),
  // Session Drummer's Acoustic Ballad (Ruth).
  StyleDef(
    DrumStyle('songwriter', 'Songwriter', 'Acoustic', 'bluebird'),
    tempo: 76,
    swing: 0.12,
    kicks: [
      'x.........x.....',
      'x.....x...x.....',
      'x.....x...x...x.',
      'x..x..x...x.....',
      'x..x..x...x..x.x',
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
    stickIn: {DrumSection.intro, DrumSection.verse},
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
      'x...x...x...x...',
      'x...x...x...x...',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.o.',
    ],
    rideInChorus: 0.7,
    softSideStick: true,
    fillBusy: 0.35,
    toms: 0.8,
    ghosts: 0.4,
    worship: true,
    hatLevel: 0.65,
    verseHats: true,
    rideIn: {DrumSection.bridge, DrumSection.instrumental},
    pulseIn: {DrumSection.preChorus, DrumSection.chorus},
    stickIn: {DrumSection.intro, DrumSection.verse},
  ),
  // Classic congregational worship: a steady, gentle groove (kick on one
  // and three, a soft backbeat, light eighth hats, the ride softly in the
  // chorus), small fills, nothing driving.
  StyleDef(
    DrumStyle('classic-worship', 'Classic Worship', 'Acoustic', 'bluebird'),
    tempo: 100,
    kicks: [
      'x.......x.......',
      'x.......x.......',
      'x......xx.......',
      'x.......x.x.....',
      'x......xx.x.....',
    ],
    snares: [
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      '....x.......x..g',
    ],
    hats: [
      'x...x...x...x...',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.x.',
      'x.xxx.x.x.xxx.xo',
    ],
    rideInChorus: 0.6,
    softSideStick: true,
    fillBusy: 0.2,
    toms: 0.5,
    ghosts: 0.7,
    hatLevel: 0.65,
    stickIn: {DrumSection.intro},
  ),
  // Slow worship: cross-stick verses on light hats, the chorus opens on the
  // ride (the bell when loud), floor-tom builds, gentle fills.
  StyleDef(
    DrumStyle('worship-ballad', 'Worship Ballad', 'Acoustic', 'bluebird'),
    tempo: 68,
    kicks: [
      'x.......x.......',
      'x.......x.......',
      'x.......x.....x.',
      'x......xx.......',
      'x.....x.x.....x.',
    ],
    snares: [
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      '....x.......x..g',
    ],
    hats: [
      'x...x...x...x...',
      'x...x...x...x...',
      'x...x...x...x...',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.x.',
    ],
    rideInChorus: 0.9,
    fillBusy: 0.2,
    toms: 0.85,
    ghosts: 0.2,
    worship: true,
    hatLevel: 0.5,
    rideIn: {DrumSection.bridge, DrumSection.outro},
    chorusToms: true,
    stickIn: {DrumSection.intro, DrumSection.verse},
  ),
  // Half time: the backbeat on three, a lot of space; ride in the chorus,
  // the kick pulsing on quarters through the build.
  StyleDef(
    DrumStyle('half-time-worship', 'Half-Time Worship', 'Acoustic', 'socal'),
    tempo: 76,
    kicks: [
      'x...............',
      'x.........x.....',
      'x......x..x.....',
      'x.....x...x.....',
      'x..x..x...x..x..',
    ],
    snares: [
      '................',
      '................',
      '...............g',
      '...........g....',
      '......g....g....',
    ],
    hats: [
      'x...x...x...x...',
      'x...x...x...x...',
      'x...x...x...x...',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.o.',
    ],
    rideInChorus: 0.9,
    fillBusy: 0.3,
    toms: 0.75,
    ghosts: 0.3,
    worship: true,
    hatLevel: 0.65,
    halfTime: true,
    rideIn: {DrumSection.chorus, DrumSection.instrumental},
    stickIn: {DrumSection.intro},
    pulseIn: {DrumSection.preChorus, DrumSection.bridge},
  ),
  // 6/8 worship ballad: a slow lilt in two, cross-stick on four in the
  // verse, ride eighths when it opens up.
  StyleDef(
    DrumStyle('worship-68', '6/8 Worship', 'Acoustic', 'bluebird'),
    tempo: 56,
    kicks: [
      'x.......x.......',
      'x.......x.......',
      'x.......x.......',
      'x.......x.......',
      'x.......x.......',
    ],
    snares: [
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
    ],
    hats: [
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.x.',
    ],
    rideInChorus: 0.9,
    fillBusy: 0.2,
    toms: 0.85,
    ghosts: 0.2,
    worship: true,
    hatLevel: 0.6,
    compound: true,
    rideIn: {DrumSection.chorus, DrumSection.bridge, DrumSection.outro},
    stickIn: {DrumSection.intro, DrumSection.verse},
  ),
  // Tom groove: floor and rack toms carry verses and builds ("tribal"),
  // the chorus breaks open on ride and snare.
  StyleDef(
    DrumStyle('tom-groove', 'Tom Groove', 'Acoustic', 'socal'),
    tempo: 72,
    kicks: [
      'x.......x.......',
      'x.......x.......',
      'x.......x.x.....',
      'x..x....x.x.....',
      'x..x....x.x...x.',
    ],
    snares: [
      '....X.......X...',
      '....X.......X...',
      '....X.......X...',
      '....X.......X...',
      '....X.......X..g',
    ],
    hats: [
      'x...x...x...x...',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.x.',
      'x.x.x.x.x.x.x.o.',
    ],
    rideInChorus: 0.9,
    fillBusy: 0.3,
    toms: 0.9,
    ghosts: 0.2,
    worship: true,
    hatLevel: 0.65,
    rideIn: {DrumSection.chorus, DrumSection.instrumental},
    // (the anthem chorus: kick on every beat under the floor tom)
    pulseIn: {DrumSection.preChorus, DrumSection.chorus},
    tomGrooveIn: {
      DrumSection.intro,
      DrumSection.verse,
      DrumSection.preChorus,
      DrumSection.bridge,
      DrumSection.breakdown,
    },
    tomPatterns: [
      'X.......x.......',
      'X.......x...m...',
      'X..x..x.X.......',
      'X..x..x.X...m.m.',
      'X.xx.xx.X.m..hm.',
    ],
  ),
  // Ride pulse: the ride keeps time all through (soft quarters in the
  // verse), cross-stick verses, the kick on every beat as it builds.
  StyleDef(
    DrumStyle('ride-pulse', 'Ride Pulse', 'Acoustic', 'bluebird'),
    tempo: 72,
    kicks: [
      'x.......x.......',
      'x.......x.......',
      'x.......x.x.....',
      'x......xx.......',
      'x..x....x.x.....',
    ],
    snares: [
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      '....x.......x..g',
      '....x..g....x...',
    ],
    hats: [
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
      '....x.......x...',
    ],
    rideInChorus: 1,
    fillBusy: 0.25,
    toms: 0.75,
    ghosts: 0.2,
    worship: true,
    hatLevel: 0.5,
    rideIn: {
      DrumSection.intro,
      DrumSection.verse,
      DrumSection.preChorus,
      DrumSection.chorus,
      DrumSection.bridge,
      DrumSection.instrumental,
      DrumSection.outro,
    },
    stickIn: {DrumSection.intro},
    pulseIn: {DrumSection.preChorus, DrumSection.chorus, DrumSection.bridge},
  ),
  // Session Drummer's Neo Soul (Dex).
  StyleDef(
    DrumStyle('neo-soul', 'Neo Soul', 'Acoustic', 'bluebird'),
    tempo: 86,
    ghostDefault: 0.2,
    swing: 0.42,
    kicks: [
      'x......x........',
      'x......x.x......',
      'x......x.x....x.',
      'x.x....x.x....x.',
      'x.x..x.x.x..x.x.',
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
    stickIn: {DrumSection.intro, DrumSection.verse},
    fillBusy: 0.45,
    toms: 0.4,
    ghosts: 1.4,
    pocket: 0.12,
    hatLevel: 0.7,
  ),
  // Echoes' brush drummers (Roots / Pop Brush): the sweep keeps time, taps
  // on two and four, a feathered kick, the hat's foot on the backbeat.
  StyleDef(
    DrumStyle('brushes', 'Brushes', 'Acoustic', 'speakeasy'),
    tempo: 75,
    ghostDefault: 0.05,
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
    ghostDefault: 0.15,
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
    ghostDefault: 0.05,
    swing: 0.5,
    kicks: [
      'x.........x.....',
      'x.......xx......',
      'x..x......xx....',
      'x..x...x.xx.....',
      'x.xx...x.xx..x..',
    ],
    snares: [
      '....X.......X...',
      '....X.......X...',
      '....X.......X..g',
      '....X..g....X...',
      '.g..X..g....X.g.',
    ],
    hats: [
      'x...x...x...x...',
      'x.x.x.x.x.x.x.x.',
      'x.xxx.x.x.xxx.x.',
      'x.xxx.xxx.xxx.xx',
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
      '..o...o...o...o.',
      '..o...o...o...o.',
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
  // Cajón, unplugged: the bass on one (and three as it opens), the slap
  // on two and four, finger taps between (sparse in the verse, rolling
  // sixteenths in the chorus); soft and spacious enough for slow worship.
  StyleDef(
    DrumStyle('cajon', 'Cajón', 'Percussion', 'cajon'),
    tempo: 80,
    swing: 0.08,
    kicks: [
      'x.......x.......',
      'x.......x.......',
      'x.....x.x.......',
      'x..x....x.x.....',
      'x..x..x.x.x...x.',
    ],
    snares: [
      '....X.......X...',
      '....X.......X...',
      '....X.......X..g',
      '....X..g....X...',
      '.g..X..g..g.X.g.',
    ],
    hats: [
      '..x...x...x...x.',
      '..x...x...x...x.',
      'x.x.x.x.x.x.x.x.',
      'x.xxx.x.x.xxx.xx',
      'xxxxxxxxxxxxxxxx',
    ],
    perc: PercKind.shaker,
    rideInChorus: 0,
    fillBusy: 0.45,
    toms: 0,
    ghosts: 0.8,
    hatLevel: 0.7,
    stickIn: {DrumSection.intro},
    cajon: true,
  ),
];

StyleDef styleDef(String id) =>
    styleDefs.firstWhere((s) => s.style.id == id, orElse: () => styleDefs.first);

DrumKit kitOf(String id) =>
    drumKits.firstWhere((k) => k.id == id, orElse: () => drumKits.first);
