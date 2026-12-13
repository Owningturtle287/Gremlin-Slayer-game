"""Render 'Relay After Hours', a seamless stereo title cue, and menu switch sounds.

Run with Python, NumPy, SciPy and FFmpeg. All instruments and foley are synthesized.
"""
from pathlib import Path
import subprocess

import numpy as np
from scipy import signal

OUT = Path(__file__).resolve().parents[1] / "art/audio"
SR = 48000
TAU = 2 * np.pi
RNG = np.random.default_rng(3073)
LOOP = np.zeros((SR * 48, 2))


def clock(duration):
    return np.arange(round(SR * duration)) / SR


def air(t, lo, hi):
    sos = signal.butter(2, [lo, hi], fs=SR, btype="bandpass", output="sos")
    x = signal.sosfilt(sos, RNG.standard_normal(len(t)))
    return x / x.std()


def write(name, wave, rms, peak):
    wave *= min(rms / np.sqrt(np.mean(wave**2)), peak / np.max(abs(wave)))
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(SR),
                    "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "6",
                    str(OUT / (name + ".ogg"))], input=wave.astype("<f4").tobytes(), check=True)


def stereo(x, pan):
    return np.column_stack([x * np.sqrt(.5 - .5*pan), x * np.sqrt(.5 + .5*pan)])


def place(at, x, pan=0):
    # Wrap long decays and reversed swells across the loop point.
    start = round(at*SR) % len(LOOP)
    n = min(len(LOOP)-start, len(x))
    data = stereo(x, pan)
    LOOP[start:start+n] += data[:n]
    if n < len(data):
        LOOP[:len(data)-n] += data[n:]


def brass(hz, decay, strike=1):
    t = clock(decay)
    # Strike an inharmonic suspended rail. Higher modes die away first.
    x = .13 * air(t, 980, 8700) * np.exp(-t*108) * strike
    for partial, gain in [(1, 1), (1.007, .23), (2.67, .51), (4.16, .24), (6.53, .16), (8.9, .06)]:
        x += gain * np.sin(TAU*hz*partial*t) * np.exp(-t*(6 + 1.56*partial)/decay)
    return x * np.minimum(t/.002, 1) * np.minimum((decay-t)/.022, 1)


def bow(at, hz, length, strength, pan, bend):
    t = clock(length)
    u = t/length
    pressure = np.sin(np.pi*u)**1.45 * (1 + .13*np.sin(19*t) + .044*air(t, 5, 32))
    pitch = hz * (1 + .004*np.sin(14*t) + bend*(u**3-.23))
    phase = TAU*np.cumsum(pitch)/SR
    x = np.sin(phase) + .39*np.sin(phase*2.003+.6) + .20*np.sin(phase*3.017)
    x += .10*air(t, 650, 2200) * (.4 + .6*u)
    place(at, strength*x*pressure, pan + .12*np.sin(4*u))


# Low D pedal, a beating fifth, and a suspended minor second in the last phrase.
for bar, note in enumerate([73.42, 69.30, 73.42, 77.78]):
    at = bar*12
    bow(at-6, 36.71, 20, .35, 0, -.009)
    bow(at-3, note, 16, .18, -.32, .021)
    bow(at+1, 110.0, 13, .125, .38, -.033)
    bow(at+4, note*2.01, 9, .096, .18, -.048)
    for tick in [0, 3, 7.5, 10.5]:
        t = clock(1.42)
        pulse = np.sin(TAU*(48*t + .62*(1-np.exp(-26*t)))) * np.exp(-6*t)
        place(at+tick, .32*pulse*np.minimum(85*t, 1))
    # Environmental punctuation in the space between phrases.
    place(at+2.68, .061*brass(112+bar*7, 4.6)[::-1], -.65 if bar%2 else .63)
    place(at+7.27, .20*brass(56.3+bar, 3.8), .57 if bar%2 else -.70)
    place(at+7.41, .072*brass(93.2, 2.8), -.52 if bar%2 else .49)

# A broken alarm motif. Each answer arrives later and loses a note.
for at, hz, velocity, side in [
        (.38, 587.33, .17, -.33), (2.58, 622.25, .096, .31), (4.25, 440, .12, -.11),
        (9.04, 293.66, .12, .49), (13.42, 587.33, .11, .29), (15.88, 622.25, .081, -.36),
        (21.25, 277.18, .10, -.4), (24.33, 293.66, .15, -.14), (25.12, 440, .084, .57),
        (28.85, 311.13, .11, -.49), (30.8, 146.83, .13, .04), (37.8, 587.33, .084, .47),
        (40.02, 554.37, .083, -.4), (45.14, 155.56, .08, -.24)]:
    note = brass(hz, 7.8, .3)
    place(at, velocity*note, side)
    place(at+.156, velocity*.21*note, -side)

for at, pan in [(4.2, -.74), (16.7, .64), (30.7, -.60), (41.9, .73)]:
    t = clock(4.1)
    scrape = air(t, 280, 4400) * np.sin(np.pi*t/4.1)**3
    scrape *= (.53 + .47*np.sin(59*t + 17*t*t)) * (.9 + .1*np.cos(22*t))
    place(at, .036*scrape, pan*np.cos(.65*t))
    bow(at+1, 932.3, 2.35, .021, -pan, -.19)

write("relay_after_hours", LOOP, .116, .74)

for name, pitch, settle in [("select", 412, .039), ("return", 270, .068), ("deploy", 153, .089)]:
    t = clock(.54)
    switch = air(t, 760, 8200) * np.exp(-193*t) * np.minimum(2400*t, 1)
    release = np.roll(switch, round(settle*SR))
    x = .36*switch + .21*release + .42*brass(pitch, .54)
    catch = brass(pitch*.68, .35)
    start = round(settle*SR)
    x[start:start+len(catch)] += .29*catch
    if name == "deploy":
        x += .93*np.sin(TAU*(55*t+.43*(1-np.exp(-34*t)))) * np.exp(-9*t) * np.minimum(250*t, 1)
    write("switch_"+name, stereo(x, 0), .105, .73)
