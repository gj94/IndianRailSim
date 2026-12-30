"""How Godot is to read the new people's pieces: writes the .import file beside every model and map in
assets/models/passengers/ that has none (or all of them with --all). Run it before `godot --headless --import`:
    py tools/blender/people/godot_imports.py [--all]
Models: no levels of detail of the engine's own (we bring three), no shadow copies, tangents kept.
Maps: compressed for the graphics card in the better way (BC7; normals BC5), with mipmaps.
fabrics/ is not read by the game itself: tools/pack_people.gd packs it into one array."""
import os, sys
HERE = os.path.normpath(os.path.join(os.path.dirname(__file__), "../../../assets/models/passengers"))
MODEL = """[remap]

importer="scene"
importer_version=1
type="PackedScene"

[deps]

source_file="res://assets/models/passengers/{name}"

[params]

nodes/root_type=""
nodes/root_name=""
nodes/root_script=null
nodes/apply_root_scale=true
nodes/root_scale=1.0
nodes/import_as_skeleton_bones=false
nodes/use_name_suffixes=false
nodes/use_node_type_suffixes=false
meshes/ensure_tangents=true
meshes/generate_lods=false
meshes/create_shadow_meshes=false
meshes/light_baking=0
meshes/lightmap_texel_size=0.2
meshes/force_disable_compression=false
skins/use_named_skins=true
animation/import=false
import_script/path=""
materials/extract=0
_subresources={{}}
gltf/naming_version=2
gltf/embedded_image_handling=0
"""
MAP = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/models/passengers/{name}"

[params]

compress/mode=2
compress/high_quality=true
compress/normal_map={normal}
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border={border}
process/premult_alpha=false
process/size_limit={limit}
detect_3d/compress_to=0
"""
# How large a map is kept in the game (the files stay as they are): the folds of an outfit's sitting cut need less.
def limit(name):
    if "_sit_" in name: return 1024
    return 2048

def write(folder, rel, everything):
    for f in sorted(os.listdir(folder)):
        p = os.path.join(folder, f)
        if os.path.isdir(p):
            if f != "fabrics": write(p, rel + f + "/", everything)
            continue
        out = p + ".import"
        if os.path.exists(out) and not everything: continue
        stem, ext = os.path.splitext(f)
        if ext == ".glb": text = MODEL.format(name=rel + f)
        elif ext in (".webp", ".png"):
            text = MAP.format(name=rel + f, normal=1 if stem.endswith("_normal") else 2, border="true" if stem.endswith("_colour") else "false", limit=limit(stem))
        else: continue
        open(out, "w", newline="\n").write(text); print("wrote", rel + f + ".import")

if __name__ == "__main__":
    open(os.path.join(HERE, "fabrics", ".gdignore"), "w").close()
    write(HERE, "", "--all" in sys.argv)
