"""Generate seamless skin relief."""
import math
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

OUT = Path(__file__).resolve().parents[1] / "art/creatures"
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
