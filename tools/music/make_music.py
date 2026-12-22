#!/usr/bin/env python3
"""Muzyka i kilka dźwięków "Pod Chorągwią", w całości policzone z kodu (własna kompozycja,
bez próbek i cudzych melodii). Uruchom: python3 tools/music/make_music.py  (numpy + ffmpeg).
Wynik: assets/music/*.ogg. Pętle mają ogony dźwięków zawinięte na początek, więc nie klikają."""
import numpy as np, subprocess, os, sys
SR = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "music")
rng = np.random.default_rng(1648)
N = {n: i for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}

def hz(name):
    return 440.0 * 2 ** ((N[name[:-1]] + 12 * (int(name[-1]) + 1) - 69) / 12)

def pluck(f, dur, bright=1.0):            # lutnia / cymbały
    t = np.arange(int(SR * dur)) / SR
    y = np.zeros_like(t)
    for k in range(1, 13):
        if f * k * 1.01 > SR * 0.45: break
        fk = f * k * (1 + 0.00025 * k * k)
        y += np.sin(2 * np.pi * fk * t + k) * np.exp(-t * (1.6 + 1.1 * k / bright)) / k ** (1.25 / bright)
    return y * np.minimum(1, t / 0.003)

def fiddle(f, dur):                       # skrzypce / fidel
    t = np.arange(int(SR * dur)) / SR
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.6 * t) * np.minimum(1, t / 0.25)
    ph = 2 * np.pi * f * np.cumsum(vib) / SR
    y = sum(np.sin(k * ph) / k ** 1.1 * (1.35 if k in (3, 4, 7) else 1) for k in range(1, 11) if f * k < SR * 0.42)
    y += 0.05 * rng.standard_normal(len(t))
    env = np.minimum(1, t / 0.05) * np.minimum(1, (dur - t) / 0.08)
    return y * env * 0.45

def drone(f, dur):                        # lira korbowa
    t = np.arange(int(SR * dur)) / SR
    y = sum(np.sin(2 * np.pi * f * k * t * (1 + 0.0007 * d)) / k for k in range(1, 9) for d in (-1, 1))
    return y * (0.8 + 0.2 * np.sin(2 * np.pi * t * round(2.2 * dur) / dur)) * 0.3

def horn(f, dur):                         # róg / trąba
    t = np.arange(int(SR * dur)) / SR
    a = np.minimum(1, t / 0.07) * np.minimum(1, (dur - t) / 0.12)
    return sum(np.sin(2 * np.pi * f * k * t) * a ** (0.6 + 0.35 * k) / k ** 0.8 for k in range(1, 9) if f * k < SR * .42) * 0.4

def drum(f=70, dur=0.5, noise=0.25):      # bęben / kocioł
    t = np.arange(int(SR * dur)) / SR
    y = np.sin(2 * np.pi * (f * t + f * 0.09 * (1 - np.exp(-t * 28)) )) * np.exp(-t * 8)
    n = rng.standard_normal(len(t)); n = np.convolve(n, np.ones(6) / 6, "same")
    return y + noise * n * np.exp(-t * 45)

def snare(dur=0.16):
    t = np.arange(int(SR * dur)) / SR
    return rng.standard_normal(len(t)) * np.exp(-t * 30) * 0.4 + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 32) * 0.5

class Loop:
    def __init__(s, sec): s.b = np.zeros(int(SR * sec))
    def add(s, y, at, g=1.0):
        i = (int(at * SR) + np.arange(len(y))) % len(s.b)
        np.add.at(s.b, i, y * g)

def room(b, wet=0.22, loop=True):          # prosty pogłos (zawijany w pętli)
    out = b.copy()
    for d, g in ((0.031, .5), (0.047, .42), (0.071, .36), (0.113, .28), (0.173, .2), (0.241, .14)):
        r = np.roll(b, int(d * SR))
        if not loop: r[:int(d * SR)] = 0
        out += r * g * wet * 2
    return out

def save(name, b, peak=0.8, q=3):
    b = np.tanh(b / np.abs(b).max() * 1.25) ; b = b / np.abs(b).max() * peak
    raw = (b * 32767).astype("<i2").tobytes()
    p = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(q), "-map_metadata", "-1", "-fflags", "+bitexact", p], input=raw, check=True)
    print(name, round(len(b) / SR, 2), "s", os.path.getsize(p) // 1024, "kB")

# ---------- bitwa: 16 taktów 4/4, d-moll harmoniczny, 138/min ----------
Q = 60 / 138; BAR = 4 * Q; L = 16 * BAR
CH = [("D2", "D3 A3 D4 F4")] * 2 + [("A#1", "A#2 F3 A#3 D4"), ("A1", "A2 E3 A3 C#4")] + \
     [("D2", "D3 A3 D4 F4"), ("C2", "C3 G3 C4 E4"), ("A#1", "A#2 F3 A#3 D4"), ("A1", "A2 E3 A3 C#4")]
CH = CH * 2
d = Loop(L)
for b in range(16):
    t0 = b * BAR
    for beat, g, f in ((0, 1, 62), (0.75, .55, 78), (1.5, .75, 62), (2, .9, 62), (2.75, .5, 78), (3.5, .7, 70)):
        d.add(drum(f, .55), t0 + beat * Q, 1.15 * g)
    for i in range(8):
        d.add(snare(), t0 + (i * .5) * Q, (.42 if i % 4 == 2 else .14) * (1.2 if b % 4 == 3 and i > 4 else 1))
    if b % 4 == 3:
        for i in range(4): d.add(snare(), t0 + (3 + i / 4) * Q, .2 + .09 * i)
    root = hz(CH[b][0])
    for i in range(8):                     # basowy ostinat
        d.add(pluck(root * (2 if i % 4 == 3 else 1), .5, .8), t0 + i * .5 * Q, .55 if i % 2 == 0 else .36)
    for i in range(4):
        d.add(fiddle(root * 2, Q * .42), t0 + (i + .5) * Q, .22)
d.add(drone(hz("D2"), L), 0, .05)
save("battle_drums", room(d.b, .12))

m = Loop(L)
A = "D4:1 F4:.5 G4:.5 A4:1.5 A#4:.5|A4:.5 G4:.5 F4:.5 E4:.5 D4:2|D5:1 C5:.5 A#4:.5 A4:1 G4:1|A4:.5 G4:.5 F4:.5 E4:.5 C#4:1 E4:1"
B = "D5:1.5 E5:.5 F5:1 D5:1|E5:.5 D5:.5 C5:.5 G4:.5 C5:2|D5:.5 C5:.5 A#4:.5 A4:.5 G4:1 A#4:1|A4:1 C#5:1 E5:1 A4:1"
C = "F5:1 E5:.5 D5:.5 A4:1.5 D5:.5|F5:.5 E5:.5 D5:.5 E5:.5 F5:1 G5:1|F5:.5 D5:.5 A#4:.5 D5:.5 F5:1 D5:1|E5:.5 C#5:.5 A4:.5 C#5:.5 E5:1 A5:1"
D = "A5:1.5 G5:.5 F5:1 E5:1|G5:.5 E5:.5 C5:.5 E5:.5 G5:1 E5:1|F5:.5 D5:.5 A#4:.5 G4:.5 A#4:1 D5:1|C#5:.5 D5:.5 E5:.5 C#5:.5 A4:2"
bar = 0
for part in (A, B, C, D):
    for tact in part.split("|"):
        p = 0.0
        for tok in tact.split():
            n, l = tok.split(":"); l = float(l)
            m.add(fiddle(hz(n), l * Q * .95), bar * BAR + p * Q, .5)
            m.add(pluck(hz(n), .9, 1.6), bar * BAR + p * Q, .28)
            if bar >= 8: m.add(horn(hz(n) / 2, l * Q * .9), bar * BAR + p * Q, .3)
            p += l
        notes = CH[bar][1].split()
        for i in range(16):                # cymbały: szesnastki po akordzie
            m.add(pluck(hz(notes[[0, 2, 1, 3][i % 4]]) * 2, .35, 1.8), bar * BAR + i * Q / 4, .11 if i % 4 else .17)
        bar += 1
save("battle_melody", room(m.b, .2))

# ---------- mapa: spokojna lutnia, 3/4, 76/min, 24 takty ----------
Q = 60 / 76; BAR = 3 * Q; L = 24 * BAR
MC = "Dm Dm C C Dm Am A# A Dm F C Am A# F A A Dm C A# Am Gm A Dm Dm".split()
CN = {"Dm": "D3 A3 D4 F4", "C": "C3 G3 C4 E4", "Am": "A2 E3 A3 C4", "A#": "A#2 F3 A#3 D4", "A": "A2 E3 A3 C#4", "F": "F2 C3 F3 A3", "Gm": "G2 D3 G3 A#3"}
w = Loop(L)
for b, c in enumerate(MC):
    n = CN[c].split()
    for i, k in enumerate((0, 1, 2, 3, 2, 1)):
        w.add(pluck(hz(n[k]), 2.4, 1.0), (b * 3 + i * .5) * Q + rng.uniform(0, .012), .5 if i == 0 else .27)
    w.add(drone(hz(n[0]), BAR + .3) * np.hanning(int(SR * (BAR + .3))), b * BAR, .1)
MEL = ["A4:2 F4:1", "G4:.5 F4:.5 E4:1 D4:1", "E4:2 G4:1", "E4:3", "F4:1 A4:1 D5:1", "C5:1.5 A4:.5 E4:1", "F4:1 D4:1 F4:1", "E4:3",
       "", "A4:2 C5:1", "G4:2 E4:1", "A4:3", "D5:1.5 C5:.5 A#4:1", "A4:1 F4:1 C4:1", "C#4:1 E4:1 G4:1", "A4:3",
       "D5:2 A4:1", "C5:1 G4:1 E4:1", "F4:2 D4:1", "E4:3", "A#4:1 A4:1 G4:1", "E4:1.5 F4:.5 C#4:1", "D4:3", ""]
for b, tact in enumerate(MEL):
    p = 0.0
    for tok in tact.split():
        n, l = tok.split(":"); l = float(l)
        if 8 <= b < 16: w.add(fiddle(hz(n), l * Q * .97), (b * 3 + p) * Q, .17)
        else: w.add(pluck(hz(n) , 2.2, 1.5), (b * 3 + p) * Q, .5)
        p += l
save("map", room(w.b, .3), .7)

# ---------- fanfary ----------
def sting(notes, sec, drums):
    s = Loop(sec + 1.2)
    for at, chord, l in notes:
        for n in chord.split(): s.add(horn(hz(n), l), at, .4)
        s.add(pluck(hz(chord.split()[0]), 1.5, 1.5), at, .4)
    for at in drums: s.add(drum(60, .8), at, 1.1)
    b = room(s.b, .3, False); b[-SR // 2:] *= np.linspace(1, 0, SR // 2); return b
save("win", sting([(0, "D4 A4", .22), (.25, "D4 A4", .22), (.5, "F4 D5", .4), (1., "G4 E5", .4), (1.5, "D3 A4 D5 F#5", 1.9)], 3.6, (0, .25, .5, 1., 1.5, 1.75, 2.)))
save("lose", sting([(0, "D3 F4 A4", .9), (1., "C3 E4 G4", .9), (2., "A#2 D4 F4", 1.), (3.1, "A2 C#4 E4", 1.9)], 5.2, (0, 1., 2., 3.1)), .7)

# ---------- dźwięki szabli ----------
def t_(d): return np.arange(int(SR * d)) / SR
t = t_(.9); ring = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * dd) for f, dd in ((1870, 5), (2790, 6), (4230, 9), (5610, 13), (7350, 18)))
save("parry", ring * .5 + rng.standard_normal(len(t)) * np.exp(-t * 90) * 1.5, .9)
def noise_band(n, lo, hi):
    f = np.fft.rfft(rng.standard_normal(n)); fr = np.fft.rfftfreq(n, 1 / SR); f[(fr < lo) | (fr > hi)] = 0
    y = np.fft.irfft(f, n); return y / np.abs(y).max()
t = t_(.24); save("whoosh", noise_band(len(t), 500, 3200) * np.sin(np.pi * np.clip(t / .24, 0, 1)) ** 2, .5)
t = t_(.3); save("slice", noise_band(len(t), 1200, 9000) * np.exp(-t * 28) + 1.3 * np.sin(2 * np.pi * (95 * t - 60 * t * t)) * np.exp(-t * 16), .9)
t = t_(1.7); voices = np.zeros(len(t))
for i in range(16):                        # okrzyk gromady "hurra"
    f0 = rng.uniform(120, 235); st = rng.uniform(0, .14)
    tt = np.clip(t - st, 0, None); ph = 2 * np.pi * np.cumsum(f0 * (1 + .1 * np.minimum(1, tt / .3) - .12 * tt + .015 * np.sin(2 * np.pi * rng.uniform(4, 7) * t + i))) / SR
    v = sum(np.sin(k * ph) * np.exp(-((f0 * k - 720) / 420) ** 2) + .6 * np.sin(k * ph) * np.exp(-((f0 * k - 1250) / 350) ** 2) for k in range(1, 14))
    voices += v * np.minimum(1, tt / .06) * np.exp(-tt * 1.6)
save("cheer", room(voices + noise_band(len(t), 500, 2500) * .5 * np.exp(-t * 2), .3, False), .8)
