"""Bake dry creature and duct foley. The station supplies all reflections."""
from pathlib import Path
import subprocess

import numpy as np
from scipy import signal

root = Path(__file__).resolve().parents[1] / "art"
rng = np.random.default_rng(10092)
rate = 48000


def clock(seconds):
    return np.arange(round(rate * seconds)) / rate


def noise(t, low, high):
    sos = signal.butter(2, [low, high], fs=rate, btype="bandpass", output="sos")
    x = signal.sosfilt(sos, rng.standard_normal(len(t)))
    return x/np.std(x)


def ring(t, modes, decay):
    return sum(np.sin(2*np.pi*t*f)*np.exp(-t*decay*(1+i*.35))/(1+i*.29)
               for i, f in enumerate(modes))


def save(name, source):
    mix = np.tanh(source * .67 / np.percentile(abs(source), 99.9))
    mix *= .82 / np.max(np.abs(mix))
    mix[-600:] *= np.linspace(1, 0, 600)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(rate),
                    "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "8",
                    str(root / (name + ".ogg"))], input=mix.astype("<f4").tobytes(), check=True)


# Flash ignition, turbulent flare, little receding crackles.
t = clock(2.16)
fire = noise(t, 59, 324) * (1-np.exp(-t*48))*np.exp(-t*2.3)
fire += noise(t, 741, 7900)*(.12 + .06*np.sin(47*t))*np.exp(-t*1.42)
fire += noise(t, 184, 980)*.49*np.exp(-t*9)
for _ in range(186):
    n = int(rng.uniform(.02, 2.05)*rate)
    fire[n:n+1200] += noise(t[:1200], 960, 11500)*np.exp(-t[:1200]*rng.uniform(190, 690))*rng.uniform(.16, 1.42)*(1-t[n]/2.15)
save("creatures/ignition", fire)


def talons(t, weight):
    # Three uneven nail strikes after the pad compresses.
    x = weight*(noise(t, 88, 285)+.28*noise(t, 652, 1880))*np.exp(-t*27)
    for delay in (0, rng.uniform(.009, .021), rng.uniform(.027, .047)):
        n = round(delay * rate)
        age = t[n:]-t[n]
        modes = np.array([734, 1492, 2618, 4573])*rng.uniform(.86, 1.21)
        x[n:] += .72*ring(age, modes, 123) + noise(age, 3200, 9800)*np.exp(-age*261)
    return x


for number in range(1, 4):
    save(f"audio/talon_0{number}", talons(clock(.157), rng.uniform(.73, 1.2)))
t = clock(.535)
thump = noise(t, 61, 183)*np.exp(-t*14) + .32*noise(t, 320, 2510)*np.exp(-t*22)
thump += np.sin(2*np.pi*(58*t+4.2*(1-np.exp(-t*26))))*np.exp(-t*16)
save("audio/touchdown", thump+.67*talons(t, .51)+np.roll(.43*talons(t, .5), 3610))
save("audio/body_fall", thump+np.roll(.52*thump, 4870)+noise(t, 360, 6215)*.19*np.exp(-t*7))

# Excite the same sheet-metal modes on the latch, rails and spring return.
modes = (97, 163, 291, 343, 478, 621, 779, 841, 993, 1996, 2620, 4017)
for opening in [True, False]:
    t = clock(.88 if opening else .47)
    sheet = np.zeros_like(t)
    hits = [(0, .54), (.067, .29), (.173, .8), (.408, .62)] if opening else [(.13, 1), (.161, .33)]
    for delay, gain in hits:
        n = round(delay*rate)
        age = t[n:]-t[n]
        panel = ring(age, np.array(modes)*rng.uniform(.98, 1.02), 17)
        knock = noise(age, 107, 614) + .63*noise(age, 771, 6302)
        sheet[n:] += gain*(.46*panel + 1.68*knock*np.exp(-age*39))
        for _ in range(7):
            m = n+round(rate*rng.uniform(.011,.098))
            sheet[m:] += gain*.39*noise(t[m:], 660, 5100)*np.exp(-(t[m:]-t[m])*93)
    travel = (t-.168)/.24 if opening else t/.13
    scrape = noise(t, 674, 6128)*(.64+.29*np.sin(2*np.pi*(127*t-64*t*t)))
    sheet += .66*scrape*np.sin(np.pi*np.clip(travel, 0, 1))
    save("audio/duct_open" if opening else "audio/duct_close", sheet)
