"""Makes the billboard maps of what tools/bake_tree_cards.gd drew: <name>_card_{albedo,normal}.png and cards.json
in assets/models/scenery/trees. Views run from the lower left (view 0) as scenery_impostor.gdshader reads them."""
import json
import sys
from pathlib import Path
import numpy as np
from leafpaint import save_png, spread

ROOT = Path(__file__).resolve().parents[3]
RAW, OUT = ROOT / '.local/trees/cards', ROOT / 'assets/models/scenery/trees'
IMPORT = '''[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=true
compress/normal_map=2
mipmaps/generate=true
process/fix_alpha_border=false
detect_3d/compress_to=1
'''


def sheet(path, views, columns, tile, over, palettes=1):
    side = tile * over
    data = np.memmap(path, np.uint8, 'r', shape=(views * palettes, side, side, 3))
    rows = views // columns
    out = np.zeros((rows * palettes * tile, columns * tile, 3), np.float32)
    for n in range(views * palettes):
        i, p = n % views, n // views
        small = data[n].astype(np.float32).reshape(tile, over, tile, over, 3).mean((1, 3)) / 255
        r, c = p * rows + rows - 1 - i // columns, i % columns
        out[r * tile:(r + 1) * tile, c * tile:(c + 1) * tile] = small
    return out


def main():
    book = OUT / 'cards.json'
    cards = json.loads(book.read_text()) if book.exists() else {}
    for note in sorted(RAW.glob('*.json')):
        n = json.loads(note.read_text())
        colour, cover, normal = (sheet(RAW / f"{n['file']}_{k}.raw", n['views'], n['columns'], n['tile'], n['over'], n.get('palettes', 1)) for k in range(3))
        cover = cover.mean(-1)
        k = np.maximum(cover, 1e-4)[..., None]
        colour = spread(np.clip(colour / k, 0, 1), cover)
        normal = spread(np.clip(normal / k, 0, 1), cover)
        save_png(OUT / f"{n['file']}_card_albedo.png", colour, cover)
        save_png(OUT / f"{n['file']}_card_normal.png", normal)
        for channel in ('albedo', 'normal'):
            target = OUT / f"{n['file']}_card_{channel}.png.import"
            if not target.exists():
                target.write_text(IMPORT, newline='\n')
        cards[n['kind']] = dict(width=round(n['width'], 4), centre=[round(v, 4) for v in n['centre']], views=n['views'], columns=n['columns'], tile_pixels=n['tile'], **({'palettes': n['palettes']} if 'palettes' in n else {}))
        for k in range(3):
            (RAW / f"{n['file']}_{k}.raw").unlink()
        note.unlink()
    book.write_text(json.dumps(cards, indent=1) + '\n', newline='\n')


main()
