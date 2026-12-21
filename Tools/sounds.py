#!/usr/bin/env python3
"""Makes every sound in the show from scratch. Needs numpy, scipy and ffmpeg.

    python3 Tools/sounds.py [names to redo...]

To use a recording instead, drop it in DraftNight/Audio under the same name as an .m4a.
"""
import subprocess, sys, tempfile
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy.signal import fftconvolve, butter, sosfilt

SR = 44100; OUT = Path(__file__).resolve().parent.parent / "DraftNight" / "Audio"; R = np.random.default_rng(7)
NOTE = {n: i for i, n in enumerate(["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"])}
hz = lambda n: 440 * 2 ** ((NOTE[n[:-1]] + 12 * (int(n[-1]) + 1) - 69) / 12)
T = lambda d: np.arange(int(d * SR)) / SR
def env(t, d, a, r, s=.8, k=3): return np.minimum(1, t / a) * np.where(t < a, 1, s + (1 - s) * np.exp(-(t - a) * k)) * np.clip((d - t) / r, 0, 1)
def band(x, lo, hi): return sosfilt(butter(2, [lo, hi], "band", fs=SR, output="sos"), x)
def low(x, f): return sosfilt(butter(2, f, "low", fs=SR, output="sos"), x)

def brass(note, d, a=.035, loud=1.0, r=.12):
    """Two detuned players a side. Harmonics come in as the note gets louder, which is what makes it brass."""
    t = T(d); f0 = hz(note); e = env(t, d, a, r); out = np.zeros((len(t), 2))
    for det, pan in ((-.0022, .25), (.0017, .4), (-.0009, .62), (.0026, .78)):
        vib = 1 + .0025 * np.sin(2 * np.pi * 5.1 * t + pan * 9) * np.clip((t - .35) * 3, 0, 1)
        ph = 2 * np.pi * np.cumsum(f0 * (1 + det) * vib * (1 - .012 * np.exp(-t * 45))) / SR
        x = sum(np.sin(h * ph + h * pan) / h ** .82 * np.exp(-h * f0 / (900 + 3600 * e ** 1.6)) for h in range(1, 19) if h * f0 < 15000)
        out += (x * e)[:, None] * [1 - pan, pan]
    return out * loud * .2
def drum(f, d=1.3, loud=1.0):
    t = T(d); p = 2 * np.pi * np.cumsum(f * (1 + .55 * np.exp(-t * 38))) / SR
    x = np.sin(p) * np.exp(-t * 3.6) + .4 * np.sin(1.5 * p) * np.exp(-t * 7) + low(R.standard_normal(len(t)), 1500) * np.exp(-t * 55) * .9
    return np.repeat(x[:, None], 2, 1) * loud * .62
def crash(d=1.8, loud=1.0):
    t = T(d); return np.stack([band(R.standard_normal(len(t)), 3200, 13500) for _ in "lr"], 1) * (np.exp(-t * 2.9) * np.minimum(1, t / .004) * np.clip((d - t) / .6, 0, 1))[:, None] * loud * .3
def sweep(d, up=True, loud=1.0):
    t = T(d); n = R.standard_normal(len(t)); k = t / d if up else 1 - t / d; out = np.zeros(len(t))
    for i, (lo, hi) in enumerate([(200, 600), (600, 1500), (1500, 3500), (3500, 8000)]): out += band(n, lo, hi) * np.exp(-((k - (i + .6) / 4) * 3.4) ** 2)
    pan = .25 + .5 * t / d; e = np.sin(np.pi * np.clip(t / d, 0, 1)) ** 1.4
    return np.stack([out * e * (1 - pan), out * e * pan], 1) * loud * 1.1
def bell(note, d=1.6, loud=1.0):
    t = T(d); f = hz(note); x = sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t * k) for m, a, k in ((1, 1, 2.6), (2.0, .5, 4), (3.01, .28, 6), (4.2, .16, 9), (5.4, .1, 13)))
    return np.repeat((x * np.minimum(1, t / .003))[:, None], 2, 1) * loud * .3
def mix(d, *parts):
    out = np.zeros((int(d * SR), 2))
    for at, x in parts: i = int(at * SR); x = x[: len(out) - i]; out[i : i + len(x)] += x
    return out
def chord(notes, d, loud=1.0, a=.035, r=.12): return sum(brass(n, d, a, loud, r) for n in notes.split())
def hall(x, wet=.22, size=1.3):
    t = T(size); ir = np.stack([low(R.standard_normal(len(t)), 5200) * np.exp(-t * 5.2 / size) for _ in "lr"], 1); ir /= np.sqrt((ir ** 2).sum(0))
    w = np.stack([fftconvolve(x[:, c], ir[:, c])[: len(x)] for c in (0, 1)], 1); return x + wet * w
def hit(low_note=55, loud=1.0): return mix(1.8, (0, drum(low_note, 1.6, loud)), (0, crash(1.8, .75 * loud)))

# A little theme of its own: up a fourth, a step, then home. Everything else borrows from it.
SOUNDS = {
    "open": lambda: hall(mix(4.8, (0, sweep(.8)), (.72, drum(62, 1, .7)), (.72, chord("C4 F4", .2, .8)), (.94, chord("C4 F4", .2, .8)), (1.16, chord("Eb4 Bb4", .42, .9)), (1.16, drum(62, 1, .7)),
                                  (1.6, chord("Eb4 Ab4 C5", .5, .9)), (2.12, chord("F3 C4 F4 A4 C5 F5", 2.1, .8, .03, .9)), (2.12, hit(43, 1)), (2.12, brass("F2", 2.1, .03, 1.1, .9)))),
    "onclock": lambda: hall(mix(2.3, (0, sweep(.55)), (.42, hit(49, .8)), (.42, chord("F3 C4 F4", .2, .8)), (.66, chord("Ab3 Eb4 Ab4 C5", .85, .75, .03, .45)), (.66, drum(58, 1, .5)))),
    "pickin": lambda: hall(mix(2.3, (0, bell("C6", 1.5, .8)), (.17, bell("F6", 1.8, .9)), (.25, sweep(1.65, True, .8)), *[(1.0 + i * .075, drum(82, .35, .10 + i * .028)) for i in range(12)]), .3),
    "reveal": lambda: hall(mix(2.6, (0, hit(41, 1.1)), (0, chord("F3 C4 F4 A4 C5", 1.0, .75, .02, .55)), (0, brass("F2", 1.1, .02, 1.1, .6)))),
    "round": lambda: hall(mix(2.9, (0, sweep(.5)), (.4, chord("Bb3 F4 Bb4", .26, .8)), (.4, drum(58, 1, .6)), (.7, chord("C4 G4 C5", .26, .8)), (1.0, chord("F3 C4 F4 A4", 1.2, .8, .03, .6)), (1.0, hit(43, .75)))),
    "vote": lambda: hall(mix(3.2, (0, sweep(.7, True, .7)), (.5, chord("F3 C4", 1.9, .6, .3, .8)), (.85, chord("F4 A4", 1.55, .6, .3, .8)), (1.2, chord("C5", 1.2, .7, .25, .8)), (.5, drum(43, 1.5, .6))), .3),
    "champ": lambda: hall(mix(7.2, (0, sweep(.7)), (.6, chord("C4 F4", .17, .9)), (.8, chord("C4 F4", .17, .9)), (1.0, chord("C4 F4 A4", .5, .9)), (1.0, drum(43, 1, .8)), (1.52, chord("D4 Bb4", .3, .9)), (1.84, chord("Eb4 Bb4 C5", .3, .9)),
                                   (2.16, chord("Bb3 F4 Bb4 D5", .92, .85)), (2.16, hit(58, .8)), (3.1, chord("C4 G4 C5 E5", .92, .85)), (3.1, hit(65, .8)), (4.04, chord("F3 C4 F4 A4 C5 F5", 2.6, .85, .03, 1.3)), (4.04, brass("F2", 2.6, .03, 1.2, 1.3)), (4.04, hit(43, 1.15)), (4.5, drum(43, 1, .5)), (4.96, drum(43, 1, .6)), (5.42, hit(43, .7)))),
    "snap": lambda: hall(mix(.8, (0, drum(70, .5, .8)), (0, chord("F3 C4", .16, .7, .01, .08)), (0, crash(.5, .25))), .16, .7),
    "grade": lambda: hall(mix(1.7, (0, hit(49, .8)), (0, chord("F3 C4 F4", .5, .6, .015, .3)), (.02, bell("F5", 1.2, .5)))),
    "aplus": lambda: hall(mix(2.8, (0, hit(43, 1)), (0, chord("F3 C4 F4 A4 C5", 1.1, .7, .02, .6)), *[(.06 + i * .075, bell(n, 1.5, .55)) for i, n in enumerate("F5 A5 C6 F6 A6 C7".split())])),
    "roll": lambda: hall(mix(9.5, *[(i * .055, drum(96 + (i % 2) * 5, .3, min(.5, .1 + i * .0026) * (1 + .18 * (i % 3 == 0)))) for i in range(168)]), .3),
    "count": lambda: hall(mix(.9, (0, drum(58, .7, .9)), (0, bell("C6", .6, .5)), (0, chord("F3 C4", .18, .5, .01, .1))), .16, .7),
    # Breaking news: three quick stabs, then the hit as the TV slams "Trade" down.
    "trade": lambda: hall(mix(2.9, (0, sweep(.4)), (.3, chord("C4 G4 C5", .12, .95, .008, .05)), (.44, chord("C4 G4 C5", .12, .95, .008, .05)), (.58, chord("C#4 Ab4 C#5", .14, 1, .008, .06)), (.82, hit(45, 1.05)),
                                 (.82, chord("F3 C4 F4 Ab4 C5", 1.4, .85, .02, .8)), (.82, brass("F2", 1.4, .02, 1.1, .8)), (1.5, bell("C6", .8, .45)), (1.64, bell("C6", .8, .35)))),
    # Sniped: a crack, and a thud.
    "snipe": lambda: hall(mix(1.3, (0, sweep(.28, False, .7)), (.24, np.repeat((band(R.standard_normal(int(.3 * SR)), 1800, 9000) * np.exp(-T(.3) * 48) * 1.4)[:, None], 2, 1)), (.24, drum(38, 1, 1)), (.24, chord("F#2 C3", .3, .7, .005, .2))), .2, .8),
    "join": lambda: hall(mix(.9, (0, bell("F5", .5, .5)), (.09, bell("C6", .7, .6))), .18, .6),
    "tick": lambda: mix(.16, (0, np.repeat((band(R.standard_normal(int(.16 * SR)), 1800, 5200) * np.exp(-T(.16) * 90) * 1.2 + np.sin(2 * np.pi * 1250 * T(.16)) * np.exp(-T(.16) * 60) * .5)[:, None], 2, 1))),
    "buzzer": lambda: hall(mix(1.2, (0, chord("F2 F#2 C3", .75, 1.3, .01, .08))), .12, .6),
}
PEAK = {"reveal": .92, "champ": .9, "open": .86, "onclock": .7, "pickin": .62, "round": .74, "vote": .66, "snap": .5, "grade": .7, "aplus": .82, "roll": .42, "count": .66, "trade": .9, "snipe": .78, "join": .36, "tick": .4, "buzzer": .6}
if __name__ == "__main__":
    for name, make in SOUNDS.items():
        if sys.argv[1:] and name not in sys.argv[1:]: continue
        x = make(); x = np.tanh(x / np.abs(x).max() * 1.5) ; x *= PEAK[name] / np.abs(x).max(); f = int(.03 * SR) if len(x) > SR * .3 else 40; x[-f:] *= np.linspace(1, 0, f)[:, None]
        with tempfile.NamedTemporaryFile(suffix=".wav") as w:
            wavfile.write(w.name, SR, (x * 32767).astype(np.int16)); subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", w.name, "-c:a", "aac", "-b:a", "160k", str(OUT / f"{name}.m4a")], check=True)
        print(f"{name:8} {len(x) / SR:4.1f}s  peak {np.abs(x).max():.2f}  loudness {20 * np.log10(np.sqrt((x ** 2).mean())):.1f} dB")
