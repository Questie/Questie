"""Cuts the comparison window's terrain out of the minimap tiles ColorContrast/fetch.py downloaded.
Usage: uv run --no-project --with pillow python Modules/Map/Polygon/Prototype/originals/terrain.py

Each image is two minimap tiles across, 1024x1024, centred on a place given as HereBeDragons world
coordinates: x grows west and y north, and tile 32_32's corner is world (0, 0).
"""
from pathlib import Path

from PIL import Image

TILES = Path.home() / ".cache/questie-color-contrast/forever-1.60.1.70450/minimaps"
TERRAIN = Path(__file__).resolve().parents[1] / "Terrain"
TILE_YARDS, TILE_TEXELS = 1600 / 3, 512
PLACES = {  # name: (instance, x, y)
    "duskwood": (0, -1128, -10187), "elwynn": (0, 62, -9464), "westfall": (0, 1037, -10628), "dunmorogh": (0, -484, -5581),
    "burningsteppes": (0, -1800, -8000), "barrens": (1, -2596, -437), "tanaris": (1, -3785, -7177), "ashenvale": (1, -378, 2745),
}

TERRAIN.mkdir(exist_ok=True)
for name, (instance, x, y) in PLACES.items():
    left, top = (round((32 - v / TILE_YARDS) * TILE_TEXELS) - TILE_TEXELS for v in (x, y))
    image = Image.new("RGB", (2 * TILE_TEXELS, 2 * TILE_TEXELS))
    for tile_x in range(left // TILE_TEXELS, (left + image.width - 1) // TILE_TEXELS + 1):
        for tile_y in range(top // TILE_TEXELS, (top + image.height - 1) // TILE_TEXELS + 1):
            tile = Image.open(TILES / str(instance) / f"{tile_x}_{tile_y}.jpg").convert("RGB")
            image.paste(tile, (tile_x * TILE_TEXELS - left, tile_y * TILE_TEXELS - top))
    image.save(TERRAIN / f"{name}.png", optimize=True)
    print(TERRAIN / f"{name}.png")
