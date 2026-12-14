"""Generate periodic scalar fields for the station shader. R = mineral
relief, G = runoff and corrosion, B = pitting and tool marks. No color space
conversion, lighting or seams are baked into the data.
"""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

N = 1024
rng = np.random.default_rng(977)
y, x = np.mgrid[0:N, 0:N] / N


def field(w, h=None):
    h = h or w
    source = rng.standard_normal((h, w))
    return map_coordinates(source, [y*h, x*w], order=3, mode="grid-wrap")


def noise():
    return rng.standard_normal((N, N))


dust = field(28)*.41 + field(83)*.23 + field(174)*.19 + field(384)*.22
pits = np.maximum(0, noise()-1.91)
pores = gaussian_filter(pits, .73, mode="wrap")
mineral = .54 + dust*.19 + noise()*.065 - pores*2.2
streak = field(70, 4)*.10 + field(298, 14)*.07 + field(12, 5)*.12
rust = .47 + streak + field(5)*.12 + dust*.08
marks = np.zeros_like(x)
# Scattered parallel scuffs from trolleys, plus isolated gouges.
for i in range(190):
    a = rng.uniform(0, 2*np.pi)
    direction = np.exp(1j*a)
    start = rng.uniform(0, N)+1j*rng.uniform(0, N)
    for _ in range(rng.integers(1,6)):
        t = np.arange(0, rng.exponential(25)+4, .46)
        line = start + direction*(t + 1j*(rng.normal()*4 + t*t*.00055))
        opacity = rng.uniform(.24, .91) * np.sin(np.pi*t/(t[-1]+.1))**.65
        np.maximum.at(marks, (line.imag.astype(int)%N, line.real.astype(int)%N), opacity)
damage = np.maximum(gaussian_filter(marks, .48, mode="wrap"), np.maximum(0, dust-.63))
damage = damage + .28*pits + .24*pores
data = np.stack((mineral, rust, damage), -1)
path = Path(__file__).resolve().parents[1] / "art/wear.webp"
Image.fromarray(np.rint(255*np.clip(data,0,1)).astype('uint8')).save(path, quality=91, method=6)
