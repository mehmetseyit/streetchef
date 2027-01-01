"""What the daily events bring to the street: umbrellas and the bun warmer for rain, bunting and balloons
for the festival, crates and discount signs for the wholesale market. Shown by scripts/world/street_event.gd.
Festival and Market use street coordinates, Godot (x, z) = Blender (x, -y); the others have their own origin."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from kit import *
reset()
STEEL, IRON, RED, CREAM = "#C3C9CD", "#34393E", "#D93A2E", "#FFF6E6"
PARTY = ["#E5533D", "#F6C33C", "#4C9FD0", "#6DB55A", "#F08A3C", "#B36AC2"]
LAMPS = [(-5.35, 2.85), (6.55, 2.85), (-5.35, 12.95), (6.55, 12.95), (.60, 13.2)]   # the ones around the square (see town.py)
at = lambda x, y, z: (x, -z, y)   # Godot place -> Blender place

# --- umbrella: the origin is the top, so the code can hold it over a head -----------------------
U = [lathe([(0, -.030), (.215, -.062), (.350, -.122), (.412, -.196), (.420, -.196), (.358, -.114), (.220, -.052), (0, -.020)], 8, col="#FFFFFF", mat="TintA", angle=20)]
U.append(tube([(0, 0, .035), (0, 0, -.93)], .0065, 6, IRON, "Gloss"))
U.append(tube([(0, 0, -.80), (0, 0, -.94), (0, -.012, -.965), (0, -.034, -.972), (0, -.052, -.955)], .0125, 7, "#7A4A2A", "Gloss", side=(1, 0, 0)))
for k in range(8):  # ribs under the cloth
    a = math.tau * k / 8
    U.append(tube([(0, 0, -.16), (math.sin(a) * .22, -math.cos(a) * .22, -.070)], .003, 4, STEEL, "Gloss", ends=False))
join("Umbrella", U)
# closed: the origin is the grip, it hangs down from the hand
F = [lathe([(0, -.62), (.008, -.60), (.020, -.46), (.034, -.20), (.026, -.165), (0, -.150)], 8, col="#FFFFFF", mat="TintA", angle=30)]
F.append(tube([(0, 0, .02), (0, 0, -.67)], .0065, 6, IRON, "Gloss"))
F.append(tube([(0, 0, -.10), (0, 0, .02), (0, -.012, .045), (0, -.034, .052), (0, -.052, .035)], .0125, 7, "#7A4A2A", "Gloss", side=(1, 0, 0)))
join("UmbrellaClosed", F)

# --- bun warmer -----------------------------------------------------------------------------------
W = [box((.34, .19, .046), (0, 0, .035), RED, bevel=.014, seg=2, mat="Gloss"), box((.315, .165, .010), (0, 0, .061), STEEL, bevel=.004, mat="Metal")]
for k in range(5): W.append(box((.285, .012, .006), (0, -.062 + k * .031, .0665), "#FF7A33", mat="Glow"))
for k in range(4): W.append(box((.295, .007, .014), (0, -.0465 + k * .031, .070), "#3A3F44", bevel=.002, mat="Gloss"))
for x in (-.13, .13):
    for y in (-.065, .065): W.append(cyl(.013, .013, .014, (x, y, .007), IRON, 8))
W.append(lathe([(.017, 0), (.016, .014), (0, .014)], 12, (.10, .095, .036), CREAM, rot=(-90, 0, 0), mat="Gloss"))
join("Warmer", W)

# --- festival -------------------------------------------------------------------------------------
def bunting(a, b, sag, n, first):
    """Leaf material: two-sided, and it moves in the wind."""
    a, b = Vector(a), Vector(b)
    line = lambda t: a.lerp(b, t) - Vector((0, 0, math.sin(math.pi * t) * sag))
    out = [tube([line(k / 24) for k in range(25)], .008, 4, "#F4EBDC", "Leaf")]
    along = (b - a).normalized()
    for k in range(n):
        c = line((k + .5) / n)
        me = from_pydata([c - along * .15, c - Vector((0, 0, .36)), c + along * .15], [(0, 1, 2)])
        out.append(finish(me, PARTY[(k + first) % len(PARTY)], "Leaf"))
    return out
def balloons(x, y, z, towards, n, first=0):
    """A bunch tied to something at (x, y, z), floating a little to one side."""
    out = []; base = Vector(at(x, y, z))
    for k in range(n):
        a = math.tau * k / n + .7; r = .150 + .012 * (k % 3)
        c = base + Vector((towards * .30 + math.cos(a) * .16, math.sin(a) * .17, .62 + .17 * (k % 2) + .05 * k))
        col = PARTY[(k * 2 + first) % len(PARTY)]
        out.append(lathe([(0, -r * 1.28), (r * .10, -r * 1.24), (r * .07, -r * 1.16), (r * .52, -r * .78), (r * .90, -r * .28), (r, r * .18), (r * .86, r * .60), (r * .50, r * .92), (0, r * 1.04)], 12, tuple(c), col, mat="Gloss", angle=None))
        out.append(tube([base, base.lerp(c, .5) + Vector((towards * .05, 0, -.05)), c - Vector((0, 0, r * 1.2))], .003, 3, "#F4EBDC", ends=False))
    return out
P = bunting(at(-7.5, 4.6, 3.4), at(8.5, 4.7, 5.0), .55, 42, 0)
P += bunting(at(-7.5, 4.8, 7.4), at(8.5, 4.7, 7.0), .60, 42, 2)
P += bunting(at(-7.5, 3.80, 10.4), at(8.5, 3.85, 11.2), .42, 42, 4)   # low enough to see from the counter
P += bunting(at(-7.5, 4.5, -5.6), at(-3.5, 4.6, -6.6), .25, 11, 1)
for k, (x, z) in enumerate(LAMPS): P += balloons(x, 1.75, z, 1 if x < 0 else -1, 4, k)
P += balloons(1.34, 1.10, -.86, 1, 3, 3)   # on the cart, behind the chef's view
join("Festival", P)

# --- wholesale market -----------------------------------------------------------------------------
WD = ["#D9A35E", "#C98F4C", "#E0B072"]
rnd = __import__("random").Random(5)
def crate(x, y, z, goods, rot=0.0, w=.50, d=.36, h=.24):
    o = []
    for s in (-1, 1):
        for k in range(3):
            o.append(box((w, .014, h / 3 - .014), (0, s * (d / 2 - .007), h * (k + .5) / 3), WD[k], bevel=.003, mat="Wood"))
            o.append(box((.014, d - .03, h / 3 - .014), (s * (w / 2 - .007), 0, h * (k + .5) / 3), WD[(k + 1) % 3], bevel=.003, mat="Wood"))
        for t in (-1, 1): o.append(box((.030, .030, h), (s * (w / 2 - .028), t * (d / 2 - .028), h / 2), WD[1], mat="Wood"))
    o.append(box((w - .03, d - .03, .012), (0, 0, h * .52), "#8A5E34", mat="Wood"))
    for i in range(6):
        for j in range(4):
            px, py = (i - 2.5) * (w - .11) / 5, (j - 1.5) * (d - .10) / 3
            if goods == "tomato": o.append(ball(.043, (px, py, h * .84 + rnd.uniform(0, .025)), rnd.choice(["#D8352A", "#E0452E", "#C92E22"]), (1, 1, .86), segs=8, rings=5, mat="Gloss"))
            elif goods == "onion": o.append(ball(.041, (px, py, h * .84 + rnd.uniform(0, .025)), rnd.choice(["#C98A3E", "#D69A4C", "#F0E6D2"]), (1, 1, .9), segs=8, rings=5, mat="Gloss"))
            elif goods == "cucumber" and i % 2 == 0: o.append(tube([(px + .03 - .06, py, h * .84), (px + .03, py, h * .87), (px + .03 + .06, py, h * .84)], .025, 7, rnd.choice(["#4E8F34", "#3F7D2B", "#5FA03E"]), "Gloss"))
            elif goods == "bread" and j < 3 and i % 2 == 0: o.append(tube([(px + .04 - .05, py * 1.2 + .05, h * .86), (px + .04 + .05, py * 1.2 + .05, h * .86)], .038, 8, rnd.choice(["#E2A14E", "#D9913E"]), "Gloss"))
    gx, gy, gz = at(x, y, z)
    for p in o: move(p, (gx, gy, gz), (0, 0, rot))
    return o
def percent(x, y, z, r, turn=0.0):
    """Round discount sign, readable from both sides; means the same in every language."""
    o = [lathe([(0, -.012), (r, -.012), (r, .012), (0, .012)], 24, (0, 0, 0), RED, rot=(90, 0, 0), mat="Gloss")]
    for s in (-1, 1):
        o.append(lathe([(r * .86, 0), (r * .86, .003), (r * .93, .003), (r * .93, 0)], 24, (0, s * .012, 0), CREAM, rot=(90 if s < 0 else -90, 0, 0)))
        o.append(text("%", r * 1.45, (0, s * .0145, 0), CREAM, rot=(90, 0, 0 if s < 0 else 180)))
    for p in o: move(p, at(x, y, z), (0, 0, turn))
    return o
M = crate(1.82, 0, .88, "tomato", 4) + crate(1.80, 0, .44, "onion", -3) + crate(1.84, 0, .02, "cucumber", 5)
M += crate(1.80, .25, .84, "cucumber", -5) + crate(1.83, .25, .24, "bread", 6) + crate(1.81, .50, .80, "bread", 3)
M += [tube([at(2.02, 0, .58), at(2.02, 1.72, .58)], .016, 6, WD[1])] + percent(2.02, 1.72, .58, .21)
for x, z in LAMPS:
    way = 1 if x < 0 else -1
    M += [tube([at(x, 2.34, z), at(x + way * .46, 2.34, z)], .012, 6, IRON, "Gloss"), tube([at(x + way * .33, 2.34, z), at(x + way * .33, 2.24, z)], .004, 4, IRON, "Gloss")]
    M += percent(x + way * .33, 2.02, z, .23)
join("Market", M)
bake_ao([bpy.data.objects["Warmer"]], dist=.05, strength=.5, occluders=[bpy.data.objects["Warmer"]])
bake_ao([bpy.data.objects["Market"]], dist=.20, strength=.55, occluders=[bpy.data.objects["Market"]])
save("events")
