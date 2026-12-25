"""The survivor's own squad (pale shell, navy, amber, blue light) and AEON's war
fleet (black iron, rust red). One atlas each, so a whole side is one material.
Usage: python army.py <squad|legion> <output folder> [size]"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from robots import *
PEARL, NAVY, AMBER, BLUE, IRON, RUST, BRONZE = "pearl", "navy", "amber", "cyan_glow", "gunmetal", "red", "bronze"
SIDES = (-1.0, 1.0)

def lamp(k, size, at, turn=ZERO, mat=BLUE): k.box(V(*size), at, mat, 0, turn, .004, 1.0, True)

def sparrow():
    k = Kit()
    k.ball(.135, V(0,0,0), NAVY)
    k.lathe([V(.10,0),V(.10,.05),V(.072,.075),V(.066,.04)], V(0,0,-.10), PEARL, .3, V(-PI/2,0,0))
    k.ball(.064, V(0,0,-.135), BLUE, 0, True)
    k.ring(.30, .030, V(0,.0,.01), PEARL, .3, V(.10,0,0), depth=.07)
    k.ring(.30, .012, V(0,.045,.01), AMBER, .3, V(.10,0,0))
    for i in range(3):
        a = i/3*TAU+PI/2
        k.rod(V(cos(a)*.11,0,sin(a)*.11), V(cos(a)*.28,0,sin(a)*.28+.01), .016, STEEL)
    for s in SIDES:
        k.box(V(.20,.016,.10), V(s*.40,.03,.08), PEARL, .3, V(0,s*.5,s*.25), .005, .6)
        lamp(k, (.05,.018,.02), V(s*.45,.05,.02), V(0,s*.5,s*.25))
        k.rod(V(s*.05,.12,.04), V(s*.10,.34,.12), .006, DARK, .4, .003)
    k.box(V(.05,.14,.10), V(0,.14,.06), AMBER, .3, V(.4,0,0), .01, .5)
    k.lathe([V(.05,0),V(.07,.06),V(.05,.08)], V(0,-.18,.0), DARK)
    return k.parts

def kite():
    k = Kit()
    k.box(V(.20,.17,.78), V(0,0,.02), NAVY, .6, ZERO, .05)
    k.box(V(.24,.10,.50), V(0,.07,.02), PEARL, .3, V(.06,0,0), .035, .7)
    k.box(V(.16,.10,.26), V(0,.0,-.42), PEARL, .3, V(.22,0,0), .03, .6)
    lamp(k, (.12,.022,.02), V(0,.012,-.545), V(.22,0,0))
    for s in SIDES:
        k.box(V(.62,.035,.22), V(s*.36,.03,.05), PEARL, .3, V(0,s*-.55,s*.12), .012, .75)
        k.box(V(.12,.040,.21), V(s*.60,.065,.20), AMBER, .3, V(0,s*-.55,s*.12), .01)
        k.box(V(.022,.20,.16), V(s*.66,.10,.25), NAVY, .4, V(.3,0,s*-.2), .006, .6)
        lamp(k, (.10,.012,.012), V(s*.38,.060,-.02), V(0,s*-.55,s*.12))
        k.box(V(.07,.09,.30), V(s*.30,-.06,-.06), DARK, .6, ZERO, .016)
        k.rod(V(s*.30,-.06,-.18), V(s*.30,-.06,-.50), .020, STEEL, .9)
        k.ring(.024,.009, V(s*.30,-.06,-.47), DARK, .7, V(PI/2,0,0))
        k.lathe([V(.075,0),V(.085,.12),V(.060,.20),V(.05,.12)], V(s*.13,.0,.36), STEEL, .8, V(PI/2,0,0))
        k.ball(.052, V(s*.13,0,.50), BLUE, 0, True)
    return k.parts

def shell():
    k = Kit()
    k.ball(.25, V(0,0,.16), NAVY, squash=V(1,1.1,.9))
    k.ring(.27,.03, V(0,0,.16), STEEL, .8, V(PI/2,0,0))
    for i in range(5):
        a = (i-2)*.46
        at = V(sin(a)*.62, 0, .16-cos(a)*.62)
        tall = 1.05-abs(i-2)*.17
        k.box(V(.27,tall,.06), at, PEARL, .3, V(0,-a,0), .02)
        k.box(V(.16,tall*.55,.03), at+V(sin(a)*.035,.02,-cos(a)*.035), NAVY, .5, V(0,-a,0), .012)
        lamp(k, (.018,tall*.46,.012), at+V(sin(a)*.054,.02,-cos(a)*.054), V(0,-a,0))
        k.box(V(.24,.07,.075), at+V(0,tall*.5-.05,0), AMBER, .3, V(0,-a,0), .012)
        if i in (0,2,4): k.rod(V(0,0,.12), at*.92, .034, STEEL, .8)
    for s in SIDES:
        k.lathe([V(.09,-.10),V(.12,0),V(.09,.14),V(0,.14)], V(s*.30,-.20,.30), PEARL, .4)
        k.ball(.070, V(s*.30,-.30,.30), BLUE, 0, True)
    k.box(V(.10,.05,.03), V(0,.12,.38), BLUE, 0, ZERO, .005, 1.0, True)
    return k.parts

def mender():
    k = Kit()
    k.lathe([V(.0,-.28),V(.10,-.26),V(.21,-.10),V(.23,.05),V(.17,.20),V(.07,.27),V(0,.28)], ZERO, PEARL, .3)
    k.ring(.235,.022, V(0,-.03,0), NAVY, .5, depth=.06)
    k.ring(.17,.016, V(0,.36,0), AMBER, .4)
    for i in range(3): k.rod(V(cos(i/3*TAU)*.08,.24,sin(i/3*TAU)*.08), V(cos(i/3*TAU)*.165,.36,sin(i/3*TAU)*.165), .009, STEEL)
    lamp(k, (.15,.045,.03), V(0,.07,-.222)); lamp(k, (.045,.15,.03), V(0,.07,-.222))
    k.ball(.055, V(0,-.29,0), BLUE, 0, True)
    for i in range(4):
        s = SIDES[i%2]; low = -.02 if i<2 else -.17
        elbow = V(s*.42, low+.09, -.05+(.12 if i>1 else 0)); tip = V(s*(.27 if i<2 else .34), low-.10, -.46+(.18 if i>1 else 0))
        k.rod(V(s*.20,low,0), elbow, .026, NAVY, .6, .022); k.ball(.036, elbow, AMBER)
        k.rod(elbow, tip, .020, PEARL, .4, .014)
        for f in (-1,1): k.rod(tip, tip+V(f*.028,-.01,-.09), .010, STEEL, .9, .005)
    return k.parts

def ram():
    k = Kit()
    k.box(V(.74,.52,.50), V(0,.28,.02), NAVY, .6, ZERO, .10)
    k.box(V(.80,.34,.46), V(0,.40,-.05), PEARL, .3, V(-.12,0,0), .07, .86)
    k.box(V(.20,.40,.08), V(0,.30,-.27), NAVY, .4, V(-.12,0,0), .03)
    k.lathe([V(.09,0),V(.10,.05),V(.07,.06)], V(0,.30,-.30), AMBER, .5, V(-PI/2,0,0)); k.ball(.068, V(0,.30,-.335), BLUE, 0, True)
    k.box(V(.26,.20,.30), V(0,.68,-.08), PEARL, .3, ZERO, .05, .8); lamp(k, (.18,.034,.03), V(0,.67,-.232))
    k.box(V(.05,.12,.32), V(0,.79,-.06), AMBER, .3, ZERO, .015, .7)
    for s in SIDES:
        k.box(V(.26,.30,.44), V(s*.36,.80,.12), PEARL, .3, V(-.10,0,0), .04)
        for x in (-.055,.055):
            for y in (-.07,.07):
                k.lathe([V(.046,0),V(.046,.03),V(.034,.034),V(.030,.01)], V(s*.36+x,.80+y+.01,-.10), DARK, .6, V(-PI/2-.10,0,0))
                k.ball(.026, V(s*.36+x,.80+y+.01,-.112), AMBER)
        k.box(V(.28,.05,.40), V(s*.36,.97,.13), AMBER, .3, V(-.10,0,0), .012)
        k.lathe([V(.13,-.10),V(.15,0),V(.13,.10),V(0,.10)], V(s*.43,.40,0), STEEL, .8, V(0,0,PI/2))
    k.lathe([V(.16,-.42),V(.30,-.30),V(.27,-.04),V(.20,.04)], ZERO, PEARL, .4)
    k.ring(.29,.03, V(0,-.27,0), AMBER, .4, depth=.06); k.ring(.20,.03, V(0,-.42,0), BLUE, 0, glow=True)
    k.ball(.16, V(0,-.36,0), DARK)
    return k.parts

def ram_arm():
    k = Kit()
    k.ball(.12, ZERO, STEEL); k.rod(ZERO, V(0,-.42,-.05), .085, NAVY, .6, .075)
    k.box(V(.20,.26,.22), V(0,-.10,0), PEARL, .3, ZERO, .05)
    k.box(V(.27,.36,.32), V(0,-.55,-.08), PEARL, .3, ZERO, .06); k.box(V(.29,.07,.34), V(0,-.44,-.08), AMBER, .3, ZERO, .012)
    k.box(V(.24,.12,.28), V(0,-.76,-.08), STEEL, .8, ZERO, .03); lamp(k, (.16,.028,.02), V(0,-.60,-.243))
    return k.parts

def shrike():
    k = Kit()
    k.rod(V(0,0,.42), V(0,0,-.30), .11, IRON, .7, .05); k.rod(V(0,-.02,-.25), V(0,-.05,-.72), .042, BRONZE, .9, .006)
    k.ball(.12, V(0,.03,.08), DARK, squash=V(1,.8,1.6)); k.ball(.055, V(0,.09,-.16), RED, 0, True)
    for s in SIDES:
        k.box(V(.50,.022,.16), V(s*.30,.10,.10), IRON, .6, V(0,s*-.75,s*.55), .006, .5)
        k.box(V(.46,.026,.030), V(s*.29,.10,.02), RUST, .5, V(0,s*-.75,s*.55), .006, .5)
        k.box(V(.36,.020,.11), V(s*.20,-.10,.22), DARK, .6, V(0,s*-.6,s*-.7), .006, .5)
        k.rod(V(s*.07,-.05,-.12), V(s*.19,-.12,-.32), .022, BRONZE, .8, .016); k.rod(V(s*.19,-.12,-.32), V(s*.09,-.10,-.60), .016, IRON, .8, .003)
        lamp(k, (.10,.010,.012), V(s*.34,.14,.04), V(0,s*-.75,s*.55), RED)
    k.lathe([V(.09,0),V(.11,.10),V(.07,.16),V(.05,.08)], V(0,0,.36), DARK, .7, V(PI/2,0,0)); k.ball(.055, V(0,0,.48), RED, 0, True)
    return k.parts

def bastion():
    k = Kit()
    k.box(V(.52,.66,.50), V(0,0,.24), IRON, .6, ZERO, .08); k.box(V(.36,.20,.30), V(0,.42,.20), DARK, .6, ZERO, .05, .7)
    lamp(k, (.22,.030,.02), V(0,.44,.045), ZERO, RED)
    for s in SIDES:
        k.box(V(.44,1.35,.09), V(s*.235,0,-.22), IRON, .5, V(0,s*-.28,0), .03)
        k.box(V(.30,.90,.05), V(s*.25,.02,-.285), DARK, .6, V(0,s*-.28,0), .02)
        k.box(V(.05,1.30,.12), V(s*.47,0,-.15), RUST, .4, V(0,s*-.28,0), .014)
        for y in (-.30,0,.30): lamp(k, (.22,.026,.014), V(s*.25,y+.02,-.315), V(0,s*-.28,s*.5), RED)
        k.rod(V(s*.18,.1,.10), V(s*.26,.2,-.18), .05, BRONZE, .8)
        k.lathe([V(.12,-.16),V(.16,0),V(.10,.18),V(0,.18)], V(s*.36,-.30,.36), DARK, .6); k.ball(.09, V(s*.36,-.44,.36), RED, 0, True)
    k.ball(.12, V(0,.02,.50), RED, 0, True); k.ring(.15,.03, V(0,.02,.49), BRONZE, .8, V(PI/2,0,0))
    return k.parts

def lancer():
    k = Kit()
    k.box(V(.16,.44,.46), V(0,.02,.30), IRON, .6, ZERO, .05); k.box(V(.20,.52,.20), V(0,.03,.14), DARK, .6, V(.12,0,0), .05, .7)
    lamp(k, (.030,.30,.02), V(0,.06,.03), V(.12,0,0), RED)
    k.rod(V(0,-.12,.40), V(0,-.12,-1.15), .040, DARK, .8, .030)
    for s in SIDES: k.box(V(.030,.10,1.05), V(s*.065,-.12,-.52), IRON, .7, ZERO, .008)
    for z in (-.20,-.45,-.70,-.95): k.ring(.10,.018, V(0,-.12,z), BRONZE, .8, V(PI/2,0,0)); k.ring(.075,.012, V(0,-.12,z-.05), RED, 0, V(PI/2,0,0), glow=True)
    k.rod(V(0,.22,.36), V(0,.22,.02), .05, RUST, .5); k.ball(.034, V(0,.22,.01), RED, 0, True)
    for i in range(3):
        a = PI/2+i/3*TAU
        k.box(V(.52,.024,.20), V(cos(a)*.32,.02+sin(a)*.32,.46), IRON, .6, V(0,0,a), .008, .7)
        k.box(V(.09,.030,.21), V(cos(a)*.52,.02+sin(a)*.52,.46), RUST, .4, V(0,0,a), .006)
    k.lathe([V(.10,0),V(.12,.12),V(.07,.18),V(.05,.08)], V(0,.02,.52), DARK, .7, V(PI/2,0,0)); k.ball(.07, V(0,.02,.66), RED, 0, True)
    return k.parts

def hive():
    k = Kit()
    k.lathe([V(0,-.30),V(.50,-.28),V(1.05,-.10),V(1.10,.02),V(.70,.22),V(.30,.36),V(0,.38)], ZERO, IRON, .6, squash=(1,.82))
    k.ring(1.02,.06, V(0,-.04,0), RUST, .4, depth=.12)
    k.lathe([V(.34,0),V(.34,.12),V(.24,.16),V(.22,.06)], V(0,.02,-.80), BRONZE, .8, V(-PI/2,0,0)); k.ball(.22, V(0,.02,-.86), RED, 0, True)
    for s in SIDES:
        k.box(V(1.05,.10,.60), V(s*1.35,.06,.18), IRON, .6, V(0,s*-.42,s*.16), .04, .6)
        k.box(V(1.00,.05,.10), V(s*1.36,.10,-.10), RUST, .4, V(0,s*-.42,s*.16), .012, .6)
        k.box(V(.10,.55,.34), V(s*1.78,.20,.42), DARK, .6, V(.3,0,s*-.2), .02, .5)
        k.rod(V(s*.30,.30,.10), V(s*.48,.95,.36), .045, BRONZE, .8, .012); k.rod(V(s*.12,.34,.16), V(s*.18,1.15,.46), .035, IRON, .8, .010)
        lamp(k, (.62,.028,.03), V(s*1.30,.125,-.06), V(0,s*-.42,s*.16), RED)
        for z in (-.25,.20): k.box(V(.44,.20,.34), V(s*.52,-.24,z), DARK, .5, V(0,0,s*.2), .03); lamp(k, (.30,.02,.22), V(s*.54,-.345,z), V(0,0,s*.2), RED)
        k.lathe([V(.16,0),V(.20,.20),V(.13,.30),V(.09,.14)], V(s*.46,.02,.72), DARK, .7, V(PI/2,0,0)); k.ball(.12, V(s*.46,.02,.95), RED, 0, True)
    for i in range(7):
        a = PI*.15+i/6*PI*.7
        k.box(V(.05,.03,.26), V(cos(a)*.62,.27,sin(a)*.5), DARK, .4, V(0,-a+PI/2,0), .006)
    return k.parts

PARTS = {
    "squad": ([("Sparrow",sparrow,.0034,1900),("Kite",kite,.0040,2300),("Shell",shell,.0046,2600),("Mender",mender,.0040,2300),("Ram",ram,.0054,3000),("RamArm",ram_arm,.0050,800)], 7.0),
    "legion": ([("Shrike",shrike,.0040,1500),("Bastion",bastion,.0060,2200),("Lancer",lancer,.0056,2300),("Hive",hive,.0100,4200)], 9.0),
}
if __name__ == "__main__":
    which, out = sys.argv[1], sys.argv[2]
    parts, scale = PARTS[which]
    pieces = [Piece(n, f(), step=s, faces=c) for n, f, s, c in parts]
    export(which, build(which, pieces, out, int(sys.argv[3]) if len(sys.argv) > 3 else 1024, scale, True), out)
