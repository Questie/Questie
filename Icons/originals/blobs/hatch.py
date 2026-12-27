"""Draws the minimap's fill textures into Icons/blobs, which MinimapCanvas loads: how quest areas look
around the player there. Usage: uv run --no-project --with pillow python Icons/originals/blobs/hatch.py

- blob-hole.png, 256x256: the solid fill's mask. Clear around the player, opaque at the edges, so
  clamping keeps everything outside it opaque.
- blob-hatch-mask.png, 256x256: the hatch's mask, the opposite. Opaque where the hole is clear and
  transparent at the edges, with a small clear spot over the player arrow.
- blob-hatch.png, 128x128: the hatch, four soft pen strokes that wobble, swell, and now and then break.
  It repeats without seams: its strokes and its noise, sums of sines, have whole periods across it.
  Its ink is even, 22% overall and 18% to 27% in any patch a quarter of it across, so no area looks
  full or empty.
Every texel is white, transparent ones included, so filtering never darkens an edge.
"""
import math
import random
from pathlib import Path

from PIL import Image

TEXTURES = Path(__file__).resolve().parents[2] / "blobs"
MASK, HATCH = 256, 128  # texels a side
STROKES, HALF_WIDTH, SOFT_EDGE = 4, 3.3, 4  # per tile; texels from the middle; texels it fades over
SUBSAMPLES = 3  # per texel and axis


def smooth(start, end, value):
    t = min(max((value - start) / (end - start), 0), 1)
    return t * t * (3 - 2 * t)


def save(name, size, alpha):
    image = Image.new("RGBA", (size, size))
    for y in range(size):
        for x in range(size):
            image.putpixel((x, y), (255, 255, 255, round(alpha(x, y) * 255)))
    path = TEXTURES / name
    image.save(path, optimize=True)
    print(path)


def radius(x, y):
    """0 at the mask's centre, 1 at the middle of each edge."""
    centre = (MASK - 1) / 2
    return math.hypot(x - centre, y - centre) / (MASK / 2)


def hole(x, y):
    r = radius(x, y)
    return 1 if r >= 1 else smooth(0.45, 0.9, r)


def hatch_mask(x, y):
    r = radius(x, y)
    return 0 if r >= 1 else (1 - smooth(0.45, 0.9, r)) * smooth(0.14, 0.24, r)


def noise(seed, lowest, highest, falloff):
    """A seamless noise in about [-1, 1]: one randomly shifted sine per whole frequency pair in the band."""
    rng = random.Random(seed)
    waves = [(kx, ky, rng.uniform(0, 2 * math.pi), math.hypot(kx, ky) ** -falloff)
             for kx in range(-highest, highest + 1) for ky in range(0, highest + 1)
             if lowest <= math.hypot(kx, ky) <= highest and (ky > 0 or kx > 0)]
    scale = math.sqrt(sum(a * a for *_, a in waves) / 2) * 2.2
    return lambda x, y: sum(a * math.sin(2 * math.pi * (kx * x + ky * y) / HATCH + p) for kx, ky, p, a in waves) / scale


WOBBLE, SWELL = noise(1, 1, 2, 1.0), noise(2, 2, 5, 0.8)
BREAKS, INK = noise(3, 3, 7, 0.6), noise(4, 2, 8, 0.7)


def stroke(x, y):
    period = HATCH / STROKES
    along = x + y + 2.5 * WOBBLE(x, y)
    distance = abs((along + period / 2) % period - period / 2) / math.sqrt(2)
    half = HALF_WIDTH * (1 + 0.3 * SWELL(x, y))
    body = smooth(half + SOFT_EDGE / 2 + 0.01, half - SOFT_EDGE / 2, distance)
    if body == 0:
        return 0
    return body * smooth(-1.0, -0.75, BREAKS(x, y)) * (0.8 + 0.2 * INK(x, y))


def hatch(x, y):
    offsets = [(i + 0.5) / SUBSAMPLES for i in range(SUBSAMPLES)]
    return sum(stroke(x + dx, y + dy) for dx in offsets for dy in offsets) / SUBSAMPLES ** 2


save("blob-hole.png", MASK, hole)
save("blob-hatch-mask.png", MASK, hatch_mask)
save("blob-hatch.png", HATCH, hatch)
