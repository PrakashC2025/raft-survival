"""Exo suit: a complete skinned armour body for the survivor rig.
Usage: python suit.py <survivor.glb> <output folder> [texture size]
Front is +Z and up is +Y here, matching the survivor's T-pose."""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from sdf_kit import *

J = {}
def read_bones(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    for b in arm.data.bones:
        h = arm.matrix_world @ b.head_local
        J[b.name] = np.array((h.x, h.z, -h.y))

class Loft:
    """Body segment: rounded cross sections (half width, front, back) along Y."""
    def __init__(self, a, table, basis=None, power=2.3):
        self.a, self.basis, self.p = np.array(a, np.float32), np.eye(3) if basis is None else basis, power
        self.t = np.array(table, np.float32)
        from scipy.interpolate import PchipInterpolator
        fine = np.linspace(self.t[0, 0], self.t[-1, 0], 160)
        self.f = np.column_stack([fine, PchipInterpolator(self.t[:, 0], self.t[:, 1:])(fine)]).astype(np.float32)
        self.lo, self.hi = self.t[0, 0], self.t[-1, 0]
        self.bumps = []
    def local(self, P): return (P - self.a) @ self.basis.astype(np.float32)
    def dist(self, Q):
        y = np.clip(Q[..., 1], self.lo, self.hi)
        w, f, b = (np.interp(y, self.f[:, 0], self.f[:, i]).astype(np.float32) for i in (1, 2, 3))
        z = np.where(Q[..., 2] > 0, f, b)
        x_, z_ = np.abs(Q[..., 0]) / w, np.abs(Q[..., 2]) / z
        k = (x_ ** self.p + z_ ** self.p + 1e-9) ** (1 / self.p)
        r = np.hypot(Q[..., 0], Q[..., 2])
        d = r - r / np.maximum(k, 1e-4)
        d = np.where(k < .25, -np.minimum(w, z) * .75, d)
        for at, s, blend in self.bumps:
            q = (Q - np.array(at, np.float32)) / np.array(s, np.float32)
            d = smin(d, (np.linalg.norm(q, axis=-1) - 1) * min(s), blend)
        return d
    def size(self): return self.t[:, 1:].max() + max([0] + [abs(np.array(b[0])).max() * 0 + max(b[1]) for b in self.bumps])
    def world(self, p): return self.basis @ np.array(p, float) + self.a

def shell(loft, lo, hi, out, mat, bone, inner=-.010, tilt=(0, 0), region=None, bevel=.0045):
    """A plate that follows the segment between two heights. `region(Q)` is a
    distance in the segment's frame that trims the outline; edges are bevelled."""
    def fn(Q):
        d = loft.dist(Q)
        body = np.maximum(d - out, inner - d)
        ends = np.maximum(lo + tilt[0] * Q[..., 2] - Q[..., 1], Q[..., 1] - hi - tilt[1] * Q[..., 2])
        if region is not None: ends = np.maximum(ends, region(Q))
        a, b = d - out + bevel, ends + bevel
        rounded = np.minimum(np.maximum(a, b), 0) + np.sqrt(np.maximum(a, 0) ** 2 + np.maximum(b, 0) ** 2) - bevel
        return np.maximum(rounded, inner - d)
    m = loft.size() + out + .035
    pad = max(abs(tilt[0]), abs(tilt[1])) * m
    s = Solid(fn, (-m, lo - pad - .004, -m), (m, hi + pad + .004, m), mat, loft.a, loft.basis)
    s.bone = bone; return s

def on(bone, *solids):
    for s in solids: s.bone = bone
    return list(solids)

X = lambda Q: Q[..., 0]
Y = lambda Q: Q[..., 1]
Z = lambda Q: Q[..., 2]
def groove(solid, *shapes, soft=.0015): return solid.cut(*shapes, soft=soft)

# --------------------------------------------------------------------- torso
TORSO = Loft((0, 0, -.022), [(.86,.120,.085,.100),(.90,.150,.100,.118),(.96,.160,.108,.128),(1.02,.150,.104,.112),(1.09,.134,.098,.094),(1.17,.134,.104,.090),(1.25,.152,.122,.100),(1.33,.174,.136,.116),(1.40,.182,.130,.120),(1.445,.158,.104,.108),(1.480,.100,.076,.088),(1.50,.074,.068,.074),(1.60,.068,.066,.068)], power=2.35)
for s_ in (-1, 1):
    TORSO.bumps += [((s_*.082,1.362,.070),(.082,.062,.056),.022), ((s_*.10,1.385,-.070),(.080,.085,.045),.03), ((s_*.075,.935,-.085),(.070,.075,.050),.025)]

def torso():
    p = []
    under = shell(TORSO, .865, 1.60, 0, "undersuit", None, inner=-.02, bevel=.002); p.append(under)
    c = 1.352   # reactor height
    KEEL = [(0,.062),(.021,.040),(.026,-.012),(0,-.072),(-.026,-.012),(-.021,.040)]
    keel = lambda k, half, mat, z, r=.0015: plan([(x*k,y*(k+(1-k)*.35)) for x,y in KEEL], half, at=(0,c,z), mat=mat, r=r)
    hole = keel(1.32,.20,"dark",.20)
    for s in (-1, 1):
        pec = shell(TORSO, 1.272, 1.452, .0155, "pearl", "Chest", tilt=(-.10,-.35),
            region=lambda Q, s=s: np.maximum.reduce([.0045 - s*X(Q) + np.maximum(0, .060 - np.abs(Y(Q)-c))*.55, s*X(Q) - .176 - (Y(Q)-1.36)*.12, .012 - Z(Q), 1.292 - Y(Q) + (s*X(Q)-.05)*-.16]))
        groove(pec, hole, soft=.004)
        groove(pec, box((.16,.0034,.30),(s*.115,1.408,.12),r=.0004,turn=(0,0,s*-.20)), box((.0034,.10,.30),(s*.128,1.345,.12),r=.0004,turn=(0,0,s*.22)))
        p.append(pec)
        p.append(shell(TORSO, 1.408, 1.466, .0185, "navy", "Chest", tilt=(0,-.30), region=lambda Q, s=s: np.maximum.reduce([.052 - s*X(Q), s*X(Q)-.158, .020 - Z(Q), 1.414 - Y(Q) + (s*X(Q)-.05)*-.22, Y(Q) - 1.448 + (s*X(Q)-.05)*.22])))
        # Side ribs: overlapping lames
        for i in range(4):
            p.append(shell(TORSO, 1.262+.036*i, 1.262+.036*i+.032, .009+.0010*i, "plate", "Chest" if i > 0 else "Abdomen", tilt=(.10,.10), region=lambda Q, s=s: np.maximum(.128 - s*X(Q), np.abs(Z(Q)) - .085)))
        # Upper back plates, jet nozzles
        back = shell(TORSO, 1.250, 1.462, .0150, "pearl", "Chest", region=lambda Q, s=s: np.maximum.reduce([.020 - s*X(Q), Z(Q) + .012, s*X(Q) - .172, 1.262 - Y(Q) + (.16 - s*X(Q))*.30]))
        groove(back, rod((s*.088,1.352,-.05),(s*.088,1.352,-.30),.0375,flat=True), soft=.003)
        groove(back, box((.14,.0034,.3),(s*.10,1.415,-.15),r=.0004,turn=(0,0,s*-.12)), box((.14,.0034,.3),(s*.10,1.298,-.15),r=.0004,turn=(0,0,s*.22)))
        p.append(back)
        nozzle = ringed([(.0355,-.050),(.0355,.012),(.0330,.022),(.0275,.022),(.0245,.006),(.0225,-.012),(.0225,-.050)],(s*.088,1.352,-.150),"gunmetal",turn=(-math.pi/2-.25,0,0))
        p += on("Chest", nozzle, lathe([(.0228,-.016),(.012,-.013),(0,-.012)],(s*.088,1.352,-.150),"cyan_glow",turn=(-math.pi/2-.25,0,0)))
        for i in range(8):
            a = i/8*2*math.pi; at = np.array((s*.088,1.352,-.150)); m_ = rot(-math.pi/2-.25)
            p += on("Chest", box((.0050,.014,.0035), at + m_ @ np.array((math.cos(a)*.0262,.007,math.sin(a)*.0262)), "steel", r=.001, turn=m_ @ rot(0,-a,0)))
        # Abdomen: three flexing rows, front centre + flanks, then the back
        for i, bone in enumerate(("Spine","Abdomen","Abdomen")):
            lo = 1.094 + .058*i
            front = shell(TORSO, lo, lo+.0535, .0105+.0012*i, "pearl", bone, tilt=(-.10,-.10), region=lambda Q, s=s: np.maximum.reduce([.0032 - s*X(Q), s*X(Q) - .074 - (Y(Q)-1.1)*.10, -Z(Q)+.02]))
            groove(front, box((.0030,.05,.3),(s*.040,lo+.027,.12),r=.0003)); p.append(front)
            p.append(shell(TORSO, lo-.004, lo+.0475, .0085, "gunmetal", bone, tilt=(-.06,-.06), region=lambda Q, s=s: np.maximum(.078 + (Y(Q)-1.1)*.10 - s*X(Q), -Z(Q) - .045)))
            p.append(shell(TORSO, lo, lo+.0530, .0100, "pearl" if i == 2 else "plate", bone, region=lambda Q, s=s: np.maximum(.022 - s*X(Q), Z(Q) + .050)))
        # Hips
        p.append(shell(TORSO, .905, 1.055, .0170, "pearl", "Hips", tilt=(0,.0), region=lambda Q, s=s: np.maximum.reduce([.108 - s*X(Q), np.abs(Z(Q)+.005) - .078, .945 - Y(Q) + np.abs(Z(Q)+.005)*.6])))
        p.append(shell(TORSO, .880, 1.030, .0120, "plate", "Hips", region=lambda Q, s=s: np.maximum.reduce([.008 - s*X(Q), Z(Q) + .030, s*X(Q) - .125, .900 - Y(Q) + (s*X(Q)-.04)*.25])))
        tri = shell(TORSO, .905, 1.030, .0110, "plate", "Hips", region=lambda Q, s=s: np.maximum.reduce([.046 - s*X(Q) - (1.03-Y(Q))*.10, s*X(Q)-.118, .010 - Z(Q), .962 - Y(Q) + (.06 - s*X(Q))*.9])); p.append(tri)
        p += on("Hips", screw((s*.182,1.012,-.026),.010,(s,0,0),"amber"))
        # Collar bone hydraulics
        p += on("Chest", rod((s*.060,1.468,.040),(s*.135,1.448,.052),.0060,mat="steel"), rod((s*.078,1.4635,.043),(s*.120,1.453,.050),.0088,mat="navy",flat=True))
    p.append(shell(TORSO, 1.030, 1.084, .0165, "gunmetal", "Hips", bevel=.005))
    p.append(shell(TORSO, 1.040, 1.074, .0215, "navy", "Hips", region=lambda Q: np.maximum(np.abs(X(Q)) - .040 - (Y(Q)-1.04)*.4, -Z(Q))))
    p.append(shell(TORSO, .868, 1.030, .0165, "pearl", "Hips", region=lambda Q: np.maximum(np.abs(X(Q)) - .024 - np.maximum(0,(Y(Q)-.90))*.34, -Z(Q)+.0)))
    # Spine: stacked vertebrae with a light line
    for i in range(9):
        y = 1.098 + .042*i; b = -.022 - np.interp(y, TORSO.f[:,0], TORSO.f[:,3])
        bone = "Spine" if y < 1.19 else ("Abdomen" if y < 1.32 else "Chest")
        p += on(bone, box((.034,.034,.034),(0,y,b+.004),"gunmetal",r=.006), box((.010,.022,.008),(0,y,b-.0135),"cyan_glow" if i > 4 else "steel",r=.002))
    # Reactor
    z = -.022 + float(np.interp(c, TORSO.f[:,0], TORSO.f[:,2])) + .006
    p += on("Chest", keel(1.26,.016,"steel",z-.010,.003).cut(keel(1.02,.05,"dark",z)), keel(1.05,.010,"dark",z-.012), keel(.70,.008,"cyan_glow",z-.004,.003))
    for i in range(4):          # cooling ribs across the keel
        y = c+.034-.024*i; p += on("Chest", box((.050-.006*abs(i-1.2),.0030,.007),(0,y,z+.003),"navy",r=.001))
    for s in (-1,1):            # a line of light runs from the keel to each shoulder
        p.append(shell(TORSO, 1.30, 1.45, .0172, "cyan_glow", "Chest", region=lambda Q, s=s: np.maximum.reduce([.040 - s*X(Q), s*X(Q)-.150, np.abs(Y(Q)-1.345-(s*X(Q)-.04)*.62)-.0019, .02-Z(Q)]), bevel=.0008))
        p.append(shell(TORSO, 1.278, 1.340, .0195, "navy", "Chest", tilt=(-.10,0), region=lambda Q, s=s: np.maximum.reduce([.046 - s*X(Q), s*X(Q)-.150, Y(Q)-1.332+(s*X(Q)-.05)*.10, .02-Z(Q)])))
        for i in range(3): p[-1].cut(box((.040,.0044,.06),(s*.105,1.296+.0105*i,.12),r=.001,turn=(0,0,s*-.10)))
        p += on("Chest", pipe([(s*.120,1.255,.075),(s*.142,1.225,.055),(s*.138,1.180,.040),(s*.128,1.140,.045)],.0062,"rubber"))
    p.append(shell(TORSO, 1.262, 1.325, .0135, "navy", "Chest", region=lambda Q: np.maximum(np.abs(X(Q)) - .012 - np.maximum(0, Y(Q)-1.262)*.50, -Z(Q))))
    # Neck rings
    neck = Loft((0,0,-.012),[(1.44,.088,.078,.088),(1.475,.086,.076,.084),(1.50,.076,.070,.076),(1.60,.070,.068,.070)])
    p.append(shell(neck, 1.452, 1.486, .013, "pearl", "Chest", bevel=.006))
    for i in range(6): p.append(shell(neck, 1.489+.0155*i, 1.489+.0155*i+.012, .0065, "gunmetal", "Neck", bevel=.0045))
    return p

# ---------------------------------------------------------------------- head
def head():
    H = Loft((.004,0,-.004),[(1.545,.050,.070,.050),(1.560,.066,.088,.066),(1.590,.080,.104,.088),(1.635,.092,.110,.104),(1.685,.097,.108,.112),(1.735,.092,.098,.108),(1.775,.074,.074,.086),(1.803,.044,.040,.052),(1.815,.012,.012,.014)], power=2.25)
    p = [shell(H,1.548,1.812,.0,"dark","Head",inner=-.012,bevel=.004)]
    V = lambda Q: np.abs(X(Q)-.004)
    visor = lambda Q: np.maximum.reduce([1.640 + V(Q)*.36 - np.maximum(0,V(Q)-.055)*.9 - Y(Q), Y(Q) - 1.722 - V(Q)*.10 + np.maximum(0,V(Q)-.070)*1.3, -.012 - Z(Q)])
    chin = lambda Q: np.maximum.reduce([V(Q) - .050 + np.maximum(0,1.600-Y(Q))*.45, .022 - Z(Q), Y(Q) - 1.634 - V(Q)*.36])
    skull = shell(H,1.586,1.812,.0125,"pearl","Head",bevel=.003, region=lambda Q: np.maximum(-visor(Q) + .0024, -chin(Q) + .0020))
    for s in (-1,1):
        groove(skull, box((.0030,.25,.25),(.004+s*.030,1.80,-.02),r=.0003), box((.20,.0030,.20),(s*.10,1.690,-.110),r=.0003,turn=(.15,0,0)), box((.10,.0030,.16),(s*.075,1.752,.02),r=.0003,turn=(.30,0,s*-.35)))
        groove(skull, rod((s*.07,1.655,-.012),(s*.20,1.655,-.012),.0285,flat=True))
    p.append(skull)
    p.append(shell(H,1.620,1.760,.0105,"glass","Head",region=visor,bevel=.004))
    p.append(shell(H,1.630,1.745,.0116,"cyan_glow","Head",region=lambda Q: np.maximum.reduce([np.abs(Y(Q)-1.6835-V(Q)*.20)-.0021, V(Q)-.078, .0-Z(Q)]),bevel=.0008))
    for s in (-1,1):
        p.append(shell(H,1.700,1.760,.0185,"navy","Head",region=lambda Q, s=s: np.maximum.reduce([.006 - s*(X(Q)-.004), 1.7265 + V(Q)*.10 - np.maximum(0,V(Q)-.070)*1.3 - Y(Q), Y(Q) - 1.7405 - V(Q)*.16, -.02 - Z(Q)]),bevel=.003))   # brow
        p.append(shell(H,1.556,1.648,.0170,"navy","Head",region=lambda Q, s=s: np.maximum.reduce([.055 - s*X(Q) - np.maximum(0,1.640-Y(Q))*.40, -.040 - Z(Q), Y(Q) - 1.634 - np.maximum(0,.05-Z(Q))*.14])))              # jaw
        x = .004 + s*.104
        p += on("Head", lathe([(.0265,-.02),(.0265,.004),(.0235,.008),(.018,.008),(.016,.004),(0,.004)],(x,1.655,-.012),"gunmetal",turn=(0,0,-s*math.pi/2)), lathe([(.0125,0),(.0115,.008),(0,.0085)],(x,1.655,-.012),"cyan_glow",turn=(0,0,-s*math.pi/2)))
        fin = globals()["side"]([(.026,1.668),(.010,1.690),(-.060,1.742),(-.150,1.800),(-.138,1.768),(-.085,1.700),(-.040,1.655),(-.008,1.640)],.0050,at=(s*.113,0,0),mat="navy",r=.0022)
        fin.cut(globals()["side"]([(.000,1.678),(-.060,1.722),(-.108,1.752),(-.070,1.706),(-.020,1.668)],.0016,at=(s*.1185,0,0),r=.0005))
        p += on("Head", fin, globals()["side"]([(-.012,1.683),(-.060,1.718),(-.096,1.740),(-.058,1.708)],.0012,at=(s*.1175,0,0),mat="amber",r=.0004))
    breath = shell(H,1.552,1.660,.0200,"gunmetal","Head",region=chin,bevel=.004)
    for s in (-1,1):
        for i in range(3): groove(breath, box((.024,.0036,.06),(.004+s*(.022-.002*i),1.612-.0125*i,.115),r=.0008,turn=(0,0,s*.36)))
    p.append(breath)
    p += on("Head", globals()["side"]([(.112,1.738),(.090,1.778),(.030,1.822),(-.050,1.836),(-.120,1.800),(-.126,1.760),(-.09,1.76),(.0,1.79),(.08,1.745)],.0052,at=(.004,0,0),mat="navy",r=.0024))
    p.append(shell(H,1.560,1.625,.0145,"plate","Head",region=lambda Q: Z(Q) + .045))
    for i in range(3): p[-1].cut(box((.10,.0040,.08),(.004,1.578+.012*i,-.12),r=.001))
    return p

# ----------------------------------------------------------------------- arm
def arm(side):
    s = 1 if side == "L" else -1
    sh, el, wr = (J[n+"."+side] for n in ("UpperArm","LowerArm","Wrist"))
    U = Loft(sh, [(-.050,.056,.056,.056),(0,.066,.064,.064),(.06,.062,.062,.060),(.13,.055,.057,.054),(.20,.048,.049,.050),(.262,.045,.045,.047)], frame(sh, el))
    L_ = np.linalg.norm(wr - el)
    F = Loft(el, [(-.02,.044,.044,.046),(.03,.050,.050,.050),(.07,.053,.052,.052),(.14,.046,.045,.046),(.20,.037,.036,.037),(L_,.031,.031,.031),(L_+.03,.031,.030,.030)], frame(el, wr))
    up = lambda Q: s*X(Q)*-1   # the outside of the arm is up in the T-pose
    p = []
    # which way is world up in the local frame
    u = U.basis.T @ np.array((0,1,0.)); sign = 1 if u[0] > 0 else -1
    out = lambda Q: sign*X(Q)
    p += [shell(U,-.045,.255,0,"undersuit",None,inner=-.02,bevel=.002), shell(F,-.015,L_+.02,0,"undersuit",None,inner=-.02,bevel=.002)]
    ub, fb = "UpperArm."+side, "LowerArm."+side
    # Pauldron: three overlapping shells round the shoulder
    ball_ = Loft(sh, [(-.072,.032,.032,.032),(-.054,.068,.068,.068),(-.02,.089,.086,.086),(.02,.092,.088,.088),(.06,.084,.081,.081),(.085,.074,.071,.071)], U.basis)
    cap = shell(ball_,-.062,.030,.006,"pearl",ub,tilt=(0,0),region=lambda Q: -.030 - out(Q),bevel=.006)
    groove(cap, tube(.052,.0495,.2,(sh[0],sh[1]+.02,sh[2]),axis="y"))
    p += [cap, shell(ball_,.034,.062,.002,"navy",ub,region=lambda Q: -.050 - out(Q),bevel=.005), shell(ball_,.066,.084,.001,"pearl",ub,region=lambda Q: -.055 - out(Q),bevel=.005)]
    blade = shell(ball_,-.040,.052,.0165,"navy",ub,tilt=(.30,-.30),region=lambda Q: np.maximum(np.abs(Z(Q)) - .034 + np.maximum(0,Y(Q))*.35, .030 - out(Q)),bevel=.005)
    p += [blade, shell(ball_,-.018,.034,.0180,"cyan_glow",ub,region=lambda Q: np.maximum(np.abs(Z(Q)) - .0022, .030 - out(Q)),bevel=.0008)]
    p += on(ub, screw(sh+np.array((s*.004,.0985,0)),.012,(0,1,0),"amber"))
    # Upper arm: outer plate, inner dark plates
    a = shell(U,.090,.222,.0125,"pearl",ub,tilt=(.12,-.12),region=lambda Q: -.012 - out(Q)); groove(a, *[box((.0034,.2,.2),(sh[0]+s*(.135+.034*i),sh[1]+.08,sh[2]),r=.0003) for i in range(2)]); p.append(a)
    p.append(shell(U,.094,.214,.0085,"gunmetal",ub,region=lambda Q: out(Q) + .016))
    p.append(shell(U,.226,.246,.0105,"navy",ub,bevel=.005))
    # Elbow: hinge discs and a cop
    for d in (-1,1): p += on(fb, lathe([(.028,-.03),(.028,.004),(.023,.009),(.012,.009),(.010,.005),(0,.005)],el+np.array((0,0,d*.050)),"gunmetal",turn=(d*math.pi/2,0,0)), screw(el+np.array((0,0,d*.058)),.0075,(0,0,d),"amber"))
    p.append(shell(F,-.018,.030,.0145,"pearl",fb,region=lambda Q: .006 - out(Q),bevel=.006))
    # Gauntlet: two main shells, a raised spine with a light strip, cuff
    g = shell(F,.036,L_-.032,.0135,"navy",fb,tilt=(.10,0),region=lambda Q: .002 - out(Q))
    x0 = lambda t: el + (wr-el)*t
    groove(g, box((.0034,.2,.2),x0(.40)+np.array((0,.08,0)),r=.0003), box((.0034,.2,.2),x0(.72)+np.array((0,.08,0)),r=.0003)); p.append(g)
    g2 = shell(F,.036,L_-.032,.0120,"navy",fb,tilt=(-.10,0),region=lambda Q: out(Q) + .002)
    for i in range(4): groove(g2, box((.0050,.05,.034),x0(.34+.055*i)+np.array((0,-.055,0)),r=.001))
    p.append(g2)
    spine = shell(F,.050,L_-.050,.0215,"pearl",fb,tilt=(.3,-.1),region=lambda Q: np.maximum(np.abs(Z(Q)) - .0165 + (Y(Q)-.05)*.045, .010 - out(Q)),bevel=.004)
    strip = shell(F,.074,L_-.076,.0225,"cyan_glow",fb,region=lambda Q: np.maximum(np.abs(Z(Q)) - .0030, .010 - out(Q)),bevel=.001)
    p += [spine, strip]
    p += [shell(F,L_-.029,L_-.006,.0145,"amber",fb,bevel=.005), shell(F,L_-.004,L_+.012,.0060,"gunmetal","Wrist."+side,bevel=.004)]
    return p

def hand(side):
    s = 1 if side == "L" else -1
    w = J["Wrist."+side]; hb = "Wrist."+side
    knuckle = [J[n+"1."+side] for n in ("Index","Middle","Ring","Pinky")]
    reach = abs(knuckle[1][0] - w[0])
    # Palm block: x along the hand, thin in Y
    P0 = Loft(w, [(.0,.030,.022,.022),(.03,.036,.021,.021),(.07,.044,.020,.021),(reach-.012,.046,.018,.019),(reach+.004,.040,.015,.016)], frame(w, w+np.array((s,0,0)), (0,1,0)), power=2.8)
    side_z = (J["Index1."+side][2] + J["Pinky1."+side][2])/2 - w[2]
    P0.a = P0.a + np.array((0,0,side_z), np.float32)
    p = [shell(P0,.001,reach+.002,0,"undersuit",None,inner=-.02,bevel=.004)]
    back = shell(P0,.020,reach-.006,.0085,"navy",hb,region=lambda Q: np.maximum(np.abs(X(Q)) - .037, .004 - Z(Q)),bevel=.004)
    c = w + np.array((s*reach*.56,0,side_z))
    groove(back, *[box((.05,.05,.0026),c+np.array((s*.01,.03,z)),r=.0003) for z in (-.013,.013)], soft=.001)
    p += [back] + on(hb, box((.040,.008,.016),c+np.array((-s*.006,.0290,0)),"pearl",r=.003))
    p += on(hb, ringed([(.0135,-.02),(.0205,-.02),(.0205,.003),(.0180,.006),(.0145,.006),(.0135,.001)],c+np.array((0,-.0225,0)),"steel",turn=(math.pi,0,0)), lathe([(.0138,-.02),(.0138,-.0005),(0,.0015)],c+np.array((0,-.0225,0)),"cyan_glow",turn=(math.pi,0,0)))
    p.append(shell(P0,.016,reach-.010,.0050,"gunmetal",hb,region=lambda Q: Z(Q) + .008,bevel=.003).cut(rod(c,c+np.array((0,-.08,0)),.0208,flat=True)))
    for name, r in (("Index",.0102),("Middle",.0106),("Ring",.0100),("Pinky",.0088),("Thumb",.0118)):
        pts = [J["%s%d.%s" % (name, i, side)] for i in (1,2,3,4)]
        tip = pts[3] if name == "Thumb" else pts[3] + np.array((s*.004,0,0))
        pts[3] = tip
        for i in range(3):
            a, b = pts[i], pts[i+1]; bone = "%s%d.%s" % (name, i+1, side); rr = r*(1 - .07*i)
            p += on(bone, rod(a, b, rr*.92, rr*.86, "undersuit"))
            up = (0,1,0) if name != "Thumb" else (0,.75,.66)
            n = np.linalg.norm(b-a); m = frame(a, b, up)
            plate = Loft(a, [(0,rr,rr,rr),(n,rr*.93,rr*.93,rr*.93)], m, power=2.8)
            p.append(shell(plate,n*.10+(.002 if i else .004),n*(.90 if i < 2 else 1.02),.0030,("navy","pearl","navy")[i],bone,region=lambda Q: .001 - Z(Q),bevel=.0020))
            p += on(bone, rod(a - m[:,0]*rr*1.05, a + m[:,0]*rr*1.05, rr*.62, mat="gunmetal", flat=True))
    return p

# ----------------------------------------------------------------------- leg
def leg(side):
    s = 1 if side == "L" else -1
    hip, kn, an, toe = (J[n+"."+side] for n in ("UpperLeg","LowerLeg","Foot","Toe"))
    n1, n2 = np.linalg.norm(kn-hip), np.linalg.norm(an-kn)
    T = Loft(hip, [(-.045,.064,.072,.082),(.0,.084,.084,.092),(.07,.089,.091,.090),(.18,.081,.087,.080),(.30,.063,.066,.062),(n1-.03,.055,.058,.056),(n1+.02,.053,.056,.054)], frame(hip, kn))
    C = Loft(kn, [(-.02,.052,.054,.052),(.04,.054,.052,.058),(.11,.056,.050,.066),(.19,.049,.045,.058),(.29,.039,.039,.043),(n2-.02,.036,.038,.040),(n2+.03,.036,.040,.042)], frame(kn, an))
    lat = 1 if (T.basis.T @ np.array((s,0,0.)))[0] > 0 else -1
    out = lambda Q: lat*X(Q)
    tb, cb, fb = "UpperLeg."+side, "LowerLeg."+side, "Foot."+side
    p = [shell(T,-.040,n1+.01,0,"undersuit",None,inner=-.02,bevel=.002), shell(C,-.01,n2+.02,0,"undersuit",None,inner=-.02,bevel=.002)]
    front = shell(T,.055,n1-.070,.0145,"pearl",tb,tilt=(-.25,.15),region=lambda Q: np.maximum(np.abs(X(Q)) - .056 + Y(Q)*.045, .018 - Z(Q)))
    at = lambda t: hip + (kn-hip)*t
    groove(front, box((.0034,.30,.2),at(.45)+np.array((lat*0+.024,0,.09)),r=.0003), box((.0034,.30,.2),at(.45)+np.array((-.024,0,.09)),r=.0003), box((.2,.0034,.2),at(.70)+np.array((0,0,.09)),r=.0003)); p.append(front)
    outer = shell(T,.020,n1-.060,.0130,"pearl",tb,tilt=(0,0),region=lambda Q: np.maximum(.030 - out(Q), np.abs(Z(Q)+.008) - .044 + np.abs(Y(Q)-.17)*.10)); p.append(outer)
    p.append(shell(T,.075,n1-.115,.0170,"navy",tb,tilt=(.35,.35),region=lambda Q: np.maximum(.030 - out(Q), np.abs(Z(Q)+.008) - .0095)))
    for i in range(5): p.append(shell(T,.050+.052*i,.050+.052*i+.047,.0085,"gunmetal",tb,tilt=(.08,.08),region=lambda Q: np.maximum(out(Q) - .036, Z(Q) - .010)))
    p.append(shell(T,n1-.062,n1-.040,.0115,"navy",tb,bevel=.005))
    # Knee
    for d in (-1,1): p += on(cb, lathe([(.031,-.03),(.031,.004),(.026,.010),(.014,.010),(.012,.005),(0,.005)],kn+np.array((d*.058,0,-.004)),"gunmetal",turn=(0,0,-d*math.pi/2)), screw(kn+np.array((d*.067,0,-.004)),.0085,(d,0,0),"amber"))
    knee = shell(C,-.034,.046,.0190,"pearl",cb,tilt=(-.15,.25),region=lambda Q: np.maximum(np.abs(X(Q)) - .040 + np.abs(Y(Q)-.004)*.30, .012 - Z(Q)),bevel=.007)
    knee.cut(box((.2,.0034,.2),kn+np.array((0,-.006,.09)),r=.0003)); p.append(knee)
    # Shin and calf
    c_at = lambda t: kn + (an-kn)*t
    shin = shell(C,.060,n2-.040,.0145,"navy",cb,tilt=(.35,-.15),region=lambda Q: np.maximum(np.abs(X(Q)) - .044 + np.maximum(0,Y(Q)-.12)*.05, .006 - Z(Q)))
    groove(shin, box((.2,.0034,.2),c_at(.66)+np.array((0,0,.08)),r=.0003,turn=(.25,0,0))); p.append(shin)
    p.append(shell(C,.085,n2-.085,.0195,"pearl",cb,tilt=(.4,-.3),region=lambda Q: np.maximum(np.abs(X(Q)) - .0135 + Y(Q)*.018, .006 - Z(Q))))
    p.append(shell(C,.130,n2-.130,.0205,"cyan_glow",cb,region=lambda Q: np.maximum(np.abs(X(Q)) - .0028, .006 - Z(Q)),bevel=.001))
    calf = shell(C,.040,n2-.070,.0120,"pearl",cb,tilt=(-.2,.2),region=lambda Q: np.maximum(Z(Q) + .002, .0016 - np.abs(X(Q))))
    for i in range(4): groove(calf, box((.050,.0060,.06),c_at(.30+.055*i)+np.array((0,0,-.085)),r=.0015))
    p.append(calf)
    p.append(shell(C,n2-.066,n2-.040,.0125,"gunmetal",cb,region=lambda Q: Z(Q)+.0,bevel=.004))
    p.append(shell(C,n2-.036,n2-.014,.0125,"amber",cb,bevel=.005))
    for i in range(2): p.append(shell(C,n2-.011+.014*i,n2+.001+.014*i,.0075-.001*i,"gunmetal",fb,bevel=.0045))
    cx = c_at(.45)[0]; cy = c_at(1.0)[1]
    p += on(cb, globals()["side"]([(-.050,cy+.315),(-.088,cy+.290),(-.128,cy+.215),(-.112,cy+.200),(-.084,cy+.150),(-.040,cy+.130)],.0050,at=(cx,0,kn[2]),mat="navy",r=.0022))
    p.append(shell(T,.090,n1-.130,.0186,"cyan_glow",tb,tilt=(.35,.35),region=lambda Q: np.maximum(.030 - out(Q), np.abs(Z(Q)+.008) - .0026),bevel=.0008))
    # Boot: side outline kept inside a foot-shaped plan
    x = an[0]*.5 + toe[0]*.5; heel, tip = -.098, .188
    foot = [(x-.034,heel+.012),(x-.022,heel),(x+.022,heel),(x+.034,heel+.012),(x+.039,.02),(x+.049,.095),(x+.043,.150),(x+.020,tip),(x-.014,tip),(x-.040,.150),(x-.049,.095),(x-.039,.02)]
    outline = side_plan(foot)
    split = .085
    def part(points, half, mat, bone, grow=0, keep=None):
        q = globals()["side"](points, half, at=(x,0,0), mat=mat, r=.010); q.within(outline(grow), soft=.012)
        if keep: q.within(keep, soft=.004)
        q.bone = bone; return q
    upper = [(heel-.004,.018),(heel-.002,.075),(-.080,.118),(.012,.120),(.050,.092),(.110,.066),(.165,.050),(tip+.004,.034),(tip+.006,.018)]
    b1 = part(upper,.060,"navy",fb,0,box((.2,.3,.4),(x,.1,split-.2016),r=.001))
    groove(b1, box((.2,.0034,.12),(x,.050,-.060),r=.0004), box((.2,.2,.0034),(x,.05,-.028),r=.0004,turn=(-.25,0,0)))
    b2 = part(upper,.060,"navy","Toe."+side,0,box((.2,.3,.4),(x,.1,split+.2016),r=.001))
    groove(b2, box((.0034,.1,.2),(x-.018,.07,.15),r=.0004), box((.0034,.1,.2),(x+.018,.07,.15),r=.0004))
    sole = [(heel-.006,.002),(heel-.006,.020),(tip+.008,.020),(tip+.008,.008),(tip-.012,.001)]
    p += [b1, b2, part(sole,.060,"rubber",fb,.005,box((.2,.3,.4),(x,.1,split-.2008),r=.001)), part(sole,.060,"rubber","Toe."+side,.005,box((.2,.3,.4),(x,.1,split+.2008),r=.001))]
    p.append(part([(.128,.016),(.128,.068),(.165,.056),(tip+.009,.038),(tip+.009,.016)],.060,"pearl","Toe."+side,.004))
    p.append(part([(-.004,.110),(.030,.124),(.056,.098),(.082,.084),(.080,.070),(.0,.08)],.026,"plate",fb,0))
    p += on(fb, lathe([(.017,-.02),(.017,.004),(.013,.008),(0,.008)],(x+s*.040,.072,-.034),"gunmetal",turn=(0,0,-s*math.pi/2)))
    return p

def side_plan(points):
    def make(grow):
        pts = np.array(points, float)
        def fn(P): return np.maximum(_poly_(pts, P[...,0], P[...,2]) - grow, np.abs(P[...,1]-.07) - .09)
        return Solid(fn, (pts[:,0].min()-grow,-.02,pts[:,1].min()-grow), (pts[:,0].max()+grow,.16,pts[:,1].max()+grow))
    return make
import sdf_kit; _poly_ = sdf_kit._poly

def bind(lows, pieces, source, out):
    """Skin every reduced mesh: plates follow one bone, the undersuit bends."""
    from scipy.spatial import cKDTree
    kept = list(lows.values())
    bpy.ops.import_scene.gltf(filepath=source)
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    arm.animation_data_clear()
    for b in arm.pose.bones: b.matrix_basis.identity()
    pts, wts = [], []
    originals = [o for o in bpy.data.objects if o.type == "MESH" and o not in kept]
    for o in originals:
        if not o.vertex_groups or o.name.split(".")[0] in ("Eyes","Eyelashes","Hair"): continue
        names = [g.name for g in o.vertex_groups]
        for v in o.data.vertices:
            c = o.matrix_world @ v.co; pts.append((c.x, c.z, -c.y)); wts.append({names[g.group]: g.weight for g in v.groups if g.weight > .01})
    tree = cKDTree(np.array(pts))
    for low, piece in zip(kept, pieces):
        low.location = (0,0,0)
        v = np.empty(len(low.data.vertices)*3); low.data.vertices.foreach_get("co", v); v = v.reshape(-1,3)
        P = np.stack([v[:,0], v[:,2], -v[:,1]], 1).astype(np.float32)
        best, owner = np.full(len(P), 1e9), np.zeros(len(P), int)
        for i, solid in enumerate(piece.solids):
            l, h = solid.bounds(); near = ((P > l-.004) & (P < h+.004)).all(1)
            if not near.any(): continue
            d = np.abs(solid.dist(P[near])) + (0 if solid.bone else .0006); idx = np.where(near)[0]
            take = d < best[idx]; best[idx[take]] = d[take]; owner[idx[take]] = i
        dist, near = tree.query(P, k=6)
        # A plate is one rigid thing, so whole mesh islands share a bone.
        groups = {}
        for i in range(len(P)):
            bone = piece.solids[owner[i]].bone
            weights = {bone: 1.0} if bone else {}
            if not bone:
                for d, j in zip(dist[i], near[i]):
                    for name, w in wts[j].items(): weights[name] = weights.get(name, 0) + w/(d+.004)
                top = sorted(weights.items(), key=lambda kv: -kv[1])[:4]; total = sum(w for _, w in top); weights = {k: w/total for k, w in top}
            for name, w in weights.items(): groups.setdefault(name, []).append((i, w))
        for name, items in groups.items():
            g = low.vertex_groups.new(name=name)
            for i, w in items: g.add([i], w, "REPLACE")
    for o in originals: bpy.data.objects.remove(o)
    for o in list(bpy.data.objects):
        if o.type not in ("ARMATURE","MESH"): bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for low in kept: low.data.materials.clear(); low.select_set(True)
    bpy.context.view_layer.objects.active = kept[0]; bpy.ops.object.join()
    mesh = kept[0]; mesh.name = "ExoSuit"
    bpy.context.view_layer.update()
    mesh.parent = arm; mesh.matrix_parent_inverse = arm.matrix_world.inverted()
    m = mesh.modifiers.new("Armature","ARMATURE"); m.object = arm
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(out,"suit.glb"),use_selection=True,export_materials="NONE",export_tangents=True,export_animations=False,export_skins=True)
    print("suit triangles", len(mesh.data.polygons), flush=True)

def gauntlet():
    """First-person forearm armour: wrist at the origin, elbow toward +Z."""
    length = np.linalg.norm(J["Wrist.L"] - J["LowerArm.L"])
    J["UpperArm.G"], J["LowerArm.G"], J["Wrist.G"] = np.array((0,0,length+.30)), np.array((0,0,length+.02)), np.array((0,0,.02))
    keep = global_frame()
    parts = [q for q in arm("G") if q.bone in ("LowerArm.G","Wrist.G") or q.bone is None and q.at[2] < length + .1]
    global_frame(keep)
    return parts

def global_frame(value=None):
    """The gauntlet lies along Z, so its frame needs X as the front."""
    g = globals(); old = g["frame"]
    g["frame"] = value or (lambda a, b, front=(0,0,1): old(a, b, (1,0,0) if abs((np.subtract(b,a)/np.linalg.norm(np.subtract(b,a)))[2]) > .9 else front))
    return old

if __name__ == "__main__":
    source, out = sys.argv[1], sys.argv[2]
    read_bones(source)
    if os.environ.get("ONLY") == "Gauntlet":
        export("gauntlet", build("gauntlet", [Piece("Gauntlet",gauntlet(),step=.0011,faces=3200)], out, 1024, 2.0, True), out); sys.exit()
    pieces = [Piece("Torso",torso(),step=.0021,faces=7200), Piece("Head",head(),step=.0013,faces=4600)]
    for d in ("L","R"): pieces += [Piece("Arm"+d,arm(d),step=.0019,faces=2500), Piece("Hand"+d,hand(d),step=.0010,faces=2000), Piece("Leg"+d,leg(d),step=.0021,faces=3500)]
    if os.environ.get("ONLY"): pieces = [p for p in pieces if p.name in os.environ["ONLY"].split(",")]
    lows = build("suit", pieces, out, int(sys.argv[3]) if len(sys.argv) > 3 else 2048, 3.0, True)
    if os.environ.get("ONLY"): export("suit", lows, out)
    else: bind(lows, pieces, source, out)
