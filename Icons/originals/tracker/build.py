"""Build the tracker divider and shadow from header-original.png and generate a round, tintable dot.
Usage: uv run --no-project --with pillow --with numpy python Icons/originals/tracker/build.py"""
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
TEXTURES = HERE.parent.parent / "tracker"


def resample(premultiplied, width, height):
    """Resizes premultiplied RGBA, so no dark colour bleeds out of transparent pixels, and returns it as plain RGBA."""
    channels = [np.asarray(Image.fromarray(premultiplied[..., c].astype(np.float32), "F").resize((width, height), Image.LANCZOS))
                for c in range(4)]
    out = np.clip(np.dstack(channels), 0, 1)
    alpha = out[..., 3:]
    color = np.where(alpha > 1e-4, out[..., :3] / np.maximum(alpha, 1e-4), 0)
    return Image.fromarray((np.dstack([np.clip(color, 0, 1), alpha]) * 255).round().astype(np.uint8), "RGBA")


def tracker_dot() -> Image.Image:
    """Draw a symmetric white disc with a black rim about one pixel wide at the usual 8-pixel display size."""
    # Sample texel centers around the midpoint between the two middle texels on each axis.
    radius, rim = 8, 2
    size = radius * 2
    y, x = np.indices((size, size)) - (size - 1) / 2
    distance = np.hypot(x, y)
    # Each edge fades over one texel, centered on its radius.
    white = np.clip(radius - rim + 0.5 - distance, 0, 1)
    alpha = np.clip(radius + 0.5 - distance, 0, 1)
    rgba = np.stack((white, white, white, alpha), axis=-1)
    return Image.fromarray((rgba * 255).round().astype(np.uint8))


def main():
    header = np.asarray(Image.open(HERE / "header-original.png").convert("RGBA")).astype(float) / 255
    premultiplied = np.dstack([header[..., :3] * header[..., 3:], header[..., 3:]])
    # Upside down, so the line runs above the number. Its rows from the top are then: 0 and 1 fading out, 2 black,
    # 3 and 4 dark brown, 5 and 6 gold, 7 a dark edge, and from 8 on the shadow.
    flipped = premultiplied[::-1]
    # One row for each pair, so the line is drawn as one gold row of pixels: black, dark brown, gold, dark edge
    line = np.stack([flipped[1:3].mean(axis=0), flipped[3:5].mean(axis=0), flipped[5:7].mean(axis=0), flipped[7]])
    TEXTURES.mkdir(exist_ok=True)
    for name, image in (
        ("bar-line.png", resample(line, 256, 4)),
        ("bar-shadow.png", resample(flipped[8:], 256, 32)),
        ("bar-dot.png", tracker_dot()),
    ):
        image.save(TEXTURES / name)
        print(TEXTURES / name)


if __name__ == "__main__":
    main()
