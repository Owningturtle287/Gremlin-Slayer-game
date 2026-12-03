"""Generate the original seamless surface maps used by Relay Station 07."""
from pathlib import Path
import random

from PIL import Image, ImageFilter

SIZE = 256
OUT = Path(__file__).resolve().parents[1] / "art"
rng = random.Random(70811)


def noise(resolution):
    field = Image.new("L", (resolution + 1, resolution + 1))
    values = [rng.randrange(256) for _ in range(resolution * resolution)]
    field.putdata([
        values[(y % resolution) * resolution + x % resolution]
        for y in range(resolution + 1) for x in range(resolution + 1)
    ])
    scale = SIZE / resolution
    expanded = field.resize((round(SIZE + scale), round(SIZE + scale)), Image.Resampling.BICUBIC)
    return expanded.crop((round(scale / 2), round(scale / 2), round(scale / 2) + SIZE, round(scale / 2) + SIZE))


broad, grit, pores = [list(noise(n).getdata()) for n in (8, 34, 256)]
concrete, height = [], []
for cloud, aggregate, fine in zip(broad, grit, pores):
    pore = max(0, 21 - fine)
    value = round(146 + (cloud - 128) * .20 + (aggregate - 128) * .27 + (fine - 128) * .12 - pore)
    concrete.append(value)
    height.append(128 + round((aggregate - 128) * .24 + (fine - 128) * .11) - pore)
image = Image.new("L", (SIZE, SIZE))
image.putdata(concrete)
image.save(OUT / "concrete.webp", quality=87)

normals = []
for y in range(SIZE):
    for x in range(SIZE):
        dx = height[y * SIZE + (x - 1) % SIZE] - height[y * SIZE + (x + 1) % SIZE]
        dy = height[((y - 1) % SIZE) * SIZE + x] - height[((y + 1) % SIZE) * SIZE + x]
        length = (dx * dx + dy * dy + 95 * 95) ** .5
        normals.append((round(127.5 + dx / length * 127.5), round(127.5 + dy / length * 127.5), round(127.5 + 95 / length * 127.5)))
normal_image = Image.new("RGB", (SIZE, SIZE))
normal_image.putdata(normals)
normal_image.save(OUT / "concrete_normal.webp", lossless=True)

brushed = noise(50).resize((SIZE, SIZE // 8), Image.Resampling.BOX).resize((SIZE, SIZE), Image.Resampling.BICUBIC)
brushed = list(brushed.filter(ImageFilter.GaussianBlur(.8)).getdata())
steel = Image.new("L", (SIZE, SIZE))
steel.putdata([round(170 + (line - 128) * .23 + (stain - 128) * .18 + (fine - 128) * .1)
               for line, stain, fine in zip(brushed, broad, pores)])
steel.save(OUT / "steel.webp", quality=88)
