"""Tileable curl, density and grain fields shared by smoke, flames, ash and skin."""
from pathlib import Path
import numpy as np
from scipy.ndimage import map_coordinates
from PIL import Image

rng = np.random.default_rng(807)
coords = np.indices((256, 256)) / 256


def field(start, decay):
    f = sum(decay**i * map_coordinates(rng.standard_normal((n, n)), n*coords, mode="grid-wrap")
            for i in range(6) if (n := start*2**i) <= 256)
    return np.clip(128 + (f - f.mean()) * 48 / f.std(), 0, 255)


rgb = np.stack([field(5, .56), field(8, .64), field(44, .83)], axis=-1)
Image.fromarray(rgb.astype(np.uint8)).save(
    Path(__file__).resolve().parents[1] / 'art/creatures/plume.png')
