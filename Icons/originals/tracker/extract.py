"""Cuts a texture out of its file extracted from the game (see README.md here) and saves it next to this script: the
tracker header background as header-original.png, or the party dot as dot-original.png.
Usage: uv run --no-project --with pillow --with numpy python Icons/originals/tracker/extract.py header|dot <extracted .blp>"""
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent

# Where each texture sits in its file: its texture coordinates from C_Texture.GetAtlasInfo on Forever 1.60.1, times the
# file's size in pixels.
ATLASES = {
    # UI-QuestTracker-Secondary-Objective-Header in file 8268353, 1024 by 512
    "header": ((1, 323, 601, 383), "header-original.png"),
    # WhiteCircle-RaidBlips in file 1523129, 64 by 32
    "dot": ((1, 1, 20, 19), "dot-original.png"),
}


def read_blp(path):
    """The pixels of a BLP2 file as RGBA. Pillow reads compressed ones but not uncompressed ones (encoding 3), which are a
    1172-byte header and then the pixels as BGRA."""
    data = Path(path).read_bytes()
    magic, _, encoding, _, _, _, width, height = struct.unpack_from("<4sIBBBBII", data, 0)
    if magic != b"BLP2":
        sys.exit(f"{path}: expected a BLP2 file, got {magic!r}")
    if encoding != 3:
        return np.asarray(Image.open(path).convert("RGBA"))
    offset = struct.unpack_from("<I", data, 20)[0]
    size = struct.unpack_from("<I", data, 84)[0]
    if size != width * height * 4:
        sys.exit(f"{path}: {size} bytes of pixels for {width} by {height}")
    bgra = np.frombuffer(data, np.uint8, size, offset).reshape(height, width, 4)
    return bgra[..., [2, 1, 0, 3]]


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ATLASES:
        sys.exit(__doc__)
    (left, top, right, bottom), name = ATLASES[sys.argv[1]]
    texture = np.ascontiguousarray(read_blp(sys.argv[2])[top:bottom, left:right])
    Image.fromarray(texture, "RGBA").save(HERE / name)
    print(HERE / name)


if __name__ == "__main__":
    main()
