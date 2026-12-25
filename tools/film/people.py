"""Turns Microsoft Rocketbox avatars (MIT) and their motions into GLB actors for the film.
python people.py <Rocketbox checkout> <out folder>   (needs bpy)"""
import bpy, sys, os, glob
box, out = sys.argv[1:3]
ANIM = box + "/Assets/Animations/"
MOVES = {"run": "xy/{}_run_fast_01", "jog": "xy/m_run_neutral_01", "walk": "xy/{}_walk_neutral_01", "look": "static/{}_idle_look_around_01", "fear": "static/{}_idle_nervous_01", "calm": "static/{}"}
def load(path):
    before = set(bpy.data.objects); bpy.ops.import_scene.fbx(filepath=path, use_anim=True, ignore_leaf_bones=False, automatic_bone_orientation=False)
    return [o for o in bpy.data.objects if o not in before]
def convert(folder):
    name = os.path.basename(folder); sex = "f" if name.startswith("Female") else "m"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made = load(f"{folder}/Export/{name}.fbx"); rig = next(o for o in made if o.type == "ARMATURE")
    tex = {os.path.basename(p).split("_", 1)[1][:-4]: p for p in glob.glob(folder + "/Textures/*.tga")}
    for o in made:
        if o.type != "MESH": continue
        for slot in o.material_slots:
            m = slot.material; low = m.name.lower(); part = "opacity" if "opacity" in low else "head" if "head" in low else "body"
            m.use_nodes = True; t = m.node_tree; t.nodes.clear()
            o_ = t.nodes.new("ShaderNodeOutputMaterial"); b = t.nodes.new("ShaderNodeBsdfPrincipled"); t.links.new(b.outputs[0], o_.inputs[0])
            b.inputs["Roughness"].default_value = .55 if part == "head" else .8
            c = t.nodes.new("ShaderNodeTexImage"); c.image = bpy.data.images.load(tex.get(part + "_color", tex["head_color"])); t.links.new(c.outputs[0], b.inputs["Base Color"])
            if part == "opacity": t.links.new(c.outputs[1], b.inputs["Alpha"])
            elif part + "_normal" in tex:
                i = t.nodes.new("ShaderNodeTexImage"); i.image = bpy.data.images.load(tex[part + "_normal"]); i.image.colorspace_settings.name = "Non-Color"
                n = t.nodes.new("ShaderNodeNormalMap"); t.links.new(i.outputs[0], n.inputs["Color"]); t.links.new(n.outputs[0], b.inputs["Normal"])
    for img in bpy.data.images:
        if img.size[0] > 1024: img.scale(1024, 1024)
    rig.animation_data_clear(); rig.animation_data_create()
    names = {b.name for b in rig.data.bones}
    for move, file in MOVES.items():
        file = file.format(sex if move != "calm" else ("f_idle_breathe_01" if sex == "f" else "m_idle_neutral_01"))
        path = f"{ANIM}all_animations_max_motextr_{file}.max.fbx"
        extra = load(path); other = next(o for o in extra if o.type == "ARMATURE"); act = other.animation_data.action
        if move == "run": print(name, len(names), len(names & {b.name for b in other.data.bones}), tuple(rig.scale), tuple(other.scale), rig.matrix_world.to_euler(), other.matrix_world.to_euler())
        track = rig.animation_data.nla_tracks.new(); track.name = move
        strip = track.strips.new(move, int(act.frame_range[0]), act)
        for o in extra: bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.export_scene.gltf(filepath=f"{out}/{name}.glb", export_animation_mode="NLA_TRACKS", export_image_format="JPEG", export_jpeg_quality=88, export_yup=True, export_optimize_animation_size=True)
    print("made", name, os.path.getsize(f"{out}/{name}.glb") // 1024)
for folder in sorted(glob.glob(box + "/Assets/Avatars/*/*")):
    if os.path.isdir(folder + "/Export") and (len(sys.argv) < 4 or os.path.basename(folder) in sys.argv[3:]): convert(folder)
