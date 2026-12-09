"""Build agent `land`'s models (scenery_land.py): GLBs, their manifest entries and, for
the trees, eight-view impostor atlases (256 px views: 1024 x 512). docs/land-scenery.md.

  blender --background --factory-startup --python tools/blender/build_land_scenery.py [-- --only=a,b] [--no-bake]

The shared files (assets/models/scenery/manifest.json, impostors/catalog.json) are read
just before they are written and only this script's keys change.
"""
import json, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_scenery
from build_scenery import save, MANIFEST, OUT
import bake_scenery_impostors as bake_module
from scenery_land import FACTORIES, TREES
import bpy

# The baked atlases come out darker than the models in the game (ambient occlusion
# is multiplied in): lift them as the library does for the regional plants.
ATLAS_LIFT = (1.4, 1.45, 1.15)


def _lift(path):
    image = bpy.data.images.load(str(path), check_existing=False)
    px = list(image.pixels)
    for i in range(0, len(px), 4):
        if px[i + 3] <= 0.0: continue
        for k in range(3): px[i + k] = min(1.0, px[i + k] * ATLAS_LIFT[k])
    image.pixels.foreach_set(px)
    image.filepath_raw = str(path); image.file_format = 'PNG'; image.save()
    bpy.data.images.remove(image)


def main():
    only = None; bake = True
    if '--' in sys.argv:
        for arg in sys.argv[sys.argv.index('--') + 1:]:
            if arg.startswith('--only='): only = set(arg[7:].split(','))
            if arg == '--no-bake': bake = False
    chosen = [f for f in FACTORIES if only is None or f.__name__ in only]
    for factory in chosen: save(factory())
    path = OUT / 'manifest.json'
    prior = json.loads(path.read_text()) if path.exists() else {}
    prior.update(MANIFEST)
    path.write_text(json.dumps(prior, indent=2) + '\n')
    if not bake: return
    bake_module.TILE = 256
    baked = {}
    for factory in chosen:
        if factory not in TREES: continue
        baked[factory.__name__] = bake_module.bake(factory)
        _lift(bake_module.OUT / (factory.__name__ + '_albedo.png'))
        print('IMPOSTOR COMPLETE', factory.__name__, baked[factory.__name__], flush=True)
    if baked:
        catalog_path = bake_module.OUT / 'catalog.json'
        catalog = json.loads(catalog_path.read_text()) if catalog_path.exists() else {}
        catalog.update(baked)
        catalog_path.write_text(json.dumps(catalog, indent=2) + '\n')


if __name__ == '__main__': main()
