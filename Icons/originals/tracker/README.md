# Tracker bar textures

`TrackerBar` uses the textures in `Icons/tracker/` for the divider and horizontal dots. The textures come from
Blizzard's party dot and the header background exclusive to Forever. Bundling them gives every client the same bar.
Compact rows draw a solid stroke for each word of the quest title.

- `bar-line.png` and `bar-shadow.png`: the bar's header background, from `UI-QuestTracker-Secondary-Objective-Header`.
- `bar-dot.png`: the dot, from the party dot `WhiteCircle-RaidBlips`. Blizzard's maps tint it in a party member's class
  color; the bar tints it in the color of the quest's title.

Here next to them:

- `header-original.png` and `dot-original.png`: Blizzard's textures, cut out of the game's files by `extract.py`.
- `extract.py`: cuts a texture out of its file extracted from the game.
- `build.py`: builds the three textures in `Icons/tracker/` from the originals.

## The textures

- `bar-line.png`, 256 × 4: the header background's line, oriented for a divider above the quests. The addon flips the line
  and shadow vertically when the divider is below them.
- `bar-shadow.png`, 256 × 32: the shadow below the line, squeezed into the rest of the bar.
- `bar-dot.png`, 19 × 18: a white dot with a black ring, as it is in the game.

The divider samples the center of each of the four image rows separately. Each strip is a whole number of screen
pixels tall and starts where the previous one ends. Snapping the entire image in the scroll frame could drop or
duplicate the gold row at fractional offsets. The dots still use pixel snapping with a texel snapping bias of 1.

## Getting the originals again

1. On Forever, `/dump C_Texture.GetAtlasInfo("UI-QuestTracker-Secondary-Objective-Header")` and
   `/dump C_Texture.GetAtlasInfo("WhiteCircle-RaidBlips")` give each texture's `file`, its `rawSize` and its texture
   coordinates in that file, which `ATLASES` in `extract.py` holds as pixels:

   | Texture | File | File size | Pixels |
   |---|---|---|---|
   | Header background | 8268353 | 1024 × 512 | 1 to 601 across, 323 to 383 down |
   | Party dot | 1523129 | 64 × 32 | 1 to 20 across, 1 to 19 down |

2. Extract both files with `CASCConsole` from [CASCExplorer](https://github.com/WoW-Tools/CASCExplorer). Its listfile
   doesn't name the header background's file, so run it in a folder holding a `listfile.csv` that names both, which it
   reads from the folder it runs in, and give it the same file as the list to extract:

   ```
   8268353;interface/questieextract/header.blp
   1523129;interface/questieextract/dot.blp
   ```

   ```
   CASCConsole.exe -m Listfile -e listfile.csv -d out -l enUS -p wowf -s "<World of Warcraft folder>"
   ```

   `wowf` is Forever's product in the installation's `.build.info`. The textures were made from 1.60.1.71139.
3. Cut them out:

   ```
   uv run --no-project --with pillow --with numpy python Icons/originals/tracker/extract.py header out/interface/questieextract/header.blp
   uv run --no-project --with pillow --with numpy python Icons/originals/tracker/extract.py dot out/interface/questieextract/dot.blp
   ```

   The header background's file is an uncompressed BLP (encoding 3), which Pillow can't read, so `extract.py` reads its
   pixels itself. The dot's file is compressed, which Pillow reads.
4. `uv run --no-project --with pillow --with numpy python Icons/originals/tracker/build.py`
