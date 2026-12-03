#!/usr/bin/env python3
"""Builds the drummer's acoustic kit packs (assets/drums/*.drk) from the
open-licence recordings in Bramble Studio's sound library
(~/.local/share/bramble-studio/sounds, or the folder given as argument 1):

  socal      DRSKit 2.1 (DrumGizmo team, Jes Eiler / DRSDrums), CC-BY 4.0
  bluebird   Salamander Drumkit (Alexander Holm), CC BY-SA 3.0
  speakeasy  Virtuosity Drums 0.925 (Versilian Studios, Karoryfer), CC0,
             with DRSKit's brushes (CC-BY 4.0)
  cajon      the VCSL cajon (Versilian Studios), CC0
  perc       hand percussion from Virtuosity Drums / VSCO 2 (CC0) and a clap
             from VCSL (CC0), shared by every kit

Each hit is trimmed, faded, made mono at 32 kHz and stored as 16-bit PCM
(lib/drummer/kit_sounds.dart reads it; 8-bit mu-law made quiet tails, ghost
notes and brushes gritty). Needs ffmpeg.

Pack format (little endian): b'DRK2', u16 count, then per sound:
  u8 name length, name (ASCII, a Drum enum name), u8 level (velocity the
  layer was played at, 1..127), u32 rate, u32 frames, frames x i16 PCM.
(DRK1, the old format, had one mu-law byte per frame.)
"""
import os
import re
import struct
import subprocess
import sys

import numpy as np

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser(
    '~/.local/share/bramble-studio/sounds')
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'drums')
RATE = 32000

# Longest kept, in seconds.
LENGTH = {
    'kick': 0.55, 'snare': 0.6, 'sideStick': 0.3, 'rimshot': 0.6,
    'brushTap': 0.45, 'brushSweep': 1.4, 'hatClosed': 0.22, 'hatPedal': 0.25,
    'hatHalf': 0.5, 'hatOpen': 1.0, 'ride': 1.6, 'rideBell': 1.4,
    'crash': 2.2, 'crash2': 2.0, 'tomHigh': 0.7, 'tomMid': 0.75,
    'tomFloor': 0.9, 'tambourine': 0.45, 'shaker': 0.25, 'cowbell': 0.4,
    'handClap': 0.35, 'tap': 0.3,
}


def parse_sfz(path):
    regions, cur = [], None
    for line in open(path, encoding='utf-8'):
        line = line.split('//')[0].strip()
        if not line:
            continue
        if line.startswith('<region>'):
            cur = {}
            regions.append(cur)
            line = line[len('<region>'):]
        elif line.startswith('<'):
            cur = None
            continue
        if cur is None:
            continue
        for k, v in re.findall(r'(\w+)=(\S+)', line):
            cur[k] = v
    return regions


def pick(regions, note, vel, take):
    """The region for a note at a velocity; take 0 / 1 = round robin."""
    hits = []
    for r in regions:
        lo = int(r.get('lokey', r.get('key', -1)))
        hi = int(r.get('hikey', r.get('key', -1)))
        if not lo <= note <= hi:
            continue
        if not int(r.get('lovel', 1)) <= vel <= int(r.get('hivel', 127)):
            continue
        hits.append(r)
    hits.sort(key=lambda r: float(r.get('lorand', 0)))
    if not hits:
        raise SystemExit(f'no region for note {note} vel {vel}')
    r = hits[take % len(hits)]
    return r['sample'], float(r.get('volume', 0))


def decode(path):
    raw = subprocess.run(
        ['ffmpeg', '-v', 'error', '-i', path, '-ac', '1', '-ar', str(RATE),
         '-f', 'f32le', '-'], check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


def trim(x, seconds):
    x = x[:int(seconds * RATE)]
    peak = np.max(np.abs(x))
    if peak < 0.01:
        raise SystemExit('a silent recording (pick another take)')
    # cut the quiet tail (under -48 dB of the peak)
    loud = np.nonzero(np.abs(x) > peak * 0.004)[0]
    if len(loud):
        x = x[:min(len(x), loud[-1] + int(0.01 * RATE))]
    fade = max(int(0.02 * RATE), len(x) // 6)
    fade = min(fade, len(x))
    x[-fade:] *= np.linspace(1, 0, fade) ** 2
    return x


def pcm16(x):
    return (np.clip(x, -1, 1) * 32767).round().astype('<i2')


def write_pack(name, sounds):
    """sounds: [(drum, level, samples)]; each drum normalised so its loudest
    layer peaks at 0.9 (layers keep their own levels)."""
    peaks = {}
    for drum, _, x in sounds:
        peaks[drum] = max(peaks.get(drum, 0), float(np.max(np.abs(x))))
    out = bytearray(b'DRK2')
    out += struct.pack('<H', len(sounds))
    for drum, level, x in sounds:
        x = x * (0.9 / (peaks[drum] or 1))
        d = drum.encode()
        out += struct.pack('<B', len(d)) + d
        out += struct.pack('<BII', level, RATE, len(x))
        out += pcm16(x).tobytes()
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, f'{name}.drk')
    open(path, 'wb').write(out)
    print(f'{path}: {len(sounds)} sounds, {len(out) / 1024:.0f} KB')


def sfz_kit(sfz, spec):
    regions = parse_sfz(os.path.join(ROOT, 'sfz', sfz))
    sounds = []
    for drum, note, layers in spec:
        for level, vel, takes in layers:
            for t in range(takes):
                if isinstance(note, str):
                    sample, gain = note, 0.0
                else:
                    sample, gain = pick(regions, note, vel, t)
                x = decode(os.path.join(ROOT, sample)) * 10 ** (gain / 20)
                x = trim(x, LENGTH[drum])
                if drum == 'brushSweep':
                    # a swell, not a scrape: it starts mid-stroke, so fade it
                    # in (the groove overlaps one every two beats)
                    n = min(len(x), int(0.18 * RATE))
                    x[:n] *= (0.5 - 0.5 * np.cos(np.linspace(0, np.pi, n)))
                sounds.append((drum, level, x))
    return sounds


# (drum, GM note, [(level, velocity to pick, takes)])
ACOUSTIC = [
    ('kick', 36, [(60, 60, 1), (112, 112, 2)]),
    ('snare', 38, [(30, 30, 1), (72, 72, 1), (115, 115, 2)]),
    ('sideStick', 37, [(100, 100, 1)]),
    ('rimshot', 40, [(110, 110, 1)]),
    ('hatClosed', 42, [(60, 60, 1), (105, 105, 2)]),
    ('hatPedal', 44, [(90, 90, 1)]),
    ('hatHalf', 33, [(100, 100, 1)]),
    ('hatOpen', 46, [(100, 100, 1)]),
    ('ride', 51, [(100, 100, 1)]),
    ('rideBell', 53, [(105, 105, 1)]),
    ('crash', 49, [(110, 110, 1)]),
    ('tomHigh', 48, [(105, 105, 1)]),
    ('tomMid', 45, [(105, 105, 1)]),
    ('tomFloor', 41, [(105, 105, 1)]),
]


def socal():
    write_pack('socal', sfz_kit('drums-modern.sfz', ACOUSTIC))


def speakeasy():
    spec = [s for s in ACOUSTIC if s[0] != 'snare'] + [
        ('snare', 38, [(30, 30, 1), (72, 72, 1), (112, 112, 1)]),
    ]
    sounds = sfz_kit('drums-vintage.sfz', spec)
    sounds += sfz_kit('drums-brush.sfz', [
        ('brushTap', 38, [(55, 55, 1), (100, 100, 1)]),
        ('brushSweep', 'samples/drums-brush/snare_sweep_01.flac',
         [(80, 0, 1)]),
    ])
    write_pack('speakeasy', sounds)


def bluebird():
    d = os.path.join(ROOT, 'samples', 'drums-salamander')
    spec = [
        ('kick', [(60, 'kick_OH_P_2'), (112, 'kick_OH_FF_1'),
                  (112, 'kick_OH_FF_2')]),
        ('snare', [(30, 'snare_OH_Ghost_1'), (72, 'snare_OH_MP_1'),
                   (115, 'snare_OH_FF_1'), (115, 'snare_OH_FF_2')]),
        ('sideStick', [(100, 'snareStick_OH_F_1')]),
        ('rimshot', [(110, 'snare2_OH_FF_1')]),
        ('hatClosed', [(60, 'hihatClosed_OH_P_1'), (105, 'hihatClosed_OH_F_1'),
                       (105, 'hihatClosed_OH_F_2')]),
        ('hatPedal', [(90, 'hihatFoot_OH_MP_1')]),
        ('hatHalf', [(100, 'hihatSemiOpen4_OH_F_1')]),
        ('hatOpen', [(100, 'hihatOpen_OH_F_1')]),
        ('ride', [(100, 'ride2_OH_MP_1')]),
        ('rideBell', [(105, 'ride1Bell_OH_F_1')]),
        ('crash', [(110, 'crash1_OH_FF_1')]),
        ('tomHigh', [(105, 'hiTom_OH_F_1')]),
        ('tomMid', [(105, 'hiTom_OH_FF_2')]),
        ('tomFloor', [(105, 'loTom_OH_FF_1')]),
    ]
    sounds = []
    for drum, layers in spec:
        for level, f in layers:
            x = decode(os.path.join(d, f + '.flac'))
            sounds.append((drum, level, trim(x, LENGTH[drum])))
    write_pack('bluebird', sounds)


def perc():
    d = os.path.join(ROOT, 'samples')
    spec = [
        ('tambourine', [(100, 'perc/tambourine_05')]),
        ('shaker', [(70, 'perc/shaker_d_03'), (95, 'perc/shaker_u_05')]),
        ('cowbell', [(100, 'perc/cowbell_06')]),
        ('handClap', [(100, 'claps/Clap_rr1')]),
    ]
    sounds = []
    for drum, layers in spec:
        for level, f in layers:
            x = decode(os.path.join(d, f + '.flac'))
            sounds.append((drum, level, trim(x, LENGTH[drum])))
    write_pack('perc', sounds)


def cajon():
    """VCSL cajon (CC0): hit3 the bass (deepest), hit1 the slap
    (brightest), hit2 the open tone (soft taps and the backbeat tone)."""
    d = os.path.join(ROOT, 'samples', 'cajon')
    spec = [
        ('kick', [(50, 'Cajon_hit3_p_rr1'), (85, 'Cajon_hit3_mp_rr1'),
                  (115, 'Cajon_hit3_f_rr1'), (115, 'Cajon_hit3_f_rr2')]),
        ('snare', [(60, 'Cajon_hit1_mp_rr1'), (95, 'Cajon_hit1_f_rr1'),
                   (95, 'Cajon_hit1_f_rr2'), (122, 'Cajon_hit1_fff_rr1')]),
        ('sideStick', [(100, 'Cajon_hit2_f_rr1')]),
        ('tap', [(40, 'Cajon_hit2_pp_rr1'), (40, 'Cajon_hit2_pp_rr2'),
                 (75, 'Cajon_hit2_mp_rr1')]),
    ]
    sounds = []
    for drum, layers in spec:
        for level, f in layers:
            x = decode(os.path.join(d, f + '.flac'))
            sounds.append((drum, level, trim(x, LENGTH.get(drum, 0.4))))
    write_pack('cajon', sounds)


if __name__ == '__main__':
    only = sys.argv[2:]
    for make in [socal, bluebird, speakeasy, perc, cajon]:
        if not only or make.__name__ in only:
            make()
