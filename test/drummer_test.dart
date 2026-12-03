import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bilingual_projector/browser.dart';
import 'package:bilingual_projector/drummer/api.dart';
import 'package:bilingual_projector/drummer/drummer_controller.dart';
import 'package:bilingual_projector/drummer/groove.dart';
import 'package:bilingual_projector/drummer/kit_sounds.dart';
import 'package:bilingual_projector/drummer/sections.dart';
import 'package:bilingual_projector/drummer/styles.dart';
import 'package:bilingual_projector/state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A stream that is heard as fast as the test says.
class _FakeOutput implements DrumOutput {
  @override
  final int rate = 8000;
  double heard = 0;
  int written = 0;
  int starts = 0, stops = 0;
  double peak = 0;

  @override
  void start() {
    starts++;
    heard = 0;
    written = 0;
  }

  @override
  void write(Float32List left, Float32List right) {
    written += left.length;
    for (final x in left) {
      if (x.abs() > peak) peak = x.abs();
    }
  }

  @override
  double get played => heard;
  @override
  void stop() => stops++;
  @override
  set volume(double v) {}
}

const _song = '''
Intro:
[G] [C] [G] [D]

Verse 1:
[G]Amazing grace how [C]sweet the sound

Chorus:
[C]My chains are gone, I've been set free

Verse 2:
[G]'Twas grace that taught my [C]heart to fear

Bridge:
[Em]The earth shall soon dissolve like snow
''';

Future<(PresenterModel, DrummerController, _FakeOutput, Song, Song)>
_setUp() async {
  final model = PresenterModel();
  await model.load();
  final a = Song(title: 'Grace', raw: _song, tempo: '120');
  final b = Song(title: 'Other', raw: 'Verse:\n[D]Another song', tempo: '90');
  model.addOrUpdate(a);
  model.addOrUpdate(b);
  model.selectSong(a.id);
  final out = _FakeOutput();
  final d = DrummerController(
    model,
    output: out,
    loadKit: (id, rate) async => KitSounds(rate, {}),
    autoPump: false,
  );
  addTearDown(d.dispose);
  return (model, d, out, a, b);
}

/// Hears the stream up to [seconds] in small steps (as the timer would).
void _hear(DrummerController d, _FakeOutput out, double seconds) {
  while (out.heard < seconds) {
    out.heard = (out.heard + 0.02).clamp(0, seconds).toDouble();
    d.pump();
  }
}

int _partIndex(DrummerController d, DrumSection s) =>
    d.parts.indexWhere((p) => p.section == s);

void main() {
  setUp(() {
    KeyValueStore.memory.clear();
    PresenterModel.saveDelay = Duration.zero;
  });

  group('labels', () {
    test('English and French names', () {
      const cases = {
        'Verse 1': DrumSection.verse,
        'Couplet 2': DrumSection.verse,
        'Strophe': DrumSection.verse,
        'Chorus': DrumSection.chorus,
        'Refrain:': DrumSection.chorus,
        'Pre-Chorus': DrumSection.preChorus,
        'Prechorus 2': DrumSection.preChorus,
        'Pré-refrain': DrumSection.preChorus,
        'Bridge': DrumSection.bridge,
        'Pont 1': DrumSection.bridge,
        'Intro': DrumSection.intro,
        'Outro': DrumSection.outro,
        'Fin': DrumSection.outro,
        'Ending': DrumSection.outro,
        'Instrumental': DrumSection.instrumental,
        'Solo': DrumSection.instrumental,
        'Interlude': DrumSection.instrumental,
        'Tag': DrumSection.chorus,
        'Breakdown': DrumSection.breakdown,
        'Verse 1 (FR)': DrumSection.verse,
        'Refrain (EN)': DrumSection.chorus,
      };
      for (final e in cases.entries) {
        expect(sectionForLabel(e.key), e.value, reason: e.key);
      }
      expect(sectionForLabel('Ad lib'), isNull);
      expect(sectionForLabel(''), isNull);
    });

    test('unknown labels are guessed from their order', () {
      final parts = drumPartsFor(['A', 'B', 'A', 'B', 'C', 'B', 'D']);
      expect(parts.map((p) => p.section), [
        DrumSection.verse,
        DrumSection.chorus,
        DrumSection.verse,
        DrumSection.chorus,
        DrumSection.bridge,
        DrumSection.chorus,
        DrumSection.outro,
      ]);
      expect(parts.every((p) => p.match == DrumMatch.guessed), isTrue);
      // Named ones stay named; a repeated unknown after a verse is the chorus.
      final mixed = drumPartsFor(
        ['Couplet 1', '', 'Couplet 2', ''],
        contents: ['a', 'chorus words', 'b', 'chorus words'],
      );
      expect(mixed[0].match, DrumMatch.name);
      expect(mixed[1].section, DrumSection.chorus);
      expect(mixed[1].match, DrumMatch.guessed);
      expect(mixed[3].section, DrumSection.chorus);
    });

    test("the song's own choices win", () {
      final parts = drumPartsFor(
        ['Verse', 'Chorus', 'Mystery'],
        overrides: {1: DrumSection.bridge, 2: DrumSection.breakdown},
      );
      expect(parts[0].match, DrumMatch.name);
      expect(parts[1].section, DrumSection.bridge);
      expect(parts[1].match, DrumMatch.user);
      expect(parts[2].section, DrumSection.breakdown);
    });
  });

  group('patterns', () {
    for (final def in styleDefs) {
      test('${def.style.name}: a sane groove', () {
        for (final section in [DrumSection.verse, DrumSection.chorus]) {
          for (final meter in Meter.values) {
            for (var bar = 0; bar < 8; bar++) {
              final s = DrumSettings(muted: {});
              final hits = generateBar(
                BarSpec(
                  style: def,
                  settings: s,
                  section: section,
                  meter: meter,
                  bar: bar,
                  seed: 7 + bar,
                ),
              );
              final why = '${def.style.id} $section $meter bar $bar';
              expect(hits, isNotEmpty, reason: why);
              for (final h in hits) {
                expect(h.step, inInclusiveRange(0, meter.steps - 1), reason: why);
                expect(h.vel, inInclusiveRange(1, 127), reason: why);
                expect(h.offset.abs(), lessThan(1), reason: why);
              }
              // the bar starts on the kick (or a crash and kick)
              expect(
                hits.any((h) => h.step == 0 && h.drum == Drum.kick),
                isTrue,
                reason: why,
              );
              // time is kept
              expect(
                hits.where((h) => pieceOf(h.drum) == DrumPiece.hiHat ||
                    h.drum == Drum.ride || h.drum == Drum.rideBell ||
                    h.drum == Drum.brushSweep || h.drum == Drum.tap ||
                    // (worship verses: the cross-stick is all there is)
                    (def.worship && section == DrumSection.verse &&
                        pieceOf(h.drum) == DrumPiece.snare) ||
                    pieceOf(h.drum) == DrumPiece.toms).length,
                greaterThanOrEqualTo(def.worship && section == DrumSection.verse ? 1 : 2),
                reason: why,
              );
              // a backbeat, except where jazz comps freely
              if (!def.ride && !def.tomGrooveIn.contains(section)) {
                final backbeats = def.trap || def.halfTime
                    ? [meter.steps ~/ 2]
                    : meter.backbeats;
                expect(
                  hits.any((h) =>
                      backbeats.contains(h.step) &&
                      pieceOf(h.drum) == DrumPiece.snare && h.vel > 40),
                  isTrue,
                  reason: why,
                );
              }
              // two hands: at most two hand-played drums at once
              final hands = <int, Set<DrumPiece>>{};
              for (final h in hits.where((h) => h.offset >= 0 &&
                  const {
                    DrumPiece.snare, DrumPiece.toms, DrumPiece.hiHat,
                    DrumPiece.cymbals,
                  }.contains(pieceOf(h.drum)) && h.drum != Drum.hatPedal)) {
                (hands[h.step] ??= {}).add(pieceOf(h.drum));
              }
              expect(hands.values.every((n) => n.length <= 2), isTrue, reason: why);
            }
          }
        }
      });
    }

    test('more complex plays more; louder plays harder', () {
      final def = styleDef('pop-rock');
      List<DrumHit> bars(double c, double l) => [
        for (var b = 0; b < 8; b++)
          ...generateBar(BarSpec(
            style: def,
            settings: DrumSettings(complexity: c, loudness: l, ghostNotes: 0),
            section: DrumSection.verse,
            bar: b,
            seed: 3,
          )),
      ];
      expect(bars(0.95, 0.6).length, greaterThan(bars(0.05, 0.6).length));
      double mean(List<DrumHit> h) =>
          h.map((x) => x.vel).reduce((a, b) => a + b) / h.length;
      expect(mean(bars(0.5, 0.95)), greaterThan(mean(bars(0.5, 0.2))));
    });

    test('fills, crashes, mutes, count-in, half time, trap backbeat', () {
      final def = styleDef('pop-rock');
      final s = DrumSettings(muted: {}, complexity: 0.2, fills: 0.6);
      final fill = generateBar(BarSpec(
        style: def,
        settings: s,
        section: DrumSection.verse,
        fillFrom: 8,
        seed: 11,
      ));
      expect(
        fill.where((h) => h.step >= 8 &&
            (pieceOf(h.drum) == DrumPiece.toms || h.drum == Drum.snare)).length,
        greaterThanOrEqualTo(3),
      );
      expect(fill.any((h) => h.step > 8 && h.drum == Drum.hatClosed), isFalse);
      final crash = generateBar(BarSpec(
        style: def,
        settings: s,
        section: DrumSection.chorus,
        crash: true,
      ));
      expect(crash.any((h) => h.step == 0 && h.drum == Drum.crash), isTrue);
      final muted = generateBar(BarSpec(
        style: def,
        settings: DrumSettings(muted: {DrumPiece.hiHat, DrumPiece.kick}),
        section: DrumSection.verse,
      ));
      expect(
        muted.any((h) =>
            pieceOf(h.drum) == DrumPiece.hiHat || h.drum == Drum.kick),
        isFalse,
      );
      // percussion is muted unless asked for
      expect(
        generateBar(BarSpec(
          style: def,
          settings: DrumSettings(),
          section: DrumSection.verse,
        )).any((h) => pieceOf(h.drum) == DrumPiece.percussion),
        isFalse,
      );
      final count = generateBar(BarSpec(
        style: def,
        settings: s,
        section: DrumSection.verse,
        countIn: true,
      ));
      expect(count.map((h) => h.step).toList(), [0, 4, 8, 12]);
      expect(count.every((h) => h.drum == Drum.sideStick), isTrue);
      final half = generateBar(BarSpec(
        style: def,
        settings: DrumSettings(timeFeel: DrumTimeFeel.half, ghostNotes: 0),
        section: DrumSection.verse,
      ));
      expect(
        half.where((h) => h.drum == Drum.snare && h.vel > 60).map((h) => h.step),
        [8],
      );
      final trap = generateBar(BarSpec(
        style: styleDef('trap'),
        settings: DrumSettings(ghostNotes: 0),
        section: DrumSection.verse,
      ));
      expect(
        trap.where((h) => h.drum == Drum.clap).map((h) => h.step).toSet(),
        {8},
      );
      // Snare control: side-stick by hand
      final stick = generateBar(BarSpec(
        style: def,
        settings: DrumSettings(snare: DrumSnare.sideStick),
        section: DrumSection.chorus,
      ));
      expect(stick.any((h) => h.drum == Drum.sideStick && h.step == 4), isTrue);
      // swing pushes the off-beat sixteenths late
      final swung = generateBar(BarSpec(
        style: styleDef('neo-soul'),
        settings: DrumSettings(swing: 1, complexity: 0.6),
        section: DrumSection.verse,
      ));
      final odd = swung.where((h) => h.step.isOdd && h.drum == Drum.hatClosed);
      expect(odd, isNotEmpty);
      expect(odd.every((h) => h.offset > 0.15), isTrue);
    });

    test('a wind-down drops pieces and plays softer, with no fill or crash', () {
      final def = styleDef('pop-rock');
      final s = DrumSettings(muted: {}, loudness: 0.8, complexity: 0.7);
      final full = generateBar(BarSpec(style: def, settings: s, section: DrumSection.chorus));
      final one = generateBar(BarSpec(
        style: def,
        settings: s,
        section: DrumSection.chorus,
        windDown: 1,
        crash: true,
        fillFrom: 8,
      ));
      final two = generateBar(BarSpec(
        style: def,
        settings: s,
        section: DrumSection.chorus,
        windDown: 2,
      ));
      double loud(List<DrumHit> h) => h.map((x) => x.vel).reduce((a, b) => a > b ? a : b);
      expect(one.length, lessThanOrEqualTo(full.length));
      expect(two.length, lessThan(one.length));
      expect(loud(one), lessThan(loud(full)));
      expect(loud(two), lessThan(loud(one)));
      for (final h in [...one, ...two]) {
        expect(h.drum, isNot(anyOf(Drum.crash, Drum.tomHigh, Drum.tomMid)));
      }
      expect(two.any((h) => pieceOf(h.drum) == DrumPiece.snare), isFalse);
    });
  });

  test('kits are 16-bit and the brush sweep swells in (no scrape)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final bytes = await rootBundle.load('assets/drums/speakeasy.drk');
    expect(String.fromCharCodes(bytes.buffer.asUint8List(0, 4)), 'DRK2');
    final sweep = readPack(bytes, 32000)[Drum.brushSweep]!.first.data;
    double rms(int from, int to) {
      var s = 0.0;
      for (var i = from; i < to; i++) {
        s += sweep[i] * sweep[i];
      }
      return s / (to - from);
    }
    // the first 20 ms are far quieter than the stroke a third of a second in
    expect(rms(0, 640), lessThan(rms(9600, 12800) * 0.05));
    expect(sweep.length / 32000, greaterThan(1.2));
  });

  group('worship styles', () {
    const worship = [
      'worship-ballad',
      'half-time-worship',
      'worship-68',
      'tom-groove',
      'ride-pulse',
    ];
    List<DrumHit> bars(String id, DrumSection sec, {int n = 8}) => [
      for (var b = 0; b < n; b++)
        ...generateBar(BarSpec(
          style: styleDef(id),
          settings: DrumSettings(muted: {}),
          section: sec,
          meter: styleDef(id).compound ? Meter.sixEight : Meter.four,
          bar: b,
          seed: 5,
        )),
    ];
    int hats(List<DrumHit> h) => h
        .where((x) => const {Drum.hatClosed, Drum.hatOpen, Drum.hatHalf}.contains(x.drum))
        .length;

    test('acoustic, with existing kits', () {
      for (final id in worship) {
        final d = styleDef(id);
        expect(d.style.id, id);
        expect(d.style.group, 'Acoustic');
        expect(drumKits.map((k) => k.id), contains(d.style.kitId));
      }
    });

    test('light on the hi-hat: far fewer and softer than Pop Rock', () {
      final rock = bars('pop-rock', DrumSection.verse);
      for (final id in [...worship, 'modern-worship']) {
        for (final sec in [DrumSection.verse, DrumSection.chorus]) {
          final h = bars(id, sec);
          expect(hats(h) / 8, lessThanOrEqualTo(8), reason: '$id $sec');
          if (sec == DrumSection.verse) {
            expect(hats(h), lessThanOrEqualTo(hats(rock) * 0.75), reason: '$id $sec');
          }
          double level(List<DrumHit> h) => h
              .where((x) => const {Drum.hatClosed, Drum.hatOpen, Drum.hatHalf}.contains(x.drum))
              .fold(0.0, (a, x) => a + x.vel);
          expect(level(h), lessThan(level(rock) * 0.6), reason: '$id $sec');
        }
      }
    });

    test('the chorus opens up on the ride, the verse is sparser', () {
      for (final id in worship) {
        final verse = bars(id, DrumSection.verse);
        final chorus = bars(id, DrumSection.chorus);
        // the ride, or (Worship Ballad) soft hats over the floor tom
        expect(
          chorus.where((h) => h.drum == Drum.ride ||
              (styleDef(id).chorusToms && h.drum == Drum.tomFloor)),
          isNotEmpty,
          reason: id,
        );
        double sum(List<DrumHit> h) => h.fold(0.0, (a, x) => a + x.vel);
        expect(sum(chorus), greaterThan(sum(verse)), reason: id);
        // cross-stick verses where the style has them
        if (styleDef(id).stickIn.contains(DrumSection.verse)) {
          expect(verse.any((h) => h.drum == Drum.sideStick), isTrue, reason: id);
          expect(verse.any((h) => h.drum == Drum.snare && h.vel > 60), isFalse, reason: id);
        }
      }
    });

    test('builds and tom grooves use the toms', () {
      for (final id in worship) {
        final pre = bars(id, DrumSection.preChorus);
        expect(pre.where((h) => pieceOf(h.drum) == DrumPiece.toms).length,
            greaterThan(8), reason: id);
      }
      final tomVerse = bars('tom-groove', DrumSection.verse);
      expect(tomVerse.where((h) => pieceOf(h.drum) == DrumPiece.toms).length, greaterThan(8));
      expect(hats(tomVerse), 0);
      // ride pulse: the ride all through, the kick on every beat in the chorus
      final pulse = generateBar(BarSpec(
        style: styleDef('ride-pulse'),
        settings: DrumSettings(),
        section: DrumSection.chorus,
      ));
      for (final beat in [0, 4, 8, 12]) {
        expect(pulse.any((h) => h.step == beat && h.drum == Drum.kick), isTrue);
      }
      expect(bars('ride-pulse', DrumSection.verse).any((h) => h.drum == Drum.ride), isTrue);
      // half time: the backbeat on three
      final half = bars('half-time-worship', DrumSection.chorus);
      expect(half.where((h) => h.drum == Drum.snare && h.vel > 60).map((h) => h.step).toSet(), {8});
    });

    test('6/8 Worship plays a 4/4 song in two', () async {
      final (_, d, _, _, _) = await _setUp();
      expect(d.meter, Meter.four);
      d.setStyle('worship-68');
      expect(d.meter, Meter.sixEight);
      expect(d.beatsPerBar, 6);
    });
  });

  group('balance', () {
    double energy(List<DrumHit> hits, Set<DrumPiece> pieces) => hits
        .where((h) => pieces.contains(pieceOf(h.drum)))
        .fold(0.0, (a, h) {
          final g = (h.vel / 127) * mixLevel(h.drum);
          return a + g * g;
        });

    test('the ride is gentle in every style: quarters or soft eighths', () {
      for (final def in styleDefs) {
        for (final sec in DrumSection.values) {
          for (var bar = 0; bar < 8; bar++) {
            final hits = generateBar(BarSpec(
              style: def,
              settings: DrumSettings(muted: {}),
              section: sec,
              bar: bar,
              seed: 3,
            ));
            final rides = hits.where((h) => h.drum == Drum.ride).toList();
            final why = '${def.style.id} $sec $bar';
            expect(rides.length, lessThanOrEqualTo(8), reason: why);
            for (final r in rides) {
              expect(r.vel, lessThanOrEqualTo(def.ride ? 92 : 86), reason: why);
              if (r.step % 4 != 0) expect(r.vel, lessThan(70), reason: why);
            }
            expect(
              hits.where((h) => h.drum == Drum.rideBell).length,
              lessThanOrEqualTo(1),
              reason: why,
            );
          }
        }
      }
      expect(mixLevel(Drum.ride), lessThanOrEqualTo(mixLevel(Drum.snare) * 0.3));
      expect(mixLevel(Drum.crash), lessThanOrEqualTo(mixLevel(Drum.kick) * 0.4));
    });

    test('cymbals sit at least 8 dB under kick and snare', () {
      for (final def in styleDefs) {
        if (def.cajon) continue;
        for (final sec in [DrumSection.verse, DrumSection.chorus]) {
          final hits = [
            for (var bar = 0; bar < 8; bar++)
              ...generateBar(BarSpec(
                style: def,
                settings: DrumSettings(muted: {}),
                section: sec,
                bar: bar,
                seed: 4,
                crash: bar == 0,
              )),
          ];
          final drums = energy(hits, {DrumPiece.kick, DrumPiece.snare});
          final cymbals = energy(hits, {DrumPiece.hiHat, DrumPiece.cymbals});
          final db = 10 * math.log(cymbals / drums) / math.ln10;
          expect(db, lessThan(-8), reason: '${def.style.id} $sec: $db dB');
        }
      }
    });

    test('the default pad is calm; the loudness curve has a calm middle', () {
      final s = DrumSettings();
      expect(s.loudness, lessThanOrEqualTo(0.6));
      expect(loudCurve(0.5), lessThan(0.7));
      expect(loudCurve(1), greaterThan(loudCurve(0.8)));
      expect(loudCurve(0), greaterThan(0.3));
    });
  });

  group('worship by section', () {
    List<DrumHit> bars(String id, DrumSection sec, {int from = 0, int n = 4}) => [
      for (var b = from; b < from + n; b++)
        ...generateBar(BarSpec(
          style: styleDef(id),
          settings: DrumSettings(muted: {}),
          section: sec,
          meter: styleDef(id).compound ? Meter.sixEight : Meter.four,
          bar: b,
          seed: 2,
        )),
    ];
    const worship = [
      'worship-ballad', 'half-time-worship', 'worship-68', 'tom-groove',
      'ride-pulse', 'modern-worship',
    ];

    test('intros and breakdowns are nearly empty: a soft kick, no swells', () {
      for (final id in worship) {
        for (final sec in [DrumSection.intro, DrumSection.breakdown]) {
          final h = bars(id, sec);
          expect(h.any((x) => x.drum == Drum.swell), isFalse, reason: '$id $sec');
          expect(h.where((x) => x.drum == Drum.snare), isEmpty, reason: '$id $sec');
          expect(h.length / 4, lessThan(8), reason: '$id $sec');
        }
      }
    });

    test('verses: no hi-hat (except Modern Worship), cross-stick or toms', () {
      for (final id in worship) {
        final h = bars(id, DrumSection.verse);
        final hats = h.where((x) => x.drum == Drum.hatClosed || x.drum == Drum.hatOpen);
        if (id == 'modern-worship') {
          expect(hats.length / 4, lessThanOrEqualTo(8));
        } else {
          expect(hats, isEmpty, reason: id);
        }
        expect(h.where((x) => x.drum == Drum.snare && x.vel > 60), isEmpty, reason: id);
      }
    });

    test('builds grow: louder floor tom, more kick, as the bars go on', () {
      for (final id in worship) {
        double toms(List<DrumHit> h) => h
            .where((x) => x.drum == Drum.tomFloor)
            .fold(0.0, (a, x) => a + x.vel);
        int kicks(List<DrumHit> h) => h.where((x) => x.drum == Drum.kick).length;
        final early = bars(id, DrumSection.bridge, from: 0, n: 2);
        final late = bars(id, DrumSection.bridge, from: 6, n: 2);
        expect(toms(late), greaterThan(toms(early)), reason: id);
        expect(kicks(late), greaterThan(kicks(early)), reason: id);
        final pre1 = bars(id, DrumSection.preChorus, from: 0, n: 1);
        final pre4 = bars(id, DrumSection.preChorus, from: 3, n: 1);
        expect(toms(pre4), greaterThan(toms(pre1)), reason: id);
      }
    });

    test('the chorus opens up: snare backbeat, more than the verse', () {
      for (final id in worship) {
        double sum(List<DrumHit> h) => h.fold(0.0, (a, x) => a + x.vel);
        final chorus = bars(id, DrumSection.chorus);
        expect(sum(chorus), greaterThan(sum(bars(id, DrumSection.verse)) * 1.3), reason: id);
        expect(chorus.any((x) => x.drum == Drum.snare && x.vel > 60), isTrue, reason: id);
      }
    });
  });

  group('live church arrangements', () {
    test('worship styles come in gently through the first verse', () {
      for (final id in ['worship-ballad', 'half-time-worship', 'tom-groove', 'ride-pulse', 'modern-worship']) {
        List<DrumHit> bar(int b, bool first) => generateBar(BarSpec(
          style: styleDef(id),
          settings: DrumSettings(muted: {}),
          section: DrumSection.verse,
          bar: b,
          firstVerse: first,
        ));
        final entry = bar(0, true);
        expect(entry.any((h) => h.drum == Drum.swell), isFalse, reason: id);
        expect(entry.any((h) => pieceOf(h.drum) == DrumPiece.snare), isFalse, reason: id);
        expect(entry.any((h) => h.drum == Drum.kick && h.step == 0), isTrue, reason: id);
        // from its third bar it plays the verse as usual
        expect(bar(2, true).toString(), bar(2, false).toString(), reason: id);
      }
    });

    test('the first verse is the song\'s first verse part', () async {
      final (_, d, out, _, _) = await _setUp();
      final verse = _partIndex(d, DrumSection.verse);
      d.selectPart(verse);
      d.start();
      await pumpEventQueue();
      _hear(d, out, 0.1);
      expect(d.playingPart, verse);
    });

    test('Tom Groove: an anthem chorus, kick on every beat under the floor tom', () {
      final h = generateBar(BarSpec(
        style: styleDef('tom-groove'),
        settings: DrumSettings(),
        section: DrumSection.chorus,
        bar: 1,
      ));
      for (final beat in [0, 4, 8, 12]) {
        expect(h.any((x) => x.step == beat && x.drum == Drum.kick), isTrue);
        expect(h.any((x) => x.step == beat && x.drum == Drum.tomFloor), isTrue);
      }
      expect(h.where((x) => x.drum == Drum.snare).map((x) => x.step).toSet(), {4, 12});
    });

    test('Classic Worship: steady and gentle', () {
      final d = styleDef('classic-worship');
      expect(d.style.group, 'Acoustic');
      expect(d.worship, isFalse, reason: 'a steady groove, not the section player');
      for (final sec in [DrumSection.verse, DrumSection.chorus]) {
        for (var b = 0; b < 4; b++) {
          final h = generateBar(BarSpec(style: d, settings: DrumSettings(), section: sec, bar: b));
          expect(h.any((x) => x.drum == Drum.kick && x.step == 0), isTrue);
          expect(h.any((x) => pieceOf(x.drum) == DrumPiece.snare && x.step == 4), isTrue);
          final time = h.where((x) => const {Drum.hatClosed, Drum.ride}.contains(x.drum));
          expect(time.length, inInclusiveRange(4, 8), reason: '$sec');
          expect(time.every((x) => x.vel < 75), isTrue, reason: '$sec');
          expect(h.where((x) => x.drum == Drum.crash && x.step != 0), isEmpty);
        }
      }
    });
  });

  group('the pad and the styles', () {
    List<DrumHit> play(StyleDef d, double c, double l, {int bars = 8}) => [
      for (final sec in [DrumSection.verse, DrumSection.chorus])
        for (var b = 0; b < bars; b++)
          ...generateBar(BarSpec(
            style: d,
            settings: DrumSettings(complexity: c, loudness: l, muted: {DrumPiece.percussion}),
            section: sec,
            meter: d.compound ? Meter.sixEight : Meter.four,
            bar: b + 1,
            seed: 7,
            fillFrom: b % 4 == 3
                ? fillStart(d.compound ? Meter.sixEight : Meter.four, effectiveFills(0.35, c))
                : null,
          )),
    ];
    double db(List<DrumHit> h, int bars) {
      var e = 0.0;
      for (final x in h) {
        final a = math.pow(x.vel / 127, 1.25) * mixLevel(x.drum);
        e += a * a;
      }
      return 10 * math.log(e / bars) / math.ln10;
    }

    test('every style: Complex plays at least twice the notes of Simple', () {
      for (final d in styleDefs) {
        for (final l in [0.0, 1.0]) {
          final simple = play(d, 0, l).length, complex = play(d, 1, l).length;
          expect(complex / simple, greaterThanOrEqualTo(1.95),
              reason: '${d.style.id} loud $l: $simple → $complex');
        }
      }
    });

    test('every style: Loud is about 8-12 dB over Soft, and plays differently', () {
      for (final d in styleDefs) {
        for (final c in [0.0, 1.0]) {
          final soft = play(d, c, 0), loud = play(d, c, 1);
          final diff = db(loud, 16) - db(soft, 16);
          expect(diff, greaterThan(7.5), reason: '${d.style.id} busy $c: $diff dB');
          // soft drops cymbals; loud doesn't play the same notes louder
          expect(soft.where((h) => const {Drum.ride, Drum.crash, Drum.hatOpen}.contains(h.drum)),
              isEmpty, reason: d.style.id);
          expect(loud.map((h) => '${h.step}${h.drum}').toSet(),
              isNot(soft.map((h) => '${h.step}${h.drum}').toSet()), reason: d.style.id);
        }
      }
    });

    test('the soft, simple corner is sparse; the loud, complex one busy', () {
      for (final d in styleDefs) {
        final ss = play(d, 0, 0).length / 16, lc = play(d, 1, 1).length / 16;
        expect(ss, lessThanOrEqualTo(7.5), reason: d.style.id);
        expect(lc / ss, greaterThan(2.5), reason: '${d.style.id} $ss → $lc');
      }
    });

    test('no two styles play near-identically', () {
      List<double> vec(StyleDef d) {
        final v = List.filled(6 * 48, 0.0);
        final m = d.compound ? Meter.sixEight : Meter.four;
        for (final h in play(d, 0.5, 0.5, bars: 4)) {
          final g = switch (pieceOf(h.drum)) {
            DrumPiece.kick => 0,
            DrumPiece.snare => const {Drum.sideStick, Drum.tap, Drum.brushSweep}.contains(h.drum) ? 1 : 2,
            DrumPiece.hiHat => 3,
            DrumPiece.cymbals => 4,
            _ => 5,
          };
          v[g * 48 + ((h.step / m.steps) * 48).floor().clamp(0, 47)] += h.vel / 127;
        }
        final norm = math.sqrt(v.fold(0.0, (a, x) => a + x * x));
        return [for (final x in v) x / norm];
      }
      final vs = [for (final d in styleDefs) (d.style.id, vec(d))];
      for (var i = 0; i < vs.length; i++) {
        for (var j = i + 1; j < vs.length; j++) {
          var dot = 0.0;
          for (var k = 0; k < vs[i].$2.length; k++) {
            dot += vs[i].$2[k] * vs[j].$2[k];
          }
          expect(1 - dot, greaterThan(0.1), reason: '${vs[i].$1} / ${vs[j].$1}');
        }
      }
    });
  });

  group('ghost notes', () {
    List<DrumHit> play(StyleDef d, double c, double l, double g) => [
      for (final sec in [DrumSection.verse, DrumSection.chorus])
        for (var b = 0; b < 8; b++)
          ...generateBar(BarSpec(
            style: d,
            settings: DrumSettings(
              complexity: c, loudness: l, ghostNotes: g, muted: {DrumPiece.percussion}),
            section: sec,
            meter: d.compound ? Meter.sixEight : Meter.four,
            bar: b + 1,
            seed: 7,
          )),
    ];
    String key(DrumHit h) =>
        '${h.step}|${h.drum.name}|${h.vel.toStringAsFixed(2)}|${h.offset.toStringAsFixed(4)}';

    test('only add soft notes between the main ones; the groove stays the same', () {
      for (final d in styleDefs) {
        for (final (c, l) in [(0.5, 0.5), (0.0, 0.0), (1.0, 1.0), (1.0, 0.0), (0.0, 1.0)]) {
          final none = play(d, c, l, 0);
          final base = {for (final h in none) key(h)};
          for (final g in [0.25, 1.0]) {
            final withG = play(d, c, l, g);
            final keys = {for (final h in withG) key(h)};
            final why = '${d.style.id} ($c, $l) ghosts $g';
            expect(keys.containsAll(base), isTrue, reason: '$why: main notes changed');
            for (final h in withG.where((h) => !base.contains(key(h)))) {
              expect(
                const {DrumPiece.snare, DrumPiece.hiHat}.contains(pieceOf(h.drum)),
                isTrue,
                reason: '$why: ${h.drum}',
              );
              expect(h.vel, lessThan(46), reason: '$why: $h too loud for a ghost');
            }
          }
        }
      }
    });

    test('more with the slider; none at 0', () {
      for (final d in styleDefs) {
        final none = play(d, 1, 0.7, 0).length;
        final some = play(d, 1, 0.7, 0.5).length;
        final lots = play(d, 1, 0.7, 1).length;
        expect(lots, greaterThanOrEqualTo(some), reason: d.style.id);
        expect(some, greaterThanOrEqualTo(none), reason: d.style.id);
      }
    });

    test('styles start with few or none', () {
      for (final d in styleDefs) {
        expect(d.ghostDefault, lessThanOrEqualTo(0.2), reason: d.style.id);
        if (d.worship || d.cajon || d.electronic && !d.style.id.contains('hip') ||
            d.style.id == 'songwriter') {
          expect(d.ghostDefault, 0, reason: d.style.id);
        }
      }
      expect(DrumSettings().ghostNotes, lessThanOrEqualTo(0.1));
    });
  });

  group('cajón', () {
    List<DrumHit> bars(DrumSection sec, {Set<DrumPiece>? muted}) => [
      for (var b = 0; b < 8; b++)
        ...generateBar(BarSpec(
          style: styleDef('cajon'),
          settings: DrumSettings(muted: muted ?? {}, fills: 0.6),
          section: sec,
          bar: b,
          seed: 9,
          fillFrom: b == 7 ? 8 : null,
          crash: b == 0,
        )),
    ];

    test('its own group, with the Cajón kit', () {
      final d = styleDef('cajon');
      expect(d.style.group, 'Percussion');
      expect(d.style.kitId, 'cajon');
      expect(kitOf('cajon').group, 'Percussion');
    });

    test('bass, slap on the backbeat, taps; no cymbals, hats or toms', () {
      for (final sec in DrumSection.values) {
        final h = bars(sec);
        expect(
          h.where((x) => const {DrumPiece.hiHat, DrumPiece.cymbals, DrumPiece.toms}
              .contains(pieceOf(x.drum)) && x.drum != Drum.hatPedal),
          isEmpty,
          reason: '$sec',
        );
        expect(h.any((x) => x.drum == Drum.kick && x.step == 0), isTrue);
        expect(h.any((x) => x.drum == Drum.tap), isTrue, reason: '$sec');
      }
      final verse = bars(DrumSection.verse);
      expect(
        verse.any((x) => x.drum == Drum.snare && x.vel > 70 && (x.step == 4 || x.step == 12)),
        isTrue,
      );
    });

    test('the verse is sparser than the chorus; fills roll on the cajón', () {
      final verse = bars(DrumSection.verse), chorus = bars(DrumSection.chorus);
      double sum(List<DrumHit> h) => h.fold(0.0, (a, x) => a + x.vel);
      expect(sum(chorus), greaterThan(sum(verse)));
      final fill = verse.where((x) => x.step >= 8).toList();
      expect(fill.where((x) => x.drum == Drum.snare || x.drum == Drum.tap ||
          x.drum == Drum.sideStick).length, greaterThanOrEqualTo(2));
      // the shaker is there to unmute
      expect(bars(DrumSection.chorus).any((x) => x.drum == Drum.shaker), isTrue);
      expect(
        bars(DrumSection.chorus, muted: {DrumPiece.percussion})
            .any((x) => x.drum == Drum.shaker),
        isFalse,
      );
    });

    test('the pack: bass, slap, tone and taps; what it lacks stays silent',
        () async {
      final sounds = readPack(await rootBundle.load('assets/drums/cajon.drk'), 22050);
      for (final d in [Drum.kick, Drum.snare, Drum.sideStick, Drum.tap]) {
        expect(sounds[d], isNotNull, reason: '$d');
      }
      expect(sounds[Drum.kick]!.map((s) => s.level).toSet().length, greaterThan(1));
      final kit = await loadBundledKit('cajon', 22050);
      expect(kit.pick(Drum.shaker, 90), isNotNull, reason: 'the shared shaker');
      for (final d in [Drum.hatClosed, Drum.hatOpen, Drum.crash, Drum.ride,
          Drum.rideBell, Drum.tomHigh, Drum.tomMid, Drum.tomFloor]) {
        expect(kit.pick(d, 100), isNull, reason: '$d');
      }
    });
  });

  group('reverb', () {
    Float32List click(int n) => Float32List(n)..[0] = 1..[1] = -0.6..[2] = 0.3;

    test('a hit leaves a tail in the room; dry, nothing', () {
      double after(double reverb) {
        final m = DrumMixer(22050)..reverb = reverb;
        m.add(0, click(64), 0.5, 0);
        m.take(22050 ~/ 10); // the first 100 ms
        final (l, r) = m.take(22050 ~/ 2);
        return [...l, ...r].fold(0.0, (a, x) => a + x * x);
      }
      expect(after(0), 0);
      expect(after(0.7), greaterThan(1e-6));
      expect(after(1), greaterThan(after(0.3)));
    });

    test('the level glides when the slider moves (no jump)', () {
      final m = DrumMixer(22050)..reverb = 0;
      m.add(0, Float32List(22050)..fillRange(0, 22050, 0.3), 0.5, 0);
      final (a, _) = m.take(1000);
      m.reverb = 1;
      final (b, _) = m.take(1000);
      expect((b.first - a.last).abs(), lessThan(0.05));
    });

    test('saved with the song', () async {
      final (model, d, _, a, _) = await _setUp();
      expect(d.settings.reverb, closeTo(0.25, 1e-9));
      d.update((s) => s.reverb = 0.6);
      expect((model.songById(a.id)!.extra['drums'] as Map)['reverb'], 0.6);
      expect(drumSettingsFromJson(drumSettingsToJson(d.settings)).reverb, 0.6);
    });

    test('stop: no more hits, the ring dies away, then the stream ends', () async {
      final (_, d, out, _, _) = await _setUp();
      d.update((s) => s.reverb = 0.8);
      d.start();
      await pumpEventQueue();
      _hear(d, out, 1.0);
      d.stop();
      expect(d.state, DrummerState.stopped);
      expect(d.debugPending, isEmpty);
      expect(out.stops, 0, reason: 'still ringing');
      _hear(d, out, 2.0);
      expect(out.stops, 0);
      _hear(d, out, 2.8);
      expect(out.stops, 1);
    });
  });

  test('one tempo shared with the metronome, reset to the song’s', () async {
    final (model, d, _, _, _) = await _setUp();
    expect(d.bpm, 120);
    expect(d.songBpm, 120);
    var heard = 0;
    d.addListener(() => heard++);
    d.setBpm(126);
    expect(model.metronome.bpm, 126, reason: 'the metronome follows');
    expect(d.bpm, 126);
    expect(heard, greaterThan(0), reason: 'the panel hears it');
    model.metronome.setBpm(110);
    expect(d.bpm, 110, reason: 'and the drummer follows the metronome');
    expect(model.metronome.tempoChanged, isTrue);
    d.resetTempo();
    expect(d.bpm, 120);
    expect(model.metronome.tempoChanged, isFalse);
    // the song itself was never changed
    expect(model.currentSong!.tempo, '120');
  });

  group('following the song', () {
    test('tapping a part in the panel while stopped starts on it', () async {
      final (_, d, _, _, _) = await _setUp();
      final chorus = _partIndex(d, DrumSection.chorus);
      expect(d.state, DrummerState.stopped);
      d.selectPart(chorus);
      await pumpEventQueue();
      expect(d.state, DrummerState.playing);
      expect(d.playingPart, chorus);
    });

    test('switches parts on the next bar, with a fill in the bar before',
        () async {
      final (_, d, out, _, _) = await _setUp();
      d.update((s) => s.switchBars = 1);
      expect(d.bpm, 120);
      final verse = _partIndex(d, DrumSection.verse);
      final chorus = _partIndex(d, DrumSection.chorus);
      d.selectPart(verse);
      d.start();
      await pumpEventQueue();
      expect(d.state, DrummerState.playing);
      expect(d.playingPart, verse);
      // At 120 bpm a bar is 2 s; a quarter in, the chorus is chosen.
      _hear(d, out, 0.5);
      d.selectPart(chorus);
      expect(d.queuedPart, chorus);
      expect(d.playingPart, verse);
      expect(d.barsLeft, 1);
      // the rest of this bar is a fill
      expect(d.debugBars.last.$3, lessThan(16));
      expect(d.debugBars.last.$3, greaterThanOrEqualTo(8));
      _hear(d, out, 1.9);
      expect(d.playingPart, verse, reason: 'still the verse in bar 1');
      _hear(d, out, 2.1);
      expect(d.bar, 1);
      expect(d.playingPart, chorus);
      expect(d.queuedPart, isNull);
      final bars = d.debugBars;
      expect(bars.firstWhere((b) => b.$1 == 1).$2, chorus);
    });

    test('too late in a bar for a fill: still the next bar, no fill', () async {
      final (_, d, out, _, _) = await _setUp();
      d.update((s) => s.switchBars = 1);
      final verse = _partIndex(d, DrumSection.verse);
      final bridge = _partIndex(d, DrumSection.bridge);
      d.selectPart(verse);
      d.start();
      await pumpEventQueue();
      _hear(d, out, 1.5); // rendered past the last beat of bar 0
      d.selectPart(bridge);
      expect(d.barsLeft, 1, reason: 'never a whole extra bar of waiting');
      _hear(d, out, 2.1);
      expect(d.playingPart, bridge);
    });

    test('on the next beat: switches in time, mid-bar', () async {
      final (_, d, out, _, _) = await _setUp();
      expect(d.settings.switchBars, 0, reason: 'the default');
      final verse = _partIndex(d, DrumSection.verse);
      final chorus = _partIndex(d, DrumSection.chorus);
      d.selectPart(verse);
      d.start();
      await pumpEventQueue();
      // 120 bpm: a bar is 2 s, a beat 0.5 s; a little into beat 2
      _hear(d, out, 0.6);
      d.selectPart(chorus);
      // laid out from the next beat not yet rendered (0.4 s ahead: beat 4)
      expect(d.queuedPart, chorus);
      expect(d.playingPart, verse);
      _hear(d, out, 1.55);
      expect(d.playingPart, chorus, reason: 'on beat 4 of the same bar');
      expect(d.bar, 0, reason: 'in time: still bar 0');
      expect(d.queuedPart, isNull);
      _hear(d, out, 2.1);
      expect(d.bar, 1);
      expect(d.playingPart, chorus);
    });

    test('switch every 2 bars waits for the phrase', () async {
      final (_, d, out, _, _) = await _setUp();
      d.update((s) => s.switchBars = 2);
      final verse = _partIndex(d, DrumSection.verse);
      final chorus = _partIndex(d, DrumSection.chorus);
      d.selectPart(verse);
      d.start();
      await pumpEventQueue();
      _hear(d, out, 0.5);
      d.selectPart(chorus);
      expect(d.barsLeft, 2);
      _hear(d, out, 3.9);
      expect(d.playingPart, verse);
      _hear(d, out, 4.1);
      expect(d.playingPart, chorus);
    });

    test('a new song winds down over two bars, then stops and waits',
        () async {
      final (model, d, out, a, b) = await _setUp();
      d.update((s) => s.loudness = 0.9);
      d.start();
      await pumpEventQueue();
      _hear(d, out, 1.0);
      model.selectSong(b.id);
      expect(d.state, DrummerState.windingDown);
      expect(d.barsLeft, 3, reason: 'this bar, then two');
      _hear(d, out, 2.1);
      expect(d.state, DrummerState.windingDown);
      final wind = d.debugBars.where((x) => x.$4 > 0).toList();
      expect(wind.first.$1, 1);
      _hear(d, out, 5.9);
      expect(d.debugBars.where((x) => x.$4 == 2).single.$1, 2);
      expect(d.state, DrummerState.windingDown);
      _hear(d, out, 6.1);
      expect(d.state, DrummerState.stopped);
      // the last ring dies away, then the stream stops
      _hear(d, out, 8.5);
      expect(out.stops, 1);
      expect(d.playing, isFalse);
      // waiting on the new song with its own (here: last used) settings
      expect(d.parts.length, 1);
      expect(d.settings.loudness, 0.9);
      d.start();
      await pumpEventQueue();
      expect(d.state, DrummerState.playing);
      expect(d.bpm, 90);
      expect(out.starts, 2);
      expect(a.id, isNot(b.id));
    });

    test('settings are kept per song; a new one starts from the last used',
        () async {
      final (model, d, _, a, b) = await _setUp();
      d.update((s) => s
        ..loudness = 0.2
        ..muted = {DrumPiece.toms});
      d.setStyle('neo-soul');
      final saved = model.songById(a.id)!.extra['drums'] as Map;
      expect(saved['loudness'], 0.2);
      expect(saved['style'], 'neo-soul');
      model.selectSong(b.id);
      expect(d.settings.loudness, 0.2, reason: 'the last used');
      expect(d.settings.styleId, 'neo-soul');
      expect(model.songById(b.id)!.extra['drums'], isNull);
      d.update((s) => s.loudness = 0.9);
      d.setStyle('trap');
      model.selectSong(a.id);
      expect(d.settings.loudness, 0.2);
      expect(d.settings.styleId, 'neo-soul');
      expect(d.settings.muted, {DrumPiece.toms});
      model.selectSong(b.id);
      expect(d.settings.loudness, 0.9);
      expect(d.settings.styleId, 'trap');
    });

    test('a style picks its kit unless one was chosen by hand', () async {
      final (_, d, _, _, _) = await _setUp();
      d.setStyle('hip-hop');
      expect(d.settings.kitId, '808');
      expect(d.settings.kitChosen, isFalse);
      d.setStyle('swing-jazz');
      expect(d.settings.kitId, 'speakeasy');
      d.setKit('after-party');
      expect(d.settings.kitChosen, isTrue);
      d.setStyle('pop-rock');
      expect(d.settings.kitId, 'after-party');
      d.setKit('socal'); // the style's own kit: following again
      expect(d.settings.kitChosen, isFalse);
      d.setStyle('songwriter');
      expect(d.settings.kitId, 'bluebird');
      for (final st in d.styles) {
        expect(d.kits.map((k) => k.id), contains(st.kitId));
      }
      expect(d.kits.length, lessThanOrEqualTo(6));
    });

    test('settings survive JSON', () {
      final s = DrumSettings(
        styleId: 'brushes',
        kitId: '808',
        kitChosen: true,
        complexity: 0.123,
        muted: {DrumPiece.cymbals},
        switchBars: 4,
        timeFeel: DrumTimeFeel.double,
        snare: DrumSnare.rimshot,
        sectionOverrides: {2: DrumSection.bridge},
        countIn: true,
      );
      final back = drumSettingsFromJson(drumSettingsToJson(s));
      expect(drumSettingsToJson(back), drumSettingsToJson(s));
      expect(back.sectionOverrides, {2: DrumSection.bridge});
      expect(drumSettingsFromJson({'style': 'nope'}).styleId, 'pop-rock');
    });

    test('section overrides change the parts', () async {
      final (_, d, _, _, _) = await _setUp();
      final chorus = _partIndex(d, DrumSection.chorus);
      d.update((s) => s.sectionOverrides = {chorus: DrumSection.breakdown});
      expect(d.parts[chorus].section, DrumSection.breakdown);
      expect(d.parts[chorus].match, DrumMatch.user);
    });

    test('count-in clicks first, then the groove with a crash', () async {
      final (_, d, out, _, _) = await _setUp();
      d.update((s) => s.countIn = true);
      d.start();
      await pumpEventQueue();
      _hear(d, out, 2.5);
      expect(d.debugBars.first.$1, 0);
      expect(d.bar, 1);
    });
  });

  group('sound', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('the bundled packs load', () async {
      for (final kit in ['socal', 'bluebird', 'speakeasy', 'perc']) {
        final data = await rootBundle.load('assets/drums/$kit.drk');
        final sounds = readPack(data, 44100);
        expect(sounds, isNotEmpty, reason: kit);
        for (final list in sounds.values) {
          for (final s in list) {
            expect(s.data.length, greaterThan(100));
            final peak = s.data.map((x) => x.abs()).reduce((a, b) => a > b ? a : b);
            expect(peak, inInclusiveRange(0.01, 1.0));
          }
        }
        if (kit != 'perc') {
          for (final d in [Drum.kick, Drum.snare, Drum.hatClosed, Drum.crash, Drum.ride, Drum.tomFloor]) {
            expect(sounds[d], isNotNull, reason: '$kit $d');
          }
        }
      }
      final speakeasy = readPack(await rootBundle.load('assets/drums/speakeasy.drk'), 8000);
      expect(speakeasy[Drum.brushSweep], isNotNull);
    });

    test('the electronic kits are synthesised, every piece', () {
      for (final id in ['808', 'after-party']) {
        final kit = KitSounds(22050, synthKit(id, 22050));
        for (final d in Drum.values) {
          final s = kit.pick(d, 100);
          expect(s, isNotNull, reason: '$id $d');
          final peak = s!.$1.map((x) => x.abs()).reduce((a, b) => a > b ? a : b);
          expect(peak, greaterThan(0.01), reason: '$id $d');
          expect(s.$1.every((x) => x.isFinite), isTrue);
        }
      }
    });

    test('a groove mixes into a stream that is loud enough and does not clip',
        () async {
      final (_, _, _, _, _) = await _setUp();
      for (final kitId in ['socal', '808']) {
        final model = PresenterModel();
        await model.load();
        model.addOrUpdate(Song(title: 'T', raw: _song, tempo: '100'));
        model.selectSong(model.songs.last.id);
        final out = _FakeOutput();
        final d = DrummerController(model, output: out, autoPump: false);
        addTearDown(d.dispose);
        d.setKit(kitId);
        d.update((s) => s.loudness = 1);
        d.start();
        for (var i = 0; i < 50 && d.debugBars.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        _hear(d, out, 6);
        expect(out.written, greaterThan(6 * 8000));
        expect(out.peak, greaterThan(0.2), reason: kitId);
        expect(out.peak, lessThanOrEqualTo(1.0), reason: kitId);
      }
    });
  });
}
