# Prototype: fill styles around the player

Other ways to draw quest areas' fills around the player on the minimap, kept to compare in game. **Remove before merging** by reverting the commit that added this folder: it also added `MinimapCanvas.TryFillStyle`, `MinimapCanvas.FILL_STYLE` and their tests, and the lines in `Questie_Forever.toc`.

The final style, the soft inked hatch, is not part of it: its images are in `Icons/blobs`, drawn by `Icons/originals/blobs/hatch.py`.

- `FillStyles.lua`: the styles, and their settings under Map > Blobs. The settings live in the profile without AceDB defaults or a migration, so removing them leaves only unused keys.
- `PatternLab.lua`: the window that compares styles on minimap art, opened from Map > Blobs. Drag a map to walk.
- `Images`: the other styles' tiles and masks.
- `Terrain`: the window's minimap art, 14 MB, not in git. `originals/terrain.py` cuts it from the tiles `ColorContrast/fetch.py` downloads; without it the window's maps are blank.
