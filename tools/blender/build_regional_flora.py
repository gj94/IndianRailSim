"""Build the new lines' plants (scenery_regional.py): GLB models, manifest entries
and eight-view impostor atlases (256 px views: 1024 x 512 atlases).

  blender --background --factory-startup --python tools/blender/build_regional_flora.py [-- --only=a,b]
"""
import json, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_scenery
from build_scenery import save, MANIFEST, OUT
import bake_scenery_impostors as bake_module
from scenery_regional import FACTORIES

def main():
    only = None
    if '--' in sys.argv:
        for arg in sys.argv[sys.argv.index('--') + 1:]:
            if arg.startswith('--only='): only = set(arg[7:].split(','))
    chosen = [f for f in FACTORIES if only is None or f.__name__ in only]
    for factory in chosen: save(factory())
    path = OUT / 'manifest.json'
    prior = json.loads(path.read_text()) if path.exists() else {}
    prior.update(MANIFEST)
    path.write_text(json.dumps(prior, indent=2) + '\n')
    bake_module.TILE = 256
    catalog_path = bake_module.OUT / 'catalog.json'
    catalog = json.loads(catalog_path.read_text()) if catalog_path.exists() else {}
    for factory in chosen:
        catalog[factory.__name__] = bake_module.bake(factory)
        print('IMPOSTOR COMPLETE', factory.__name__, catalog[factory.__name__], flush=True)
    catalog_path.write_text(json.dumps(catalog, indent=2) + '\n')

if __name__ == '__main__': main()
