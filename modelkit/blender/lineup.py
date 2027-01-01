"""Optional editable overview of the complete animated roster, rebuilt from GLBs."""

import bpy
from pathlib import Path
from math import radians

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30
scene.frame_end = 48
rows = [
    "knight ranger mage reaper bard ghost skull",
    "slime skeleton archer bat spitter boar bombug",
    "builder smith healer monk tailor barkeep",
    "penguin snowling cogling kettle",
    "crab puffer boo candle",
    "slimeking morel titan",
    "yeti tick tock",
    "hermit countess",
]
for row, names in enumerate(rows):
    kinds = names.split()
    for col, name in enumerate(kinds):
        path = ROOT / "game" / "characters" / (name + ".glb")
        before = set(scene.objects)
        bpy.ops.import_scene.gltf(filepath=str(path), merge_vertices=True)
        imported = set(scene.objects) - before
        holder = bpy.data.objects.new(name.title(), None)
        scene.collection.objects.link(holder)
        for obj in imported:
            if not obj.parent:
                obj.parent = holder
            if obj.type == "MESH":
                for slot in obj.material_slots:
                    mat = slot.material
                    if not mat:
                        continue
                    for node in mat.node_tree.nodes:
                        if node.type == "TEX_IMAGE":
                            node.interpolation = "Closest"
        holder.location = (
            (col - (len(kinds) - 1) / 2) * (5 if row >= 5 else 2.65),
            [13, 10, 7, 4, 1, -4, -10, -16][row],
            0,
        )
bpy.ops.object.select_all(action="DESELECT")
scene.frame_set(1)
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        space = area.spaces.active
        space.shading.type = "SOLID"
        space.shading.color_type = "TEXTURE"
        space.overlay.show_overlays = False
        region = space.region_3d
        region.view_perspective = "ORTHO"
        region.view_distance = 30
        from mathutils import Euler

        region.view_rotation = Euler((radians(35), 0, 0)).to_quaternion()
        region.view_location = (0, -1, 1)
bpy.ops.file.pack_all()
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "lineup.blend"), compress=True)
