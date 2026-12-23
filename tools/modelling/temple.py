"""The buried temple: an original model in the manner of an 11th century Chola
temple tower (square base, thirteen shrinking storeys of small shrines, an
octagonal neck, one great domed cap and a finial). Not a copy of a scan.
Usage: python temple.py <output.glb>   (Blender's Python; Y up, metres)"""
import sys, math
import numpy as np, bpy, bmesh

LOW = "--far" in sys.argv     # a light copy for when the temple is on the horizon
RNG = np.random.default_rng(1010)
V, F = [], []          # everything is one mesh; quads and polygons

def add(verts, faces):
    base = len(V); V.extend(map(tuple, verts)); F.extend(tuple(base + i for i in f) for f in faces)

def ring(profile, at=(0, 0), turn=0.0, sides=4, squash=(1, 1), corner=True, cap=True):
    """Stack of horizontal polygons. profile = [(half width, height)], Z up."""
    pts, n = [], sides
    k = 1 / math.cos(math.pi / n) if corner else 1.0
    for half, z in profile:
        for i in range(n):
            a = turn + (i + .5) * 2 * math.pi / n
            pts.append((at[0] + math.cos(a) * half * k * squash[0], at[1] + math.sin(a) * half * k * squash[1], z))
    faces = [(r*n+i, r*n+(i+1) % n, (r+1)*n+(i+1) % n, (r+1)*n+i) for r in range(len(profile)-1) for i in range(n)]
    if cap: faces.append(tuple((len(profile)-1)*n+i for i in range(n)))
    add(pts, faces)

def box(size, at, turn=0.0):
    c, s = math.cos(turn), math.sin(turn); h = [q / 2 for q in size]
    b = min(h) * .16; pts = []
    for z, inset in ((-h[2], 0), (h[2] - b, 0), (h[2], b)):
        for x, y in ((-1,-1),(1,-1),(1,1),(-1,1)):
            px, py = x * (h[0] - inset), y * (h[1] - inset)
            pts.append((at[0] + px*c - py*s, at[1] + px*s + py*c, at[2] + z))
    add(pts, [(r*4+i, r*4+(i+1) % 4, r*4+4+(i+1) % 4, r*4+4+i) for r in range(2) for i in range(4)] + [(8,9,10,11)])

def out(face, along, depth, z):
    """A point on one of the four faces: `along` it, `depth` from the centre."""
    c, s = [(1,0),(0,1),(-1,0),(0,-1)][face]
    return (c * depth - s * along, s * depth + c * along, z)

def arch(face, along, depth, z, size):
    """Horseshoe gable (kudu) with a sunken centre and a pointed crest."""
    if LOW and size < .3: return
    pts, n = [], 6
    for radius, push in ((size, 0), (size, size*.34), (size*.62, size*.34), (size*.56, size*.10)):
        for i in range(n + 1):
            a = -.32 + (math.pi + .64) * i / n
            lift = size * .42 * max(0, math.sin(a)) ** 7 if radius == size else 0
            p = out(face, along + math.cos(a) * radius, depth + push, z + math.sin(a) * radius + size*.25 + lift); pts.append(p)
    faces = [(r*(n+1)+i, r*(n+1)+i+1, (r+1)*(n+1)+i+1, (r+1)*(n+1)+i) for r in range(3) for i in range(n)]
    faces.append(tuple(3*(n+1)+i for i in range(n+1)))
    add(pts, faces)

def shrine(face, along, depth, z, wide, tall, long=False):
    """Miniature shrine on a storey: square with a dome, or long with a barrel roof."""
    x, y, _ = out(face, along, depth, z); turn = face * math.pi / 2
    w = wide * (1.75 if long else 1.0)
    box((wide*.86, w*.92, tall*.46), (x, y, z + tall*.23), turn)
    for q in (() if LOW else (-1, 1)):
        p = out(face, along + q*w*.38, depth + wide*.44, 0); box((wide*.10, wide*.12, tall*.42), (p[0], p[1], z + tall*.22), turn)
    box((wide*1.12, w*1.08, tall*.075), (x, y, z + tall*.49), turn)
    if long:
        pts, n = [], 6
        for e in (-1, 1):
            for i in range(n + 1):
                a = math.pi * i / n; r = wide*.52*(1+.10*math.sin(a*2)**2)
                pts.append(out(face, along + e*w*.47, depth + math.cos(a)*r, z + tall*.52 + math.sin(a)*tall*.36))
        add(pts, [(i, i+1, n+2+i, n+1+i) for i in range(n)] + [tuple(range(n+1)), tuple(range(2*n+1, n, -1))])
        for q in (() if LOW else (-.3, 0, .3)):
            p = out(face, along + q*w, depth, 0); ring([(wide*.07, z+tall*.86), (wide*.09, z+tall*.92), (.01, z+tall*1.04)], p[:2], sides=4)
    else:
        r = wide * .5
        ring([(r*.80, z+tall*.52), (r*1.10, z+tall*.64), (r*.95, z+tall*.82), (r*.40, z+tall*.94), (.01, z+tall*1.10)], (x, y), sides=4 if LOW else 8, cap=False)
    arch(face, along, depth + wide*.46, z + tall*.60, wide*.22)

def cornice(half, z, h, arches=0):
    """Curved overhanging eave (kapota) with little gables on it."""
    ring([(half, z), (half*1.03+.10*h, z+h*.10), (half+h*.95, z+h*.18), (half+h*.98, z+h*.34), (half+h*.70, z+h*.66), (half+h*.18, z+h*.92), (half, z+h)], cap=True)
    for face in range(4):
        for i in range(arches): arch(face, (i-(arches-1)/2)*half*2/arches, half + h*.62, z + h*.26, h*.42)

def tower():
    half, z = 5.4, 0.0
    # Moulded base courses
    ring([(6.1,0),(6.1,.5),(5.9,.6),(5.9,.9),(6.05,1.0),(6.05,1.25),(5.7,1.4),(5.7,1.75),(5.95,1.85),(5.95,2.1),(5.5,2.25)])
    z = 2.2
    # Two wall storeys with pilasters, niches and figures' ledges
    for storey in range(2):
        tall = 3.1
        ring([(half, z), (half, z + tall)])
        for face in range(4):
            for i in range(9):
                a = (i - 4) * half * .235; deep = .20 if i % 2 == 0 else .11
                if storey == 0 and face == 3 and i in (3, 4, 5): continue
                box((deep*2, .30, tall*.80), out(face, a, half + deep*.2, z + tall*.40), face*math.pi/2)
                box((deep*2.6, .46, .16), out(face, a, half + deep*.3, z + tall*.84), face*math.pi/2)
                box((deep*2.4, .40, .20), out(face, a, half + deep*.25, z + .12), face*math.pi/2)
                if i < 8 and i % 2 == 1:
                    mid = a
                    box((.16, .62, .12), out(face, mid, half + .12, z + tall*.26), face*math.pi/2)
                    arch(face, mid, half + .06, z + tall*.62, .26)
        cornice(half, z + tall, .62, 9); z += tall + .60
    # Thirteen storeys: each a wall, an eave and a row of small shrines
    count = 13; half = 4.95
    for tier in range(count):
        t = tier / count; tall = 1.02 - .30 * t
        ring([(half, z - .05), (half, z + tall*.52)])
        n = max(3, 9 - int(tier * .52)); n -= (n % 2 == 0)
        for face in range(4):
            for i in range(0 if LOW else n*2):
                box((.12, .09, tall*.46), out(face, (i - n + .5) * half / n, half + .02, z + tall*.24), face*math.pi/2)
        cornice(half, z + tall*.50, tall*.30, n)
        top = z + tall*.78; nxt = half - .272
        space = half * 2 / n
        for face in range(4):
            for i in range(n):
                if i == n - 1: continue                     # the next face owns this corner
                a = (i - (n-1)/2) * space if i else -(half - space*.22)
                if RNG.random() < .045 and tier > 1: continue  # lost to time
                long = i == n // 2 or (n >= 7 and i in (n//2 - 2, n//2 + 2))
                shrine(face, a, half - space*.22, top, space*(.60 if long else .66), tall*.80, long)
        z = top; half = nxt
    # Neck, great cap, lotus and finial
    ring([(half*1.02, z), (half*1.02, z+.30)]); z += .28
    ring([(half*.78, z), (half*.78, z+.85)], sides=8)
    for face in range(4): box((.5, .62, .7), out(face, 0, half*.78, z + .35), face*math.pi/2)
    z += .80; r = half * 1.02
    ring([(r*.80,z),(r*1.04,z+.10),(r*1.10,z+.24),(r*1.12,z+.55),(r*1.06,z+.95),(r*.90,z+1.35),(r*.62,z+1.70),(r*.34,z+1.90),(r*.30,z+1.96),(r*.42,z+2.04),(r*.36,z+2.14)], sides=8)
    for face in range(4): arch(face, 0, r*.98, z + .30, r*.40)
    z += 2.12
    ring([(.20,z),(.30,z+.10),(.16,z+.22),(.34,z+.42),(.42,z+.62),(.30,z+.84),(.11,z+.98),(.17,z+1.05),(.07,z+1.18),(.01,z+1.62)], sides=12, corner=False)
    return z + 1.6

def hall():
    """Pillared porch in front of the doorway (toward -Y), roof partly fallen."""
    for x in (-3.0, -1.1, 1.1, 3.0):
        for j, y in enumerate((-7.4, -9.6, -11.8)):
            broken = (x, j) in ((3.0, 2), (-1.1, 2)); tall = 3.4 if not broken else float(RNG.uniform(1.2, 2.2))
            box((.78,.78,.45), (x, y, 7.10)); ring([(.27,7.3),(.27,7.3+tall*.30),(.22,7.3+tall*.33),(.22,7.3+tall*.60),(.27,7.3+tall*.63),(.27,7.3+tall*.86)], (x, y), sides=8 )
            if not broken:
                ring([(.27,7.3+tall*.84),(.40,7.3+tall*.92),(.40,7.3+tall)], (x, y)); box((1.25,.42,.26), (x, y, 7.3+tall+.10)); box((.42,1.25,.24), (x, y, 7.3+tall+.11))
    for y in (-7.4, -9.6): box((8.0,.52,.40), (0, y, 11.02))
    box((8.6,2.6,.34), (0, -8.3, 11.38)); box((8.9,.40,.50), (0,-9.65,11.40))
    box((3.6,2.3,.32), (-2.5,-11.0,11.30), .06)
    # Fallen roof slab leaning on the floor
    a = len(V); box((3.2,2.2,.32), (0,0,0)); m = np.array(V[a:]); t = .62
    r = np.array([[1,0,0],[0,math.cos(t),-math.sin(t)],[0,math.sin(t),math.cos(t)]]); V[a:] = [tuple(p) for p in m @ r.T + np.array((2.3,-11.4,8.25))]

def bake(path):
    mesh = bpy.data.meshes.new("Temple"); mesh.from_pydata(V, [], F); mesh.validate(); mesh.update()
    bm = bmesh.new(); bm.from_mesh(mesh); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()
    # Old granite: nothing is perfectly straight any more.
    for v in bm.verts:
        p = v.co; v.co += .018 * __import__("mathutils").noise.noise_vector(p * 2.1) + .010 * __import__("mathutils").noise.noise_vector(p * 6.7)
    bm.to_mesh(mesh); bm.free()
    obj = bpy.data.objects.new("Temple", mesh); bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj; obj.select_set(True)
    for p in mesh.polygons: p.use_smooth = False
    # Occlusion goes into vertex colours, so the phone reads it for free.
    layer = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER"); mesh.color_attributes.active_color = layer
    scene = bpy.context.scene; scene.render.engine = "CYCLES"; scene.cycles.samples = 32; scene.cycles.device = "CPU"
    scene.render.bake.target = "VERTEX_COLORS"
    scene.world = scene.world or bpy.data.worlds.new("W"); scene.world.light_settings.distance = 2.2
    mat = bpy.data.materials.new("Granite"); mesh.materials.append(mat)
    bpy.ops.object.bake(type="AO")
    print("temple", len(mesh.vertices), "verts", len(mesh.polygons), "tris")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_vertex_color="ACTIVE", export_materials="NONE")

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    height = tower(); hall(); print("height", round(height, 1)); bake([a for a in sys.argv[1:] if not a.startswith("--")][0])
