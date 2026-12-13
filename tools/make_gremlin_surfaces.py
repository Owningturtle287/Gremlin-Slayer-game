"""Generate seamless skin relief and original creature vocalizations."""
import math
import sys
import subprocess
import wave
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.signal import butter, sosfilt

OUT = Path(__file__).resolve().parents[1] / "art/creatures"
RATE = 32000
RNG = np.random.default_rng(41720)
OUT.mkdir(parents=True, exist_ok=True)


def cellular(size, cells):
    canvas = np.arange(size, dtype=np.float32) / size * cells
    x, y = np.meshgrid(canvas, canvas)
    ix, iy = x.astype(int), y.astype(int)
    centers = RNG.uniform(0.18, 0.82, (cells, cells, 2))
    first = np.full(x.shape, 8.0)
    second = first.copy()
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            j, k = ix + dx, iy + dy
            shift = centers[j % cells, k % cells]
            distance = (j + shift[:, :, 0] - x) ** 2 + (k + shift[:, :, 1] - y) ** 2
            second = np.minimum(second, np.maximum(first, distance))
            first = np.minimum(first, distance)
    gap = np.sqrt(second) - np.sqrt(first)
    return np.clip(gap * 5.0, 0, 1) ** 0.47


scales = cellular(512, 21)
pores = cellular(512, 74)
grit = RNG.uniform(-0.035, 0.035, scales.shape)
# The existing voice generator shares RNG. Keep the new domain warp independent.
detail = np.random.default_rng(1173)


def noise(sigma):
    field = gaussian_filter(detail.standard_normal(scales.shape), sigma, mode="wrap")
    return field / field.std()


y, x = np.indices(scales.shape)
warp = noise(9)
warped = map_coordinates(scales, (y + 2.4*warp, x + 1.9*noise(7)), mode="grid-wrap")
fold = np.sin(math.tau * (y * 29 + x * 6) / 512 + 1.04*warp + .28*noise(3))
creases = (1 - fold)**4 / 16
# R: raised scales, G: fine pores and pleats, B: pigment mottling.
relief = np.stack((.68*warped + .17*pores + .07 + grit - .07*creases,
                   .41*pores + .42 - .32*creases + grit,
                   .51 + .16*noise(18) + .092*noise(3) + .034*noise(.62)), axis=-1)
Image.fromarray(np.rint(np.clip(relief, 0, 1) * 255).astype(np.uint8)).save(
    OUT / "hide_relief.webp", lossless=True)
if "--skin-only" in sys.argv:
    sys.exit(0)


def band(samples, low, high):
    sos = butter(2, (low, high), fs=RATE, btype="bandpass", output="sos")
    return sosfilt(sos, samples)


def rms(samples):
    return np.sqrt(np.mean(samples * samples)) + 1e-8


def throat(duration, pitch, contour, shape, grit_level):
    t = np.arange(round(RATE * duration)) / RATE
    u = t / duration
    freq = pitch * (1 + contour * np.sin(np.pi * u) - 0.20 * u +
                   0.057 * np.sin(2 * math.pi * (29.0 * t + 2.0 * t * t)))
    phase = np.cumsum(freq) * (math.tau / RATE)
    # Irregular vocal fry under an open, resonant upper register.
    click = np.maximum(0.0, np.sin(phase)) ** 8 - 0.16
    fry = np.sin(phase * 0.51) * np.sin(2 * phase) * 0.15
    air = RNG.standard_normal(len(t))
    pulse = click * (0.78 + 0.22 * np.sin(phase * 0.31)) + fry + 0.12 * air
    audio = np.zeros(len(t))
    for low, high, weight in shape:
        component = band(pulse, low, high)
        audio += component * weight / rms(component)
    rasp = band(air, 500, 5500)
    audio += grit_level * rasp / rms(rasp) * (0.48 + 0.52 * np.sin(phase * 0.51) ** 2)
    attack = np.minimum(1.0, u * 8)
    release = np.maximum(0.0, 1.0 - u) ** 0.79
    return np.tanh(audio * 0.7) * attack * release


def save(name, samples):
    samples = samples / max(1.0, np.max(np.abs(samples)) / 0.87)
    temp = OUT / (name + ".wav")
    with wave.open(str(temp), "wb") as output:
        output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(np.round(samples * 32767).astype("<i2").tobytes())
    try:
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(temp), "-c:a",
                        "libvorbis", "-q:a", "4", str(OUT / (name + ".ogg"))], check=True)
    finally:
        temp.unlink()


def call(name, duration, voices, breath):
    audio = np.zeros(round(duration * RATE))
    for start, length, pitch, rise, volume in voices:
        formants = [(430, 850, 0.54), (940, 1570, 0.35), (2050, 2900, 0.16)]
        voiced = throat(length, pitch, rise, formants, 0.27)
        i = round(start * RATE)
        audio[i:i + len(voiced)] += voiced * volume
    if breath:
        start, length, strength = breath
        air = band(RNG.standard_normal(round(length * RATE)), 450, 3900)
        puff = np.sin(np.linspace(0, math.pi, len(air))) ** 1.8
        i = round(start * RATE)
        audio[i:i + len(air)] += 0.21 * strength * np.tanh(air / rms(air)) * puff
    save(name, audio)


call("rasping_laugh", 1.67,
     [(0.04, 0.24, 157, 0.36, 0.94), (0.27, 0.20, 180, 0.48, 0.89),
      (0.46, 0.31, 171, 0.53, 0.98), (0.72, 0.20, 147, 0.23, 0.74),
      (0.93, 0.44, 123, 0.31, 0.91)], (1.22, 0.43, 0.85))
call("crooked_cackle", 1.28,
     [(0.025, 0.19, 123, 0.47, 0.86), (0.20, 0.17, 173, 0.48, 0.92),
      (0.35, 0.21, 160, 0.18, 0.82), (0.54, 0.42, 114, 0.47, 0.86)], (0.81, 0.41, 1.0))
call("throat_rattle", 1.16,
     [(0.11, 0.53, 73, 0.13, 0.69), (0.47, 0.45, 66, 0.23, 0.49)], (0.38, 0.73, 1.35))
call("nose_click", 0.55, [(0.025, 0.21, 184, 0.39, 0.62)], (0.12, 0.40, 0.9))
