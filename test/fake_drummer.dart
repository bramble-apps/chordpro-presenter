// A stand-in drummer for the panel's tests and screenshots: the DrummerApi
// with no sound, no clock; tests move it along by hand.
import 'package:bilingual_projector/drummer/api.dart';
import 'package:flutter/foundation.dart';

class FakeDrummer extends ChangeNotifier implements DrummerApi {
  @override
  final styles = const [
    DrumStyle('pop-rock', 'Pop Rock', 'Acoustic', 'socal'),
    DrumStyle('songwriter', 'Songwriter', 'Acoustic', 'bluebird'),
    DrumStyle('modern-worship', 'Modern Worship', 'Acoustic', 'socal'),
    DrumStyle('classic-worship', 'Classic Worship', 'Acoustic', 'bluebird'),
    DrumStyle('worship-ballad', 'Worship Ballad', 'Acoustic', 'bluebird'),
    DrumStyle('half-time-worship', 'Half-Time Worship', 'Acoustic', 'socal'),
    DrumStyle('worship-68', '6/8 Worship', 'Acoustic', 'bluebird'),
    DrumStyle('tom-groove', 'Tom Groove', 'Acoustic', 'socal'),
    DrumStyle('ride-pulse', 'Ride Pulse', 'Acoustic', 'bluebird'),
    DrumStyle('neo-soul', 'Neo Soul', 'Acoustic', 'bluebird'),
    DrumStyle('brushes', 'Brushes', 'Acoustic', 'speakeasy'),
    DrumStyle('swing-jazz', 'Swing Jazz', 'Acoustic', 'speakeasy'),
    DrumStyle('hip-hop', 'Hip Hop', 'Electronic', '808'),
    DrumStyle('trap', 'Trap', 'Electronic', '808'),
    DrumStyle('electronic-pop', 'Electronic Pop', 'Electronic', 'after-party'),
    DrumStyle('cajon', 'Cajón', 'Percussion', 'cajon'),
  ];

  @override
  final kits = const [
    DrumKit('socal', 'SoCal', 'Acoustic'),
    DrumKit('bluebird', 'Bluebird', 'Acoustic'),
    DrumKit('speakeasy', 'Speakeasy', 'Acoustic'),
    DrumKit('808', '808', 'Electronic'),
    DrumKit('after-party', 'After Party', 'Electronic'),
    DrumKit('cajon', 'Cajón', 'Percussion'),
  ];

  @override
  DrumSettings settings = DrumSettings();

  @override
  void update(void Function(DrumSettings s) change) {
    change(settings);
    notifyListeners();
  }

  @override
  void setStyle(String styleId) {
    settings.styleId = styleId;
    if (!settings.kitChosen) {
      settings.kitId = styles.firstWhere((s) => s.id == styleId).kitId;
    }
    notifyListeners();
  }

  @override
  void setKit(String kitId) {
    settings
      ..kitId = kitId
      ..kitChosen = true;
    notifyListeners();
  }

  @override
  DrummerState state = DrummerState.stopped;

  @override
  bool get playing => state != DrummerState.stopped;

  @override
  void start() {
    state = DrummerState.playing;
    playingPart ??= queuedPart ?? 0;
    queuedPart = null;
    notifyListeners();
  }

  @override
  void stop() {
    state = DrummerState.stopped;
    playingPart = null;
    queuedPart = null;
    notifyListeners();
  }

  @override
  void toggle() => playing ? stop() : start();

  @override
  List<DrumPart> parts = const [
    DrumPart('Intro', DrumSection.intro, DrumMatch.name),
    DrumPart('Couplet 1', DrumSection.verse, DrumMatch.name),
    DrumPart('Chorus', DrumSection.chorus, DrumMatch.name),
    DrumPart('Couplet 2', DrumSection.verse, DrumMatch.name),
    DrumPart('Tag', DrumSection.outro, DrumMatch.guessed),
  ];

  @override
  int? playingPart;
  @override
  int? queuedPart;
  @override
  int barsLeft = 0;
  @override
  int beat = 0;
  @override
  int beatsPerBar = 4;
  @override
  int bar = 0;
  @override
  double bpm = 92;
  @override
  int? songBpm = 92;
  @override
  void setBpm(int v) {
    bpm = v.toDouble();
    notifyListeners();
  }

  @override
  void resetTempo() {
    if (songBpm != null) setBpm(songBpm!);
  }

  final selected = <int>[];
  int fills = 0;

  @override
  void selectPart(int index) {
    selected.add(index);
    if (playing) {
      queuedPart = index;
      barsLeft = settings.switchBars;
    } else {
      playingPart = index;
      state = DrummerState.playing;
    }
    notifyListeners();
  }

  @override
  void fillNow() {
    fills++;
    notifyListeners();
  }

  double _volume = 0.8;
  @override
  double get volume => _volume;
  @override
  set volume(double v) {
    _volume = v;
    notifyListeners();
  }

  /// Moves on one beat (tests and screenshots).
  void tick() {
    beat = (beat + 1) % beatsPerBar;
    if (beat == 0) bar++;
    notifyListeners();
  }

  /// Sets the position and state at once (screenshots).
  void show({
    DrummerState? state,
    int? playing,
    int? queued,
    int? bars,
    int? beat,
    int? bar,
  }) {
    if (state != null) this.state = state;
    playingPart = playing ?? playingPart;
    queuedPart = queued;
    barsLeft = bars ?? barsLeft;
    this.beat = beat ?? this.beat;
    this.bar = bar ?? this.bar;
    notifyListeners();
  }
}
