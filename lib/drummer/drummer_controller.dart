// The drummer: follows the chord sheet's parts bar by bar and plays them
// with the bundled kits, rendered ahead into a sample-accurate stream (no
// per-beat timers: a light timer only keeps the stream topped up).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../browser.dart' as device;
import '../chordpro.dart';
import '../state.dart';
import 'api.dart';
import 'groove.dart';
import 'kit_sounds.dart';
import 'sections.dart';
import 'styles.dart';

/// Where the drums are heard: a stream of blocks.
abstract class DrumOutput {
  int get rate;
  void start();
  void write(Float32List left, Float32List right);

  /// Seconds of the stream heard so far.
  double get played;
  void stop();
  set volume(double v);
}

/// The device's audio (Web Audio on the web and the desktop apps,
/// DrumPlayer.kt on Android).
class DeviceDrumOutput implements DrumOutput {
  @override
  int get rate => device.drumRate();
  @override
  void start() => device.drumStart();
  @override
  void write(Float32List left, Float32List right) =>
      device.drumWrite(left, right);
  @override
  double get played => device.drumPlayed();
  @override
  void stop() => device.drumStop();
  @override
  set volume(double v) => device.drumVolume(v);
}

typedef KitLoader = Future<KitSounds> Function(String kitId, int rate);

/// The bundled kits: packs for the acoustic ones (with the shared hand
/// percussion), synthesised for the electronic ones.
Future<KitSounds> loadBundledKit(String kitId, int rate) async {
  if (kitOf(kitId).group == 'Electronic') {
    await Future<void>.delayed(Duration.zero);
    return KitSounds(rate, synthKit(kitId, rate));
  }
  Future<Map<Drum, List<DrumSound>>> pack(String name) async {
    try {
      return readPack(await rootBundle.load('assets/drums/$name.drk'), rate);
    } catch (e) {
      debugPrint('Drum kit $name unavailable: $e');
      return {};
    }
  }

  final sounds = await pack(kitOf(kitId).id);
  for (final e in (await pack('perc')).entries) {
    sounds.putIfAbsent(e.key, () => e.value);
  }
  return KitSounds(rate, sounds);
}

// ---- Settings ⇄ JSON (kept in the song, `extra['drums']`) ----

Map<String, dynamic> drumSettingsToJson(DrumSettings s) => {
  'style': s.styleId,
  'kit': s.kitId,
  if (s.kitChosen) 'kitChosen': true,
  'complexity': _round(s.complexity),
  'loudness': _round(s.loudness),
  'fills': _round(s.fills),
  'swing': _round(s.swing),
  'ghosts': _round(s.ghostNotes),
  'reverb': _round(s.reverb),
  'muted': [for (final p in s.muted) p.name],
  'crash': s.crashOnEntry,
  'countIn': s.countIn,
  'switchBars': s.switchBars,
  'feel': s.timeFeel.name,
  'snare': s.snare.name,
  if (s.sectionOverrides.isNotEmpty)
    'sections': {
      for (final e in s.sectionOverrides.entries) '${e.key}': e.value.name,
    },
};

double _round(double v) => (v * 1000).round() / 1000;

DrumSettings drumSettingsFromJson(Object? j) {
  final s = DrumSettings();
  if (j is! Map) return s;
  double n(String k, double v) =>
      ((j[k] as num?)?.toDouble() ?? v).clamp(0.0, 1.0);
  final style = j['style'];
  if (style is String && styleDefs.any((d) => d.style.id == style)) {
    s.styleId = style;
  }
  final kit = j['kit'];
  if (kit is String && drumKits.any((k) => k.id == kit)) {
    s.kitId = kit;
  } else {
    s.kitId = styleDef(s.styleId).style.kitId;
  }
  s.kitChosen = j['kitChosen'] == true;
  s.complexity = n('complexity', s.complexity);
  s.loudness = n('loudness', s.loudness);
  s.fills = n('fills', s.fills);
  s.swing = n('swing', s.swing);
  s.ghostNotes = n('ghosts', s.ghostNotes);
  s.reverb = n('reverb', s.reverb);
  if (j['muted'] is List) {
    final names = DrumPiece.values.asNameMap();
    s.muted = {
      for (final m in j['muted'] as List) ?names['$m'],
    };
  }
  s.crashOnEntry = j['crash'] as bool? ?? s.crashOnEntry;
  s.countIn = j['countIn'] as bool? ?? s.countIn;
  final bars = (j['switchBars'] as num?)?.toInt();
  if (bars == 0 || bars == 1 || bars == 2 || bars == 4) s.switchBars = bars!;
  s.timeFeel = DrumTimeFeel.values.asNameMap()[j['feel']] ?? s.timeFeel;
  s.snare = DrumSnare.values.asNameMap()[j['snare']] ?? s.snare;
  final secs = j['sections'];
  if (secs is Map) {
    final names = DrumSection.values.asNameMap();
    s.sectionOverrides = {
      for (final e in secs.entries)
        if (int.tryParse('${e.key}') != null && names['${e.value}'] != null)
          int.parse('${e.key}'): names['${e.value}']!,
    };
  }
  return s;
}

DrumSettings copySettings(DrumSettings s) =>
    drumSettingsFromJson(drumSettingsToJson(s));

/// A bar laid out in the stream.
class _PlannedBar {
  final int index; // bars since the stream started
  final int start; // frame
  final double fps; // frames per sixteenth
  final int steps;
  final BarSpec spec;
  final int? part;

  /// A switch on a beat inside this bar: [after] plays from frame [from].
  final int? after, from;
  _PlannedBar(
    this.index,
    this.start,
    this.fps,
    this.steps,
    this.spec,
    this.part, {
    this.after,
    this.from,
  });
  int get end => start + (steps * fps).round();

  /// The part heard at [frame].
  int? partAt(int frame) =>
      after != null && from != null && frame >= from! ? after : part;
}

class _Pending {
  final int frame;
  final Drum drum;
  final double vel;
  const _Pending(this.frame, this.drum, this.vel);
}

class DrummerController extends ChangeNotifier implements DrummerApi {
  final PresenterModel model;
  final DrumOutput output;
  final KitLoader loadKit;

  /// Keeps the stream topped up with a timer (tests pump by hand).
  final bool autoPump;

  /// Rendered ahead of what is heard (seconds), and the block size.
  static const lookahead = 0.4;
  static const block = 1024;

  DrummerController(
    this.model, {
    DrumOutput? output,
    KitLoader? loadKit,
    this.autoPump = true,
  }) : output = output ?? DeviceDrumOutput(),
       loadKit = loadKit ?? loadBundledKit {
    _loadSong(model.currentSong);
    _rebuildParts();
    model.addListener(_onModel);
    model.selection.addListener(_onSelection);
    model.metronome.addListener(_onTempo);
    _tempoSeen = model.metronome.bpm;
  }

  /// The tempo shared with the metronome (it starts at the song's own).
  int _tempoSeen = 0;
  void _onTempo() {
    final t = model.metronome.bpm;
    if (t == _tempoSeen) return;
    _tempoSeen = t;
    notifyListeners();
  }

  @override
  void dispose() {
    model.removeListener(_onModel);
    model.selection.removeListener(_onSelection);
    model.metronome.removeListener(_onTempo);
    _timer?.cancel();
    if (_streaming) output.stop();
    super.dispose();
  }

  // ---- Styles, kits, settings ----

  @override
  List<DrumStyle> get styles => [for (final d in styleDefs) d.style];
  @override
  List<DrumKit> get kits => drumKits;

  DrumSettings _settings = DrumSettings();
  @override
  DrumSettings get settings => _settings;

  String? _songId;

  void _loadSong(Song? song) {
    _songId = song?.id;
    final own = song?.extra['drums'];
    final last = model.settings.drumLast;
    _settings = own is Map
        ? drumSettingsFromJson(own)
        : last.isNotEmpty
        ? drumSettingsFromJson(last)
        : DrumSettings(
            swing: styleDefs.first.swing,
            ghostNotes: styleDefs.first.ghostDefault,
          );
  }

  void _save() => model.saveDrums(model.currentSong, drumSettingsToJson(_settings));

  @override
  void update(void Function(DrumSettings s) change) {
    final before = _settings.sectionOverrides.toString();
    change(_settings);
    _settings.switchBars = const [0, 1, 2, 4].contains(_settings.switchBars)
        ? _settings.switchBars
        : 1;
    if (_settings.sectionOverrides.toString() != before) _rebuildParts();
    _save();
    if (playing) _ensureKit();
    notifyListeners();
  }

  @override
  void setStyle(String styleId) {
    final d = styleDef(styleId);
    update((s) {
      s.styleId = d.style.id;
      if (!s.kitChosen) s.kitId = d.style.kitId;
      s.swing = d.swing;
      s.ghostNotes = d.ghostDefault;
    });
  }

  @override
  void setKit(String kitId) {
    final k = kitOf(kitId);
    update((s) {
      s.kitId = k.id;
      s.kitChosen = k.id != styleDef(s.styleId).style.kitId;
    });
  }

  @override
  double get volume => model.settings.drumVolume;
  @override
  set volume(double v) {
    v = v.clamp(0.0, 1.0);
    model.saveDrumVolume(v);
    output.volume = v;
    notifyListeners();
  }

  // ---- The song: parts, tempo, metre ----

  List<DrumPart> _parts = [];
  List<int> _modelIndex = []; // drum part → the model's part index
  @override
  List<DrumPart> get parts => _parts;

  void _rebuildParts() {
    final labels = <String>[], contents = <String>[];
    _modelIndex = [];
    for (var i = 0; i < model.parts.length; i++) {
      final p = model.parts[i];
      if (p.isMarker) continue;
      _modelIndex.add(i);
      labels.add(
        (p.lines.isEmpty ? null : ChordPro.sectionName(p.lines.first)) ?? '',
      );
      contents.add(p.lines.skip(1).join('\n'));
    }
    _parts = drumPartsFor(
      labels,
      contents: contents,
      overrides: _settings.sectionOverrides,
    );
    if (_playing != null && _playing! >= _parts.length) _playing = null;
    if (_queued != null && _queued! >= _parts.length) _queued = null;
  }

  List<SongPart>? _partsSeen;

  Song? get _song => model.currentSong;

  /// The tempo being played: the metronome's, shared by both (set from the
  /// song's own when it opens; changing it here or there changes both).
  @override
  double get bpm => model.metronome.bpm.clamp(40, 240).toDouble();

  @override
  int? get songBpm => model.metronome.songBpm;

  @override
  void setBpm(int bpm) => model.metronome.setBpm(bpm);

  @override
  void resetTempo() => model.metronome.resetToSong();

  Meter get meter {
    final m = Meter.of(_song?.timeSignature ?? '');
    // (a 6/8 style plays a 4/4 song in two, the song's beat a dotted quarter)
    return m == Meter.four && _compound ? Meter.sixEight : m;
  }

  bool get _compound => styleDef((_windSettings ?? _settings).styleId).compound;

  @override
  int get beatsPerBar => switch (meter) {
    Meter.four => 4,
    Meter.three => 3,
    Meter.sixEight => 6,
  };

  /// Sixteenths in a counted beat.
  int get _stepsPerBeat => meter == Meter.sixEight ? 2 : 4;

  /// Seconds per sixteenth (6/8: a slow tempo counts dotted quarters).
  double get _stepSeconds {
    final b = bpm;
    if (meter == Meter.sixEight) {
      final written = Meter.of(_song?.timeSignature ?? '') == Meter.sixEight;
      return written && b > 100 ? 30 / b : 60 / b / 6;
    }
    return 60 / b / 4;
  }

  void _onModel() {
    final song = model.currentSong;
    if (song?.id != _songId) {
      _songChanged(song);
      return;
    }
    if (!identical(model.parts, _partsSeen)) {
      _partsSeen = model.parts;
      _rebuildParts();
      notifyListeners();
    }
  }

  void _songChanged(Song? song) {
    final wasPlaying = _state == DrummerState.playing;
    final oldSettings = _settings;
    _loadSong(song);
    _partsSeen = model.parts;
    _rebuildParts();
    _playing = _drumIndex(model.selectedPart);
    _queued = null;
    if (wasPlaying) _windDown(oldSettings);
    notifyListeners();
  }

  int? _drumIndex(int modelPart) {
    final i = _modelIndex.indexOf(modelPart);
    return i < 0 ? null : i;
  }

  // ---- Following the chord sheet ----

  int? _playing;
  int? _queued;
  int _switchAt = 0; // stream bar where the queued part takes over

  /// The part being heard (the stream is laid out a little ahead).
  @override
  int? get playingPart {
    final heard = _heardBar;
    if (_streaming && heard != null && _state == DrummerState.playing) {
      return heard.partAt(_heardFrame) ?? _playing;
    }
    return _state == DrummerState.windingDown ? null : _playing;
  }

  /// The part coming next: chosen, or already laid out but not heard yet.
  @override
  int? get queuedPart {
    if (_queued != null) return _queued;
    final heard = _heardBar;
    final heardPart = heard?.partAt(_heardFrame);
    if (_state == DrummerState.playing &&
        heard != null &&
        heardPart != null &&
        heardPart != _playing) {
      return _playing;
    }
    return null;
  }

  void _onSelection() {
    if (model.currentSong?.id != _songId) return;
    final i = _drumIndex(model.selectedPart);
    if (i != null) _follow(i);
  }

  @override
  void selectPart(int index) {
    if (index < 0 || index >= _parts.length) return;
    final before = model.selectedPart;
    model.selectPart(_modelIndex[index]);
    // (the sheet didn't move: already there, or not on a slide)
    if (model.selectedPart == before) _follow(index);
    // Tapping a part here starts the drums on it ("Ready: tap a part to
    // start"); the chord sheet's own taps only steer them while playing.
    if (_state == DrummerState.stopped) start();
  }

  void _follow(int index) {
    if (_state != DrummerState.playing) {
      if (_state == DrummerState.stopped) {
        _playing = index;
        notifyListeners();
      }
      return;
    }
    if (index == _playing && _queued == null) return;
    if (index == _playing) {
      _queued = null;
      notifyListeners();
      return;
    }
    _queued = index;
    final cur = _current;
    if (cur == null) {
      // (counting in, or nothing laid out yet: the first bar takes it)
      _switchAt = _nextBarIndex;
      notifyListeners();
      return;
    }
    final every = _settings.switchBars;
    if (every == 0) {
      _switchOnNextBeat(index);
      return;
    }
    // the first bar boundary, then the next phrase boundary for 2 / 4
    var at = cur.index + 1;
    if (every > 1) {
      while ((_barInSection + (at - cur.index - 1)) % every != 0) {
        at++;
      }
    }
    final stepsLeft = (cur.end - _rendered) / cur.fps;
    final g = cur.spec.meter.group;
    _switchAt = at;
    if (at == cur.index + 1) {
      // too late in the bar for a fill: switch at the bar line anyway,
      // without one (never a whole extra bar of waiting)
      if (stepsLeft < g * 0.999) {
        _replanCurrent(noFill: true);
      } else {
        _replanCurrent(fillFor: index);
      }
    }
    notifyListeners();
  }

  @override
  void fillNow() {
    if (_state != DrummerState.playing) return;
    final cur = _current;
    if (cur == null) return;
    final stepsLeft = (cur.end - _rendered) / cur.fps;
    if (stepsLeft >= cur.spec.meter.group * 0.999) {
      _replanCurrent(fillFor: _queued ?? _playing, now: true);
    } else {
      _fillNext = true;
    }
    _crashNext = true;
  }

  bool _fillNext = false;
  bool _crashNext = false;

  // ---- Playing ----

  DrummerState _state = DrummerState.stopped;
  @override
  DrummerState get state => _state;
  @override
  bool get playing => _state != DrummerState.stopped;

  @override
  void toggle() => playing ? stop() : start();

  int _gen = 0;
  bool _streaming = false;
  Timer? _timer;
  KitSounds? _kit;
  String? _kitFor;
  Future<KitSounds>? _kitLoading;
  DrumMixer? _mixer;

  @override
  void start() {
    if (_state == DrummerState.playing) return;
    if (_state == DrummerState.windingDown) _finish();
    final gen = ++_gen;
    _state = DrummerState.playing;
    _playing ??= _drumIndex(model.selectedPart) ?? (_parts.isEmpty ? null : 0);
    _queued = null;
    notifyListeners();
    _begin(gen);
  }

  Future<void> _begin(int gen) async {
    final rate = output.rate;
    final kit = await _ensureKit();
    if (gen != _gen || _state != DrummerState.playing) return;
    _kit = kit;
    _mixer = DrumMixer(rate);
    _bars.clear();
    _pending.clear();
    _rendered = 0;
    _nextBarIndex = 0;
    _nextBarFrame = 0;
    _barInSection = 0;
    _prevFill = false;
    _countInDone = !_settings.countIn;
    _windLevel = 0;
    _stopAt = null;
    _drainUntil = null;
    _fadeFrom = null;
    output.volume = volume;
    output.start();
    _streaming = true;
    _barShown = -1;
    _beatShown = -1;
    _heardBar = null;
    pump();
    _timer?.cancel();
    if (autoPump) {
      _timer = Timer.periodic(const Duration(milliseconds: 20), (_) => pump());
    }
  }

  /// Stops: no more hits; what is ringing (cymbals, the room) dies away
  /// over a moment, then the stream ends.
  @override
  void stop() {
    if (_state == DrummerState.stopped && !_streaming) return;
    if (!_streaming || _mixer == null) {
      _gen++;
      _finish();
      notifyListeners();
      return;
    }
    final rate = _mixer!.rate;
    _pending.clear();
    _state = DrummerState.stopped;
    _queued = null;
    _windSettings = null;
    _windLevel = 0;
    _stopAt = _rendered;
    _drainUntil = _rendered + (rate * 1.3).round();
    _fadeFrom = _rendered;
    _playing = _drumIndex(model.selectedPart) ?? _playing;
    notifyListeners();
  }

  /// Where the stream fades to silence (a stop, the end of a wind-down).
  int? _fadeFrom;

  /// The mix's level into the limiter (headroom for a crash on a kick).
  static const _master = 1.35;

  void _finish() {
    _state = DrummerState.stopped;
    _timer?.cancel();
    _timer = null;
    if (_streaming) output.stop();
    _streaming = false;
    _queued = null;
    _windLevel = 0;
    _stopAt = null;
    _drainUntil = null;
    _fadeFrom = null;
    _windSettings = null;
    _playing = _drumIndex(model.selectedPart) ?? _playing;
    _barShown = -1;
    _beatShown = -1;
    _heardBar = null;
  }

  Future<KitSounds> _ensureKit() {
    final id = _settings.kitId;
    final rate = output.rate;
    final key = '$id@$rate';
    if (_kitFor == key && _kitLoading != null) return _kitLoading!;
    _kitFor = key;
    final f = _kitLoading = loadKit(id, rate);
    f.then((k) {
      if (_kitFor == key) _kit = k;
    });
    return f;
  }

  // ---- The stream ----

  final List<_PlannedBar> _bars = [];
  final List<_Pending> _pending = [];
  int _rendered = 0;
  int _nextBarIndex = 0;
  int _nextBarFrame = 0;
  int _barInSection = 0;
  bool _prevFill = false;
  bool _countInDone = true;

  /// Winding down: 0 no, then 1 and 2 for its two bars; [_stopAt] the
  /// frame where it ends, [_drainUntil] where the last ring dies away.
  int _windLevel = 0;
  int _windFrom = 0;
  DrumSettings? _windSettings;
  int? _stopAt;
  int? _drainUntil;

  _PlannedBar? get _current =>
      _bars.isNotEmpty && _bars.last.start <= _rendered && _rendered < _bars.last.end
      ? _bars.last
      : null;

  /// Tops up the stream (the timer calls it; tests call it by hand).
  void pump() {
    if (!_streaming) return;
    final mixer = _mixer!;
    final rate = mixer.rate;
    final heard = (output.played * rate).floor();
    final target = heard + (lookahead * rate).round();
    while (_rendered < target) {
      if (_drainUntil != null && _rendered >= _drainUntil!) break;
      if (_drainUntil == null && _rendered >= _nextBarFrame) {
        if (_stopAt != null) {
          _drainUntil = _stopAt! + (rate * 2.5).round();
          _fadeFrom = _drainUntil! - rate;
        } else {
          _planNextBar();
        }
      }
      final end = _drainUntil ?? _nextBarFrame;
      final n = math.max(1, math.min(block, end - _rendered));
      final upTo = _rendered + n;
      final kit = _kit;
      final muted = (_windSettings ?? _settings).muted;
      while (_pending.isNotEmpty && _pending.first.frame < upTo) {
        final p = _pending.removeAt(0);
        if (kit == null || muted.contains(pieceOf(p.drum))) continue;
        final s = kit.pick(p.drum, p.vel);
        if (s != null) mixer.add(p.frame, s.$1, s.$2, panOf(p.drum));
      }
      mixer.reverb = (_windSettings ?? _settings).reverb;
      double lv(int f) {
        final from = _fadeFrom, to = _drainUntil;
        if (from == null || to == null || f <= from) return _master;
        return _master * (1 - (f - from) / math.max(1, to - from)).clamp(0.0, 1.0);
      }

      final (l, r) = mixer.take(n, level: lv(_rendered), levelEnd: lv(upTo));
      output.write(l, r);
      _rendered = upTo;
    }
    _updatePosition(heard);
    if (_drainUntil != null && heard >= _drainUntil!) {
      _gen++;
      _finish();
      notifyListeners();
    }
  }

  void _planNextBar() {
    final index = _nextBarIndex;
    final winding = _windSettings != null;
    final steps = (winding ? _windMeter : meter).steps;
    final fps = (winding ? _windStepSeconds : _stepSeconds) * _mixer!.rate;
    final s = _windSettings ?? _settings;
    final style = styleDef(s.styleId);
    BarSpec spec;
    int? part = _playing;
    if (!_countInDone) {
      _countInDone = true;
      spec = BarSpec(
        style: style,
        settings: s,
        section: DrumSection.intro,
        meter: meter,
        bpm: bpm,
        countIn: true,
      );
      _crashNext = _settings.crashOnEntry;
    } else if (_windLevel > 0) {
      final level = _windLevel;
      spec = BarSpec(
        style: style,
        settings: s,
        section: _windSection,
        meter: _windMeter,
        bpm: _windBpm,
        bar: _barInSection,
        seed: _seed(index),
        windDown: level,
      );
      part = null;
      if (level >= 2) {
        _stopAt = _nextBarFrame + (steps * fps).round();
      }
      _windLevel++;
    } else {
      // A queued part takes over here.
      var entering = false;
      if (_queued != null && index >= _switchAt) {
        _playing = _queued;
        _queued = null;
        _barInSection = 0;
        entering = true;
        part = _playing;
      }
      final section = _sectionOf(_playing);
      final perf = Perf.of(s, section);
      final switching = _queued != null && index + 1 == _switchAt;
      final trend = switching
          ? Perf.of(s, _sectionOf(_queued)).loudness - perf.loudness
          : 0.0;
      var fillFrom = meter.steps;
      final fills = effectiveFills(s.fills, perf.complexity);
      if (switching) {
        fillFrom = fillStart(meter, fills, trend: trend);
      } else if (_fillNext) {
        fillFrom = math.max(0, meter.steps - 2 * meter.group);
      } else if (fills > 0.04 &&
          (_barInSection + 1) % phraseLength(fills, perf.complexity) == 0) {
        final beats = (1 + fills * 1.6).round().clamp(1, meter.steps ~/ meter.group);
        fillFrom = meter.steps - beats * meter.group;
      }
      _fillNext = false;
      final crash = (entering && s.crashOnEntry) ||
          _crashNext ||
          (_prevFill && !entering && s.fills > 0.04 && _seed(index) % 4 != 0);
      _crashNext = false;
      spec = BarSpec(
        style: style,
        settings: s,
        section: section,
        meter: meter,
        bpm: bpm,
        bar: _barInSection,
        seed: _seed(index),
        fillFrom: fillFrom,
        trend: trend,
        crash: crash,
        firstVerse: _playing != null &&
            _playing == _parts.indexWhere((p) => p.section == DrumSection.verse),
      );
      _prevFill = spec.hasFill;
    }
    final bar = _PlannedBar(index, _nextBarFrame, fps, spec.meter.steps, spec, part);
    _bars.add(bar);
    if (_bars.length > 8) _bars.removeAt(0);
    _addHits(bar, generateBar(spec), from: bar.start);
    if (!spec.countIn) _barInSection++;
    _nextBarIndex++;
    _nextBarFrame = bar.end;
  }

  DrumSection _sectionOf(int? part) =>
      part != null && part < _parts.length ? _parts[part].section : DrumSection.verse;

  int _seed(int barIndex) {
    final id = _songId ?? '';
    var h = 0x2f1d;
    for (final c in id.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return (h ^ (barIndex * 7919) ^ ((_playing ?? 0) * 104729)) & 0x7fffffff;
  }

  void _addHits(_PlannedBar bar, List<DrumHit> hits, {required int from}) {
    for (final h in hits) {
      final f = math.max(bar.start, bar.start + (h.at * bar.fps).round());
      if (f < from || f < _rendered) continue;
      _pending.add(_Pending(f, h.drum, h.vel));
    }
    _pending.sort((a, b) => a.frame.compareTo(b.frame));
  }

  /// Switches to [index] on the next beat not yet heard, in time: the rest
  /// of the bar being played becomes the new part's (a crash on that beat
  /// with Crash on entry). Too late for any beat: at the bar line.
  void _switchOnNextBeat(int index) {
    final cur = _current;
    if (cur == null || cur.spec.countIn || cur.spec.windDown > 0) {
      _switchAt = _nextBarIndex;
      notifyListeners();
      return;
    }
    final m = cur.spec.meter, g = m.group;
    final doneSteps = (_rendered - cur.start) / cur.fps;
    final firstFree = ((doneSteps + 0.25) / g).ceil() * g;
    if (firstFree >= m.steps) {
      _switchAt = cur.index + 1;
      _replanCurrent(noFill: true);
      notifyListeners();
      return;
    }
    final s = _settings;
    _playing = index;
    _queued = null;
    final spec = BarSpec(
      style: cur.spec.style,
      settings: s,
      section: _sectionOf(index),
      meter: m,
      bpm: cur.spec.bpm,
      bar: 0,
      seed: _seed(cur.index),
      fillFrom: m.steps,
      firstVerse: false,
    );
    final cut = cur.start + (firstFree * cur.fps).round();
    _pending.removeWhere((p) => p.frame >= cut && p.frame < cur.end);
    _addHits(cur, generateBar(spec), from: cut);
    if (s.crashOnEntry && !s.muted.contains(DrumPiece.cymbals) && cut >= _rendered) {
      _pending.add(_Pending(cut, Drum.crash, 70 + 30 * s.loudness));
      _pending.sort((a, b) => a.frame.compareTo(b.frame));
    }
    _prevFill = false;
    final i = _bars.indexOf(cur);
    if (i >= 0) {
      _bars[i] = _PlannedBar(
        cur.index,
        cur.start,
        cur.fps,
        cur.steps,
        spec,
        cur.part,
        after: index,
        from: cut,
      );
    }
    // the next bar is the new part's second
    _barInSection = 1;
    notifyListeners();
  }

  /// Lays the rest of the bar being played out again: with a fill into
  /// [fillFor] (or none), from the next beat that hasn't been rendered.
  void _replanCurrent({int? fillFor, bool now = false, bool noFill = false}) {
    final cur = _current;
    if (cur == null || cur.spec.countIn || cur.spec.windDown > 0) return;
    final m = cur.spec.meter, g = m.group;
    final doneSteps = (_rendered - cur.start) / cur.fps;
    final firstFree = ((doneSteps + 0.25) / g).ceil() * g;
    final s = _settings;
    final perf = Perf.of(s, cur.spec.section);
    final trend = fillFor != null && fillFor != _playing
        ? Perf.of(s, _sectionOf(fillFor)).loudness - perf.loudness
        : 0.0;
    var from = noFill
        ? m.steps
        : now
        ? math.max(firstFree, m.steps - 2 * g)
        : math.max(
            firstFree,
            fillStart(m, effectiveFills(s.fills, perf.complexity), trend: trend),
          );
    if (from >= m.steps && !noFill && !now && s.fills > 0.04) {
      from = m.steps; // no room after all
    }
    if (!noFill && from < m.steps && firstFree > from) from = firstFree;
    final spec = BarSpec(
      style: cur.spec.style,
      settings: s,
      section: cur.spec.section,
      meter: m,
      bpm: cur.spec.bpm,
      bar: cur.spec.bar,
      seed: cur.spec.seed,
      fillFrom: from,
      trend: trend,
      crash: cur.spec.crash,
    );
    final cut = cur.start + (math.max(firstFree.toDouble(), doneSteps) * cur.fps).round();
    _pending.removeWhere((p) => p.frame >= cut && p.frame < cur.end);
    _addHits(cur, generateBar(spec), from: cut);
    _prevFill = spec.hasFill;
    final i = _bars.indexOf(cur);
    _bars[i] = _PlannedBar(
      cur.index,
      cur.start,
      cur.fps,
      cur.steps,
      spec,
      cur.part,
      after: cur.after,
      from: cur.from,
    );
  }

  DrumSection _windSection = DrumSection.verse;
  Meter _windMeter = Meter.four;
  double _windBpm = 90, _windStepSeconds = 60 / 90 / 4;

  void _windDown(DrumSettings old) {
    if (!_streaming) {
      // (still getting the kit ready: nothing heard yet, so just stop)
      _gen++;
      _finish();
      return;
    }
    final cur = _current;
    final last = _bars.isEmpty ? null : _bars.last;
    _windSettings = old;
    _windSection = last?.spec.section ?? DrumSection.verse;
    _windMeter = last?.spec.meter ?? Meter.four;
    _windBpm = last?.spec.bpm ?? 90;
    _windStepSeconds = last == null ? _stepSeconds : last.fps / _mixer!.rate;
    _state = DrummerState.windingDown;
    _windLevel = 1;
    _windFrom = _nextBarIndex;
    _fillNext = false;
    _crashNext = false;
    _countInDone = true;
    // the bar being played ends without its fill
    if (cur != null && cur.spec.hasFill) {
      final old = _settings;
      _settings = _windSettings!;
      _replanCurrent(noFill: true);
      _settings = old;
    }
  }

  // ---- Position ----

  int _bar = 0, _beat = 0;
  int _barShown = -1, _beatShown = -1;
  @override
  int get bar => _bar;
  @override
  int get beat => _beat;

  @override
  int get barsLeft {
    if (_state == DrummerState.windingDown) {
      return math.max(0, _windFrom + 2 - _bar);
    }
    if (_queued != null) return math.max(0, _switchAt - _bar);
    if (queuedPart != null) {
      for (final b in _bars) {
        if (b.index > _bar && b.part == _playing) return b.index - _bar;
      }
    }
    return 0;
  }

  _PlannedBar? _heardBar;
  int _heardFrame = 0;

  void _updatePosition(int heard) {
    _PlannedBar? at;
    for (final b in _bars) {
      if (b.start <= heard) at = b;
    }
    if (at == null) return;
    _heardBar = at;
    final partBefore = at.partAt(_heardFrame);
    _heardFrame = heard;
    final partNow = at.partAt(heard);
    _bar = at.index;
    final step = ((heard - at.start) / at.fps).floor().clamp(0, at.steps - 1);
    _beat = step ~/ (at.spec.meter == Meter.sixEight ? 2 : _stepsPerBeat);
    if (_state == DrummerState.windingDown &&
        _stopAt != null &&
        heard >= _stopAt!) {
      // the wind-down's last bar is over: stopped, waiting on the new song
      _state = DrummerState.stopped;
      _queued = null;
      notifyListeners();
    }
    if (partNow != partBefore ||
        _bar != _barShown ||
        _beat != _beatShown) {
      _barShown = _bar;
      _beatShown = _beat;
      notifyListeners();
    }
  }

  /// For tests: the hits laid out but not yet rendered.
  @visibleForTesting
  List<(int, Drum)> get debugPending => [for (final p in _pending) (p.frame, p.drum)];

  /// For tests: the bars laid out (stream bar, part, fill start, wind-down).
  @visibleForTesting
  List<(int, int?, int, int)> get debugBars => [
    for (final b in _bars) (b.index, b.part, b.spec.fillFrom, b.spec.windDown),
  ];
}
