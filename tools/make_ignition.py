"""Render ignition and cooling embers with NumPy, SciPy and FFmpeg."""
from pathlib import Path
import subprocess

import numpy as np
from scipy import signal

root = Path(__file__).resolve().parents[1]
rng = np.random.default_rng(418)
rate = 24000


def band(audio, low, high):
    return signal.sosfilt(signal.butter(2, [low, high], fs=rate, btype="bandpass", output="sos"), audio)


def save(name, source):
    source = np.pad(source, (0, 4000))
    mix = source.copy()
    for seconds, gain in [(0.029, .16), (.046, -.104), (.081, .081), (.133, .048)]:
        n = round(seconds * rate)
        mix[n:] += band(source[:-n], 220, 4700) * gain
    mix *= 0.87 / np.max(np.abs(mix))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(rate),
                    "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "6",
                    str(root / "art/creatures" / (name + ".ogg"))], input=mix.astype("<f4").tobytes(), check=True)


# A short ignition and a bed of tiny cooling pops.
t = np.arange(rate*2)/rate
noise = rng.standard_normal(len(t))
flame = band(noise, 56, 440) * (1-np.exp(-t*26))*np.exp(-t*2.5)
flame += band(noise, 500, 6200)*.076*np.exp(-t*2.4)
for _ in range(94):
    n = int(rng.uniform(.1, 1.92)*rate)
    flame[n:n+600] += noise[n:n+600] * np.exp(-t[:600]*rng.uniform(100, 490))*rng.uniform(.02, .17)*(1-t[n]/2)
save("ignition", flame)
