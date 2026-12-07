"""Install the shared train visibility term without changing authored graphs.

Only detailed rolling stock is selected. The compiler carries the same extension
on subsequent full exports. No editor may be importing/running during this step.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INCLUDE = '#include "res://game/shaders/train_occlusion.gdshaderinc"'
TERM = ' AO = train_ambient_visibility(COLOR.rg);\n EMISSION = max(EMISSION, train_ceiling_emission(author_position.z));'


def extend(code):
    # Forward+ orients backface normals before the user's fragment code. The
    # old exporter flipped them a second time, lighting inner sheets from
    # below (especially obvious on the VB floor and coach ceiling panels).
    code = code.replace(' if (!FRONT_FACING) { NORMAL = -NORMAL; }\n', '')
    if INCLUDE in code:
        return code if 'train_ceiling_emission(author_position.z)' in code else code.replace(' AO = train_ambient_visibility(COLOR.rg);', TERM)
    code = code.replace('uniform mat4 author_from_mesh;', INCLUDE + '\nuniform mat4 author_from_mesh;', 1)
    end = code.rfind('}')
    assert 'void fragment()' in code and end > 0
    return code[:end] + TERM + '\n' + code[end:]


OLD_GLOW = ' EMISSION += train_window_glow(onboard_glass);\n'
# Distant coaches read as lit window bands; close up the (transparent) glass
# must not veil the interior or anything behind it.
PREVIOUS_GLOW = [' EMISSION += train_window_glow(onboard_glass) * mix(0.3, 1.0, smoothstep(12.0, 40.0, length(VERTEX)));\n']
GLOW = ' EMISSION += train_window_glow(onboard_glass) * mix(0.15, 1.0, smoothstep(12.0, 40.0, length(VERTEX)));'


def glow(code, key):
    """Coach glass glows warm at night from outside; the runtime sets
    window_glow only on glass materials (not the loco cab)."""
    for old in [OLD_GLOW] + PREVIOUS_GLOW:
        code = code.replace(old, '')
    if key.startswith('wap7') or 'uniform bool onboard_glass' not in code or GLOW in code:
        return code
    end = code.rfind('}')
    return code[:end] + GLOW + '\n' + code[end:]


if __name__ == '__main__':
    catalogue = json.loads((ROOT / 'assets/models/ported/manifest.json').read_text())
    count = 0
    for key, spec in catalogue.items():
        if not spec.get('detailed_materials') or not key.startswith(('wap7', 'lhb_', 'icf_', 'vb_')):
            continue
        folder = ROOT / 'assets/models/ported' / (key + '_detail')
        index = json.loads((folder / 'materials.json').read_text())
        for name in {entry['shader'] for entry in index['materials']}:
            path = folder / 'shaders' / name
            path.write_text(glow(extend(path.read_text()), key), newline='\n')
            count += 1
        staged = ROOT / '.local' / (key + '-materials.json')
        if staged.exists():
            entries = json.loads(staged.read_text())
            for entry in entries:
                entry['code'] = glow(extend(entry['code']), key)
            staged.write_text(json.dumps(entries, indent=2) + '\n', newline='\n')
    print('Shared train occlusion installed in', count, 'authored shaders')
