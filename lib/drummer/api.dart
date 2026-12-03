// The drummer (Echoes' Session Drummer, ported): what the panel and the
// engine agree on. The engine (lib/drummer/, DrummerController) implements
// [DrummerApi]; the panel (lib/widgets/drummer_panel.dart) only uses this
// file, so either side can change inside without touching the other.
//
// Behaviour the engine owns:
// - Follows the chord sheet: the part selected there (or here, via
//   [selectPart]) picks the drum part (intro, verse, chorus…), switching on
//   the next bar (or after [DrumSettings.switchBars]) with a fill.
// - Labels map in English and French; unknown ones are guessed from their
//   order; [DrumSettings.sectionOverrides] fixes one for this song.
// - Moving to another song while playing winds down over about two bars
//   (simpler, quieter playing, no closing flourish), then stops and waits.
// - Each song keeps its own [DrumSettings] (style, kit, pad, sliders,
//   pieces); a song without any starts from the last ones used.
// - Keeps playing when the panel is closed.
import 'package:flutter/foundation.dart';

/// What a song part is played as.
enum DrumSection { intro, verse, preChorus, chorus, bridge, instrumental, breakdown, outro }

/// The kit pieces that can be muted (each drawn with Echoes' kit art).
enum DrumPiece { kick, snare, hiHat, cymbals, toms, percussion }

enum DrumTimeFeel { normal, half, double }

enum DrumSnare { automatic, snare, sideStick, rimshot }

enum DrummerState { stopped, playing, windingDown }

/// A drumming style ("Pop Rock", "Hip Hop"…); [group] "Acoustic" or
/// "Electronic" for the menu; [kitId] the kit it picks unless the user chose
/// one.
class DrumStyle {
  final String id, name, group, kitId;
  const DrumStyle(this.id, this.name, this.group, this.kitId);
}

/// A bundled kit ("SoCal", "808"…).
class DrumKit {
  final String id, name, group;
  const DrumKit(this.id, this.name, this.group);
}

/// One part of the current song as the drummer reads it.
class DrumPart {
  /// The chord sheet's label ("Couplet 1", "Chorus").
  final String label;
  final DrumSection section;

  /// How [section] was found: by the label's name, guessed from the order,
  /// or set by the user for this song.
  final DrumMatch match;
  const DrumPart(this.label, this.section, this.match);
}

enum DrumMatch { name, guessed, user }

/// One song's drum settings (saved with the song).
class DrumSettings {
  String styleId;
  String kitId;

  /// The kit was picked by hand (a new style then keeps it).
  bool kitChosen;

  /// The Groove pad: 0 simple .. 1 complex, 0 soft .. 1 loud.
  double complexity, loudness;

  /// Details: 0 .. 1.
  double fills, swing, ghostNotes;

  /// The room around the kit: 0 dry .. 1 a big hall.
  double reverb;
  Set<DrumPiece> muted;
  bool crashOnEntry, countIn;

  /// When a new part takes over: 0 on the next beat (in time, no fill),
  /// else after 1, 2 or 4 bars (4: the phrase end), with a fill.
  int switchBars;
  DrumTimeFeel timeFeel;
  DrumSnare snare;

  /// Part index (in the song's parts) → section, set by the user.
  Map<int, DrumSection> sectionOverrides;

  DrumSettings({
    this.styleId = 'pop-rock',
    this.kitId = 'socal',
    this.kitChosen = false,
    this.complexity = 0.35,
    this.loudness = 0.6,
    this.fills = 0.35,
    this.swing = 0,
    this.ghostNotes = 0.1,
    this.reverb = 0.25,
    Set<DrumPiece>? muted,
    this.crashOnEntry = true,
    this.countIn = false,
    this.switchBars = 0,
    this.timeFeel = DrumTimeFeel.normal,
    this.snare = DrumSnare.automatic,
    Map<int, DrumSection>? sectionOverrides,
  }) : muted = muted ?? {DrumPiece.percussion},
       sectionOverrides = sectionOverrides ?? {};
}

/// The drummer, as the panel sees it. Listen to it for every change (beat,
/// bar, state, settings).
abstract class DrummerApi implements Listenable {
  List<DrumStyle> get styles;
  List<DrumKit> get kits;

  /// The current song's settings (edit through [update], [setStyle], [setKit]).
  DrumSettings get settings;
  void update(void Function(DrumSettings s) change);
  void setStyle(String styleId);
  void setKit(String kitId);

  DrummerState get state;
  bool get playing => state != DrummerState.stopped;
  void start();
  void stop();
  void toggle();

  /// The current song's parts, and which one plays / comes next.
  List<DrumPart> get parts;
  int? get playingPart;
  int? get queuedPart;

  /// Bars until [queuedPart] takes over, or until a wind-down stops.
  int get barsLeft;

  /// Position: beat in the bar (0-based), beats per bar, bar count.
  int get beat;
  int get beatsPerBar;
  int get bar;
  double get bpm;

  /// The tempo in the song's settings (null: none). [bpm] is shared with the
  /// metronome; [setBpm] changes both, [resetTempo] goes back to the song's.
  int? get songBpm;
  void setBpm(int bpm);
  void resetTempo();

  /// Selects a part (as tapping it on the chord sheet does).
  void selectPart(int index);
  void fillNow();

  double get volume;
  set volume(double v);
}
