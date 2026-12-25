"""Rest poses of the Rocketbox motions, for night.gd.   python people_rest.py <Rocketbox checkout> <people folder>"""
import bpy,sys,json
B=sys.argv[1]+"/Assets/Animations/all_animations_max_motextr_"
out={}
L=[(s,m,f.format(s)) for s in "fm" for m,f in {"run":"xy/{}_run_fast_01","walk":"xy/{}_walk_neutral_01","look":"static/{}_idle_look_around_01"}.items()]+[("f","jog","xy/m_run_neutral_01"),("m","jog","xy/m_run_neutral_01"),("f","calm","static/f_idle_breathe_01"),("m","calm","static/m_idle_neutral_01"),("f","fear","static/f_idle_nervous_01"),("m","fear","static/m_idle_nervous_01")]
for s,m,f in L:
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=B+f+".max.fbx",use_anim=True,ignore_leaf_bones=False,automatic_bone_orientation=False)
    r=next(o for o in bpy.data.objects if o.type=="ARMATURE"); d={}
    for b in r.data.bones:
        l=(b.parent.matrix_local.inverted() if b.parent else __import__("mathutils").Matrix())@b.matrix_local
        q=l.to_quaternion(); d[b.name]=[q.x,q.y,q.z,q.w,*l.translation]
    a=r.animation_data.action
    if s=="f" and m in("run","look"): 
        print(f,r.name,r.data.bones[0].name,len(d)); fc=[c for lay in a.layers for st in lay.strips for cb in st.channelbags for c in cb.fcurves]; print({c.data_path for c in fc if not c.data_path.startswith("pose")},a.frame_range[:])
        c=[c for c in fc if c.data_path.startswith("loc") or c.data_path.startswith("rot")]; print([(x.data_path,x.array_index,round(x.evaluate(1),3),round(x.evaluate(12),3)) for x in c])
        print([o.name for o in bpy.data.objects], d[r.data.bones[0].name])
    out[s+"_"+m]=d
json.dump(out,open(sys.argv[2]+"/rest.json","w"))
