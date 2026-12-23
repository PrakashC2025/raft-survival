"""AEON's machines: Skimmer, Stalker and Warden, plus the story terminal.
Every function builds one moving part in its own frame (Godot axes, facing -Z).
Usage: python robots.py <skimmer|stalker|warden|terminal> <output folder> [size]"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from sdf_kit import *
from sdf_kit import _basis
PI = math.pi; TAU = 2 * PI
cos, sin = math.cos, math.sin
WHITE, GREY, DARK, ORANGE, STEEL, RED = "armour", "plate", "dark", "orange", "steel", "red_glow"
V = lambda x, y, z=0.0: np.array((x, y, z), float)
ZERO, ONE = V(0,0,0), V(1,1,1)

class Kit:
    """Adds machined detail to plain shapes: seams, screws, vents, lips."""
    def __init__(self): self.parts = []
    def add(self, *s): self.parts += s; return s[0]
    def box(self, size, at, mat, metal=.5, turn=ZERO, chamfer=-1, taper=1.0, glow=False):
        size = np.array(size, float); small = size.min()
        r = max(chamfer if chamfer >= 0 else small * .16, small * .17)
        b = self.add(box(size, at, mat, r=min(r, small * .46), turn=tuple(turn), taper=taper))
        if glow or mat == RED: return b
        m = rot(*turn); thin = int(np.argmin(size)); wide = [i for i in range(3) if i != thin]
        u, v = wide; su, sv = size[u], size[v]
        axis = np.eye(3)
        k = min(1.0, taper)
        if min(su, sv) > .085 and mat in (WHITE, ORANGE, GREY):
            for side_ in (-1, 1):
                face = at + m @ (axis[thin] * side_ * size[thin] / 2)
                g = max(.0032, min(su, sv) * .016)
                # A framed panel: four seams, then a screw near each corner.
                for a, b_, sa, sb in ((u, v, su, sv), (v, u, sv, su)):
                    for q in (-1, 1):
                        shape = np.full(3, g * 1.6); shape[a] = sa * (.70 if a != 1 else .72) * k; shape[thin] = g * 2.6 + size[thin] * (1 - k) * .5
                        b.cut(box(shape, face + m @ (axis[b_] * q * sb * .36 * k), r=g * .3, turn=m), soft=g * .5)
                if min(su, sv) > .13:
                    radius = min(.014, min(su, sv) * .035)
                    for p in (-1, 1):
                        for q in (-1, 1):
                            spot = face + m @ (axis[u] * p * su * .30 * k + axis[v] * q * sv * .30 * k)
                            self.add(screw(spot - m @ axis[thin] * side_ * radius * .2, radius, m @ (axis[thin] * side_)))
        if mat == GREY and max(su, sv) > .26 and min(su, sv) > .14:
            for side_ in (-1, 1):
                face = at + m @ (axis[thin] * side_ * size[thin] / 2)
                for i in range(4):
                    shape = np.zeros(3); shape[thin] = .05; long = u if su > sv else v; other = v if long == u else u
                    shape[other] = size[other] * .36 * k; shape[long] = .014
                    b.cut(box(shape, face + m @ (axis[long] * (i - 1.5) * .030), r=.004, turn=m), soft=.003)
        return b
    def lathe(self, profile, at, mat, metal=.6, turn=ZERO, sides=0, glow=False, squash=ONE):
        pts = [(float(p[0]), float(p[1])) for p in profile]
        if pts[0][1] > pts[-1][1]: pts = pts[::-1]
        s = self.add(lathe(pts, tuple(at), mat, turn=tuple(turn), r=0))
        wide = max(p[0] for p in pts); low, high = pts[0][1], pts[-1][1]
        if wide > .10 and high - low > .09 and mat in (STEEL, DARK):
            # Turned drums: machined grooves round the rim and bolts on the caps.
            m = rot(*turn)
            for q in (.32, .68):
                y = low + (high - low) * q
                s.cut(ringed([(wide-.006,y-.004),(wide+.02,y-.004),(wide+.02,y+.004),(wide-.006,y+.004)], tuple(at), turn=tuple(turn)), soft=.002)
            for y, way in ((low, -1), (high, 1)):
                for i in range(6):
                    a = i / 6 * TAU
                    self.add(screw(np.array(at) + m @ V(cos(a)*wide*.62, y, sin(a)*wide*.62), wide*.07, m @ V(0, way, 0), "gunmetal", True))
        return s
    def rod(self, a, b, radius, mat, metal=.7, end=-1.0, sides=0, glow=False):
        end = radius if end < 0 else end
        a, b = np.array(a, float), np.array(b, float); d = b - a; n = np.linalg.norm(d)
        s = self.add(rod(a, b, radius, end, mat, flat=end > .012))
        if radius > .017 and n > .25 and mat != ORANGE:
            # Pistons get a polished ram and collars.
            t = d / n; mid = a + t * n * .52
            self.add(rod(a + t * n * .06, mid, radius * 1.32, radius * 1.26, "plate" if mat == STEEL else "gunmetal", flat=True))
            self.add(rod(mid - t * radius * .5, mid + t * radius * .5, radius * 1.52, mat="steel" if mat != STEEL else "copper", flat=True))
        return s
    def ball(self, radius, at, mat, metal=.6, glow=False, squash=ONE, sides=0): return self.add(ball(radius, tuple(at), mat, tuple(squash)))
    def ring(self, radius, thick, at, mat, metal=.6, turn=ZERO, sides=0, glow=False, depth=-1.0):
        h = thick if depth < 0 else depth * .5; c = min(thick, h) * .45
        s = self.add(ringed([(radius-thick+c,-h),(radius+thick-c,-h),(radius+thick,-h+c),(radius+thick,h-c),(radius+thick-c,h),(radius-thick+c,h),(radius-thick,h-c),(radius-thick,-h+c)], tuple(at), mat, turn=tuple(turn)))
        if h > .04 and radius > .1:
            m = rot(*turn)
            for i in range(12):
                a = i / 12 * TAU; out = m @ V(math.cos(a), 0, math.sin(a))
                self.add(screw(np.array(at) + out * (radius + thick), .0065, out))
            s.cut(ringed([(radius+thick-.004,-.0022),(radius+thick+.01,-.0022),(radius+thick+.01,.0022),(radius+thick-.004,.0022)], tuple(at), turn=tuple(turn)), soft=.001)
        return s
    def bolts(self, points, radius, turn=ZERO):
        for p in points: self.add(screw(p, radius, rot(*turn) @ V(0, 1, 0), hexed=True))

def terminal():
    k = Kit()
    k.box(V(.78,.16,.62),V(0,.06,0),DARK,.5)
    k.box(V(.50,1.30,.34),V(0,.76,0),WHITE,.25,V(-.10,0,0),.05,.82)
    k.box(V(.40,.50,.05),V(0,1.02,.175),DARK,.4,V(-.28,0,0),.02)
    k.box(V(.33,.40,.02),V(0,1.03,.206),Color(.02,.05,.06),.2,V(-.28,0,0),.006)
    for line in range(5): k.box(V(.26-.05*(line%3),.018,.006),V(-.02-.025*(line%3),1.15-line*.055,.184+line*.016),RED,0,V(-.28,0,0),.002,1.0,True)
    k.ring(.085,.016,V(0,1.36,.10),STEEL,.8,V(PI/2-.2,0,0))
    k.ball(.062,V(0,1.36,.10),RED,0,True)
    k.box(V(.54,.05,.36),V(0,.42,.03),ORANGE,.2,V(-.10,0,0),.008)
    for side in [-1.0,1.0]:
        k.rod(V(side*.29,.12,.02),V(side*.24,1.25,-.10),.022,STEEL,.8)
        k.rod(V(side*.12,1.38,-.10),V(side*.17,1.86,-.16),.010,DARK,.6,.004)
    return k.parts

def skimmer_hull():
    k = Kit()
    # Hull: layered plates over a dark core.
    k.box(V(.34,.17,.62),V(0,0,.02),DARK,.5)
    k.box(V(.40,.09,.50),V(0,.075,.03),WHITE,.25,V(-.05,0,0),.03,.72)
    k.box(V(.30,.07,.26),V(0,.05,-.31),WHITE,.25,V(.32,0,0),.02,.8)
    k.box(V(.10,.018,.40),V(0,.128,.04),ORANGE,.2,V(-.05,0,0),.005)
    k.box(V(.36,.06,.40),V(0,-.075,.02),GREY,.5,ZERO,.02)
    for side in [-1.0,1.0]:
        k.box(V(.03,.10,.34),V(side*.195,.01,.03),STEEL,.7,V(0,0,side*-.2),.008)
        # Cooling louvres
        for slot in range(4): k.box(V(.05,.010,.028),V(side*.118,.122,.10+slot*.045),DARK,.3,V(-.05,0,0),.002)
        # Pylon and duct
        k.box(V(.26,.045,.15),V(side*.28,.02,.02),GREY,.6,V(0,0,side*.06),.012)
        k.rod(V(side*.18,-.03,.10),V(side*.40,-.01,.13),.014,STEEL)
        k.ring(.225,.026,V(side*.56,.02,.02),WHITE,.3,ZERO,24,False,.13)
        k.ring(.205,.012,V(side*.56,-.035,.02),DARK,.4,ZERO,24,False,.03)
        k.box(V(.07,.05,.16),V(side*.795,.02,.02),ORANGE,.2,ZERO,.014)
        k.box(V(.012,.018,.09),V(side*.832,.02,.02),RED,.0,ZERO,.003,1.0,True)
        for spoke in range(3):
            a = float(spoke)/3.0*TAU+.3
            k.rod(V(side*.56,-.045,.02),V(side*.56+cos(a)*.21,-.045,.02+sin(a)*.21),.009,STEEL,.7,-1.0,6)
        k.lathe(([V(.045,-.06),V(.045,.01),V(.02,.045),V(0,.045)]),V(side*.56,0,.02),GREY,.7,ZERO,12)
    # Optic: hooded lens in a socket, plus two range lamps.
    k.lathe(([V(.088,0),V(.088,.07),V(.066,.085),V(.060,.05)]),V(0,-.005,-.37),DARK,.7,V(-PI/2,0,0),18)
    k.ball(.060,V(0,-.005,-.425),RED,0.0,True)
    k.box(V(.20,.022,.09),V(0,.082,-.435),WHITE,.3,V(.22,0,0),.006)
    for side in [-1.0,1.0]: k.ball(.017,V(side*.115,.015,-.425),RED,0.0,True,ONE,8)
    # Chin gun on a yoke.
    k.lathe(([V(.055,0),V(.055,.05),V(0,.05)]),V(0,-.15,-.10),STEEL,.8,ZERO,12)
    k.box(V(.085,.07,.24),V(0,-.165,-.14),DARK,.6,ZERO,.012)
    for side in [-1.0,1.0]:
        k.rod(V(side*.022,-.165,-.25),V(side*.022,-.165,-.47),.013,STEEL,.85)
        k.ring(.016,.006,V(side*.022,-.165,-.455),DARK,.7,V(PI/2,0,0),10)
    # Tail: fin, battery, antennae.
    k.box(V(.022,.20,.17),V(0,.17,.31),WHITE,.3,V(.42,0,0),.006,.6)
    k.box(V(.024,.05,.05),V(0,.255,.355),ORANGE,.2,V(.42,0,0),.005)
    k.box(V(.22,.10,.10),V(0,-.01,.355),STEEL,.6,ZERO,.016)
    k.box(V(.14,.025,.012),V(0,.005,.41),RED,0,ZERO,.003,1.0,True)
    for side in [-1.0,1.0]: k.rod(V(side*.10,.09,.24),V(side*.16,.30,.40),.005,DARK,.4,.002,5)
    k.bolts([V(.15,.112,-.12),V(-.15,.112,-.12),V(.13,.125,.22),V(-.13,.125,.22)],.011)
    return k.parts

def rotor():
    k = Kit()
    for blade in range(5):
        a = float(blade)/5.0*TAU
        k.box(V(.165,.006,.052),V(cos(a)*.112,.02,-sin(a)*.112),DARK,.4,V(.42,a,0),.002)
    return k.parts

def stalker_body():
    k = Kit()
    k.box(V(.52,.24,.92),ZERO,DARK,.5,ZERO,.05)
    k.box(V(.62,.13,.66),V(0,.115,.04),WHITE,.3,ZERO,.035,.8)
    k.box(V(.50,.20,.20),V(0,.03,-.47),WHITE,.3,V(.35,0,0),.03,.85)
    k.box(V(.36,.05,.03),V(0,-.005,-.585),RED,0,V(.35,0,0),.006,1.0,True)
    k.box(V(.46,.22,.18),V(0,.05,.50),GREY,.6,V(-.25,0,0),.03)
    for side in [-1.0,1.0]:
        k.box(V(.06,.17,.50),V(side*.30,.03,.0),GREY,.55,V(0,0,side*-.18),.016)
        k.box(V(.064,.05,.20),V(side*.315,.06,.0),ORANGE,.2,V(0,0,side*-.18),.01)
        for z in [-.36,.36]:
            k.lathe(([V(.13,-.10),V(.13,.07),V(.09,.10),V(0,.10)]),V(side*.34,-.02,z),STEEL,.8,ZERO,16)
        # Exhaust stacks
        k.rod(V(side*.15,.10,.50),V(side*.17,.36,.62),.038,STEEL,.8,.034,12)
        k.ring(.034,.010,V(side*.17,.355,.618),DARK,.7,V(.43,0,0),12)
    for slot in range(5): k.box(V(.30,.014,.03),V(0,.135-slot*.036,.60),DARK,.4,V(-.25,0,0),.003)
    k.box(V(.10,.05,.02),V(0,.17,.585),RED,0,V(-.25,0,0),.004,1.0,True)
    k.bolts([V(.22,.185,-.20),V(-.22,.185,-.20),V(.22,.185,.27),V(-.22,.185,.27)],.018)
    return k.parts

def stalker_turret():
    k = Kit()
    k.lathe(([V(.20,-.09),V(.20,-.03),V(.15,0),V(0,0)]),ZERO,STEEL,.8,ZERO,20)
    k.box(V(.34,.22,.44),V(0,.11,0),DARK,.5,ZERO,.04)
    k.box(V(.38,.09,.42),V(0,.215,.02),WHITE,.3,V(-.06,0,0),.03,.72)
    k.box(V(.30,.14,.08),V(0,.13,-.23),GREY,.5,V(.2,0,0),.02)
    k.lathe(([V(.075,0),V(.075,.06),V(.055,.075),V(.05,.04)]),V(0,.135,-.25),DARK,.7,V(-PI/2,0,0),18)
    k.ball(.052,V(0,.135,-.30),RED,0,True)
    for side in [-1.0,1.0]:
        k.ball(.02,V(side*.105,.16,-.275),RED,0,True,ONE,8)
        k.box(V(.10,.13,.36),V(side*.245,.10,-.02),GREY,.6,ZERO,.02)
        k.box(V(.104,.035,.20),V(side*.245,.155,-.0),ORANGE,.2,ZERO,.008)
        k.rod(V(side*.245,.095,-.18),V(side*.245,.095,-.62),.024,STEEL,.85,.021)
        k.rod(V(side*.245,.095,-.20),V(side*.245,.095,-.40),.036,DARK,.6)
        k.ring(.026,.010,V(side*.245,.095,-.60),DARK,.7,V(PI/2,0,0),12,False,.05)
    k.rod(V(.11,.24,.14),V(.13,.62,.24),.006,DARK,.4,.002,5)
    k.ball(.012,V(.13,.62,.24),RED,0,True,ONE,6)
    return k.parts

def stalker_thigh():
    k = Kit()
    knee = V(0,.26,-.52)
    k.ball(.085,ZERO,STEEL,.8)
    k.rod(ZERO,knee,.05,DARK,.6,.04)
    k.box(V(.13,.07,.40),V(0,.18,-.27),WHITE,.3,V(.46,0,0),.02)
    k.box(V(.05,.074,.16),V(0,.185,-.27),ORANGE,.2,V(.46,0,0),.006)
    k.rod(V(.055,-.02,-.08),V(.055,.17,-.45),.018,STEEL,.9,-1.0,8)
    k.rod(V(-.055,-.02,-.08),V(-.055,.17,-.45),.018,STEEL,.9,-1.0,8)
    k.lathe(([V(0,-.08),V(.066,-.08),V(.066,.08),V(0,.08)]),knee,GREY,.8,V(0,0,PI/2),14)
    return k.parts

def stalker_shin():
    k = Kit()
    foot = V(0,-1.24,-.16)
    k.rod(ZERO,foot,.046,DARK,.6,.026)
    k.box(V(.12,.56,.075),V(0,-.36,-.10),WHITE,.3,V(-.13,0,0),.02,1.15)
    k.box(V(.04,.20,.08),V(0,-.30,-.098),ORANGE,.2,V(-.13,0,0),.006)
    k.rod(V(0,-.12,.05),V(0,-.78,-.04),.016,STEEL,.9,-1.0,8)
    k.ball(.052,foot,STEEL,.8,False,ONE,10)
    for claw in range(3):
        a = -PI/2+(claw-1)*.95
        k.rod(foot,foot+V(cos(a)*.17,-.045,sin(a)*.17),.032,GREY,.7,.008,7)
    k.rod(foot,foot+V(0,-.045,.12),.028,GREY,.7,.008,7)
    return k.parts

def warden_pelvis():
    k = Kit()
    k.box(V(.56,.28,.42),ZERO,DARK,.6,ZERO,.05)
    k.box(V(.30,.34,.10),V(0,-.08,-.23),WHITE,.3,V(.1,0,0),.03,1.3)
    k.box(V(.10,.20,.104),V(0,-.06,-.235),ORANGE,.2,V(.1,0,0),.01)
    k.lathe(([V(.24,0),V(.24,.10),V(.17,.16),V(.17,.26)]),V(0,.10,0),STEEL,.8,ZERO,18)
    for side in [-1.0,1.0]:
        k.lathe(([V(0,-.12),V(.17,-.12),V(.17,.12),V(0,.12)]),V(side*.33,-.08,0),STEEL,.8,V(0,0,PI/2),18)
        k.box(V(.10,.40,.36),V(side*.50,-.06,0),WHITE,.3,V(0,0,side*.20),.03,.85)
    return k.parts

def warden_torso():
    k = Kit()
    k.box(V(.62,.50,.46),V(0,.26,0),DARK,.6,ZERO,.06,1.2)
    for rib in range(3):
        k.box(V(.50+.05*rib,.05,.50),V(0,.10+.10*rib,0),GREY,.7,ZERO,.014)
    k.box(V(1.10,.58,.62),V(0,.78,.02),GREY,.5,ZERO,.10,.86)
    # Split chest plates around the core.
    for side in [-1.0,1.0]:
        k.box(V(.44,.52,.14),V(side*.31,.80,-.31),WHITE,.3,V(.12,side*.26,side*.05),.04,.86)
        k.box(V(.10,.34,.145),V(side*.42,.82,-.300),ORANGE,.2,V(.12,side*.26,side*.05),.01)
        k.box(V(.36,.10,.42),V(side*.36,1.09,.02),WHITE,.3,V(0,0,side*-.16),.03)
        k.lathe(([V(0,-.10),V(.20,-.10),V(.20,.08),V(0,.10)]),V(side*.62,.92,0),STEEL,.8,V(0,0,-side*PI/2),18)
        # Back thruster bells
        k.lathe(([V(.10,0),V(.11,.10),V(.17,.30),V(.15,.30),V(.09,.12)]),V(side*.27,.72,.36),DARK,.8,V(PI*.5+.5,0,0),18)
        k.lathe(([V(.09,.0),V(0,.01)]),V(side*.27,.67,.45),RED,0,V(PI*.5+.5,0,0),14,True)
    k.ring(.155,.035,V(0,.76,-.375),STEEL,.9,V(PI/2,0,0),24,False,.10)
    k.ball(.135,V(0,.76,-.36),RED,0,True,V(1,1,.55),18)
    for spoke in range(3):
        a = PI/2+float(spoke)/3.0*TAU
        k.box(V(.028,.14,.03),V(cos(a)*.085,.76+sin(a)*.085,-.435),STEEL,.9,V(0,0,a-PI/2),.006)
    k.box(V(.60,.44,.16),V(0,.80,.36),GREY,.6,ZERO,.03)
    for slot in range(5): k.box(V(.20,.02,.03),V(0,.64+slot*.07,.445),RED if slot%2==0 else DARK,.2,ZERO,.004,1.0,slot%2==0)
    for side in [-1.0,1.0]: k.rod(V(side*.16,.05,.20),V(side*.24,.60,.30),.030,STEEL,.9)
    return k.parts

def warden_head():
    k = Kit()
    k.lathe(([V(.13,-.12),V(.13,.02),V(0,.02)]),V(0,0,.05),STEEL,.8,ZERO,14)
    k.box(V(.32,.24,.36),V(0,.12,0),DARK,.6,ZERO,.05)
    k.box(V(.36,.13,.40),V(0,.22,.02),WHITE,.3,V(-.08,0,0),.04,.74)
    k.box(V(.30,.045,.05),V(0,.13,-.185),RED,0,ZERO,.012,1.0,True)
    k.box(V(.24,.10,.10),V(0,.035,-.17),GREY,.6,V(-.25,0,0),.02,1.2)
    for side in [-1.0,1.0]:
        k.box(V(.05,.20,.26),V(side*.185,.12,-.02),WHITE,.3,V(0,0,side*-.08),.014)
        k.box(V(.022,.30,.07),V(side*.20,.32,.10),ORANGE,.3,V(.45,0,side*-.12),.005,.5)
    return k.parts

def warden_upper_arm():
    k = Kit()
    k.ball(.19,V(.04,0,0),STEEL,.8)
    k.box(V(.40,.30,.50),V(.12,.12,0),WHITE,.3,V(0,0,-.28),.06,.78)
    k.box(V(.404,.07,.504),V(.10,.03,0),ORANGE,.2,V(0,0,-.28),.014)
    k.rod(V(.06,-.05,0),V(.10,-.60,0),.10,DARK,.6,.085,12)
    k.box(V(.20,.30,.24),V(.10,-.34,0),GREY,.5,ZERO,.03)
    k.lathe(([V(0,-.13),V(.125,-.13),V(.125,.13),V(0,.13)]),V(.10,-.62,0),STEEL,.85,V(0,0,PI/2),16)
    return k.parts

def warden_cannon():
    k = Kit()
    k.box(V(.30,.32,.60),V(0,-.02,-.20),GREY,.6,ZERO,.05)
    k.box(V(.34,.12,.50),V(0,.13,-.20),WHITE,.3,ZERO,.03,.8)
    k.lathe(([V(.15,0),V(.15,.12),V(.12,.16),V(.12,.46),V(.15,.48),V(.15,.58),V(.10,.58),V(.09,.30)]),V(0,-.02,-.48),DARK,.75,V(-PI/2,0,0),20)
    k.lathe(([V(.095,0),V(0,.02)]),V(0,-.02,-.86),RED,0,V(-PI/2,0,0),16,True)
    for ring in range(3): k.ring(.125,.012,V(0,-.02,-.70-.09*ring),RED if ring==1 else STEEL,.7,V(PI/2,0,0),20,ring==1)
    for side in [-1.0,1.0]: k.rod(V(side*.13,-.14,.02),V(side*.10,-.13,-.60),.022,ORANGE,.4)
    return k.parts

def warden_claw():
    k = Kit()
    k.box(V(.28,.30,.56),V(0,-.02,-.20),GREY,.6,ZERO,.05)
    k.box(V(.33,.12,.48),V(0,.12,-.20),WHITE,.3,ZERO,.03,.8)
    k.lathe(([V(.12,0),V(.14,.08),V(.10,.14),V(0,.14)]),V(0,-.02,-.46),STEEL,.85,V(-PI/2,0,0),16)
    for finger in range(3):
        a = PI/2+float(finger)/3.0*TAU
        out = V(cos(a),sin(a),0)
        base = V(0,-.02,-.58)+out*.09
        k.rod(base,base+out*.10+V(0,0,-.17),.045,DARK,.7,.038,8)
        k.rod(base+out*.10+V(0,0,-.17),base+out*.01+V(0,0,-.42),.04,WHITE,.4,.008,8)
    return k.parts

def warden_thigh():
    k = Kit()
    k.rod(ZERO,V(0,-.76,0),.12,DARK,.6,.10,12)
    k.box(V(.27,.46,.32),V(0,-.36,-.02),WHITE,.3,ZERO,.05,1.12)
    k.box(V(.08,.26,.33),V(0,-.34,-.025),ORANGE,.2,ZERO,.01)
    for side in [-1.0,1.0]: k.rod(V(side*.10,-.12,.17),V(side*.08,-.70,.12),.028,STEEL,.9)
    return k.parts

def warden_shin():
    k = Kit()
    k.lathe(([V(0,-.15),V(.14,-.15),V(.14,.15),V(0,.15)]),ZERO,STEEL,.85,V(0,0,PI/2),16)
    k.box(V(.22,.16,.12),V(0,.02,-.15),ORANGE,.3,ZERO,.03)
    k.rod(ZERO,V(0,-.74,0),.10,DARK,.6,.08,12)
    k.box(V(.30,.52,.34),V(0,-.40,-.01),WHITE,.3,ZERO,.05,.78)
    k.box(V(.10,.05,.02),V(0,-.24,-.158),RED,0,ZERO,.004,1.0,True)
    k.box(V(.36,.13,.40),V(0,-.785,-.06),GREY,.6,ZERO,.03,.8)
    for toe in [-1.0,0.0,1.0]: k.box(V(.10,.10,.24),V(toe*.12,-.80,-.32),DARK,.7,V(0,-toe*.15,0),.02)
    k.box(V(.16,.10,.18),V(0,-.80,.20),DARK,.7,ZERO,.02)
    return k.parts

PARTS = {
    "skimmer": ([("Hull",skimmer_hull,.0030,6500),("Rotor",rotor,.0024,500)], 5.0),
    "stalker": ([("Hull",stalker_body,.0042,5000),("Turret",stalker_turret,.0036,4200),("Thigh",stalker_thigh,.0032,1300),("Knee",stalker_shin,.0036,1500)], 6.0),
    "warden": ([("Pelvis",warden_pelvis,.0060,1900),("Torso",warden_torso,.0072,5200),("Head",warden_head,.0040,2200),("Arm",warden_upper_arm,.0056,1700),("Cannon",warden_cannon,.0056,2400),("Claw",warden_claw,.0056,1800),("Thigh",warden_thigh,.0056,1500),("Shin",warden_shin,.0056,2000)], 9.0),
    "terminal": ([("Terminal",terminal,.0050,2600)], 6.0),
}
if __name__ == "__main__":
    which, out = sys.argv[1], sys.argv[2]
    parts, scale = PARTS[which]
    pieces = [Piece(n, f(), step=s, faces=c) for n, f, s, c in parts]
    export(which, build(which, pieces, out, int(sys.argv[3]) if len(sys.argv) > 3 else 1024, scale, True), out)
