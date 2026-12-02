"""Generates the sound design (music bed + UI SFX) for the addon tutorial video.
Timings match the timeline in addon_tutorial.html. Output: 48 kHz stereo WAV."""
import sys, wave
import numpy as np

SR, DUR = 48000, 41.2
OFF = 13.2   # manual (method 2) section offset
N = int(SR * DUR)
rng = np.random.default_rng(7)
L = np.zeros(N); R = np.zeros(N)

def add(sig, t, gain=1.0, pan=0.0):
    i = int(t * SR); j = min(N, i + len(sig)); sig = sig[: j - i] * gain
    L[i:j] += sig * np.sqrt((1 - pan) / 2) * 1.414; R[i:j] += sig * np.sqrt((1 + pan) / 2) * 1.414

def lowpass(x, fc):
    a = np.exp(-2 * np.pi * fc / SR); y = np.zeros_like(x); s = 0.0
    for i, v in enumerate(x): s = (1 - a) * v + a * s; y[i] = s
    return y

def env(n, att, rel):
    e = np.ones(n); a = int(att * SR); r = int(rel * SR)
    if a: e[:a] = np.linspace(0, 1, a)
    if r: e[-r:] *= np.linspace(1, 0, r)
    return e

f = lambda m: 440 * 2 ** ((m - 69) / 12)

# ---- Music bed: warm pad + soft pluck arpeggio, Cmaj9 – Am9 – Fmaj7 – G6 ----
chords = [[48, 55, 59, 62, 64], [45, 52, 55, 59, 64], [41, 48, 52, 55, 60], [43, 50, 55, 59, 64]]
bar = 3.5
t_all = np.arange(N) / SR
pad = np.zeros(N)
for k in range(int(DUR / bar) + 1):
    ch = chords[k % 4]; st = k * bar; n = int((bar + 1.2) * SR)
    tt = np.arange(n) / SR; seg = np.zeros(n)
    for m in ch:
        for det in (-0.08, 0.08):
            seg += np.sin(2 * np.pi * f(m + det) * tt) * 0.6 + 0.25 * np.sin(2 * np.pi * 2 * f(m + det) * tt)
    seg += 0.8 * np.sin(2 * np.pi * f(ch[0] - 12) * tt)
    seg *= env(n, 0.9, 1.4) * 0.018
    i = int(st * SR); j = min(N, i + n); pad[i:j] += seg[: j - i]
pad = lowpass(pad, 1400)
L += pad; R += pad
# pluck arpeggio (8th notes at 0.4375 s)
step = bar / 8
for k in range(int(DUR / step)):
    t0 = k * step
    if t0 < 2.4 or t0 > 25.2 + OFF: continue
    ch = chords[int(t0 // bar) % 4]; m = ch[[1, 2, 3, 4, 3, 2, 4, 3][k % 8]] + 12
    n = int(0.9 * SR); tt = np.arange(n) / SR
    s = (np.sin(2 * np.pi * f(m) * tt) + 0.3 * np.sin(2 * np.pi * 2 * f(m) * tt)) * np.exp(-tt * 6)
    add(s, t0, 0.035, pan=0.35 if k % 2 else -0.35)
music_env = np.clip(t_all / 1.5, 0, 1) * np.clip((DUR - t_all) / 2.5, 0, 1)
L *= music_env; R *= music_env

# ---- SFX ----
def click():
    n = int(0.06 * SR); tt = np.arange(n) / SR
    s = np.sin(2 * np.pi * 1900 * tt) * np.exp(-tt * 90) + 0.5 * rng.standard_normal(n) * np.exp(-tt * 250)
    return s
def whoosh(d=0.45):
    n = int(d * SR); x = rng.standard_normal(n); tt = np.linspace(0, 1, n)
    y = lowpass(x, 2500) - lowpass(x, 300)
    return y * np.sin(np.pi * tt) ** 2
def key():
    n = int(0.03 * SR); tt = np.arange(n) / SR
    return (rng.standard_normal(n) * np.exp(-tt * 300) + 0.4 * np.sin(2 * np.pi * 3200 * tt) * np.exp(-tt * 200))
def bell(m, d=1.6):
    n = int(d * SR); tt = np.arange(n) / SR
    return (np.sin(2 * np.pi * f(m) * tt) + 0.4 * np.sin(2 * np.pi * 2.76 * f(m) * tt) * np.exp(-tt * 4)) * np.exp(-tt * 3)

# method 1 (OLibrary deep link)
for t in [6.1, 8.5, 11.7]:
    add(click(), t, 0.22)
for t, g in [(2.05, 0.10), (6.25, 0.06), (9.15, 0.10), (9.8, 0.06), (13.4, 0.10)]:
    add(whoosh(), t, g)
for k, m in enumerate([84, 88, 91]):
    add(bell(m), 12.0 + k * 0.08, 0.05)
# method 2 (manual, shifted by OFF)
for t in [4.4, 7.4, 10.1, 12.8, 15.0, 19.5, 22.2]:
    add(click(), t + OFF, 0.22)
for t, g in [(4.6, 0.07), (7.55, 0.09), (10.3, 0.06), (13.0, 0.06), (19.55, 0.06), (22.35, 0.06), (24.85, 0.10)]:
    add(whoosh(), t + OFF, g)
url_len = 36
for c in range(url_len):
    add(key(), OFF + 15.4 + (18.1 - 15.4) * c / url_len + rng.uniform(0, 0.02), 0.07, pan=rng.uniform(-0.2, 0.2))
for k, m in enumerate([84, 88, 91, 96]):           # success chime
    add(bell(m), OFF + 19.9 + k * 0.08, 0.06)
for k, m in enumerate([72, 79, 84]):               # outro chime
    add(bell(m, 2.5), OFF + 25.05 + k * 0.12, 0.07)

mix = np.stack([L, R], 1)
mix /= max(1e-9, np.abs(mix).max()) / 0.85
out = sys.argv[1] if len(sys.argv) > 1 else "sound.wav"
with wave.open(out, "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((mix * 32767).astype("<i2").tobytes())
print("wrote", out)
