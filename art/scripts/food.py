"""The whole menu: breads, fillings, toppings, sauces, drinks and what they come in. See data/food.json for the rules.
Everything lies on z = -.047 (bread, plates) or -.032 (fillings), so a filling placed .015 higher rests on a plate.
Toppings and sauces come in three layouts: Top_ along a bun, Flat_ on toast or in a pan, Ring_ on a simit.
Material "Cook": painted as it looks when done, the game browns it. Pictures of all this: food_icons.py"""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from kit import *
reset()
STEEL, STEEL_D, COPPER, IRON = "#C9CED2", "#9AA1A7", "#C8743E", "#34393E"
CREAM, WHITE = "#FFF6E6", "#F7F3EA"
rnd = __import__("random").Random(7)
U = rnd.uniform

# --- breads: one closed cross-section swept along X, groove included ----------------------------------
def bread(name, crust, dark, base, crumb, L=.208, wide=1.0, high=1.0, ends=4.2, extra=()):
    def bake(n):
        t = min(1, max(0, n.z * .5 + .5))
        return mix(base, crust, min(1, t / .55)) if t < .55 else mix(crust, dark, (t - .55) / .45)
    prof = [(.040, .046, 0), (.056, .049, 0), (.071, .038, 0), (.080, .014, 0), (.077, -.012, 0), (.064, -.033, 0), (.040, -.045, 0), (0, -.047, 0)]
    prof = prof + [(-y, z, c) for y, z, c in reversed(prof[:-1])] + [(-.032, .032, 1), (-.029, .010, 1), (-.016, -.006, 1), (0, -.010, 1), (.016, -.006, 1), (.029, .010, 1), (.032, .032, 1)]
    prof = [(y * (1 if c else wide), (z * high if z > 0 else z), c) for y, z, c in prof]
    v, f, n = [], [], len(prof)
    xs = [L * t for t in (-1, -.976, -.913, -.793, -.60, -.29, .29, .60, .793, .913, .976, 1)]
    for x in xs:
        s = max(.0, 1 - (abs(x) / (L * 1.0025)) ** ends) ** .42
        v += [(x, y * s, (z - .004) * s + .004 - (1 - s) * .012) for y, z, _ in prof]
    for i in range(len(xs) - 1):
        for j in range(n):
            k = (j + 1) % n; f.append((i * n + j, i * n + k, (i + 1) * n + k, (i + 1) * n + j))
    f += [tuple(range(n)), tuple((len(xs) - 1) * n + j for j in range(n))]
    me = from_pydata(v, f); fix_normals(me); b = finish(me, crust, "Gloss", None)
    inner = {i for i in range(len(v)) if prof[i % n][2]}; ca = b.data.color_attributes["Col"]
    for p in b.data.polygons:
        isin = sum(vi in inner for vi in p.vertices) >= 3
        for li in p.loop_indices: ca.data[li].color = lin(crumb if isin else bake(b.data.vertices[b.data.loops[li].vertex_index].normal))
    join("Bread_" + name, [b] + list(extra))
def sprinkle(n, L, r, col, scale, wide=1.0, high=1.0):  # on both shoulders of the bun
    return [ball(r, (-L + 2 * L * (k + .5) / n, (-1 if k % 2 else 1) * wide * (.053 + .009 * math.sin(k * 2.1)), (.047 - .003 * abs(math.sin(k * 2.1))) * high + .001), col, scale, (0, 0, k * 37), 6, 4) for k in range(n)]
bread("classic", "#D08038", "#AC5C26", "#E6BC7E", "#F0D49C")
bread("sesame", "#D08038", "#AC5C26", "#E6BC7E", "#F0D49C", extra=sprinkle(18, .155, .0062, "#FBEFCB", (1.5, .95, .55)))
bread("brioche", "#B8611F", "#8C3F12", "#E0A050", "#FBE3A0", L=.196, wide=1.10, high=1.14, ends=5.5)
slash = lambda x, s, col, ln=.030: tube([(x - ln * .5, s * .050, .0505), (x, s * .058, .0500), (x + ln * .5, s * .066, .0435)], .0042, 5, col)
bread("pretzel", "#6E3216", "#4C1E0C", "#9A5526", "#EBCB94", wide=.98, ends=3.4, extra=sprinkle(16, .150, .0052, "#FFFFFF", (1, 1, .8), .98) + [slash(x, s, "#E3B67C") for x in (-.085, 0, .085) for s in (-1, 1)])
bread("baguette", "#D9A35C", "#C07F38", "#EBD0A0", "#FBF0D4", L=.222, wide=.93, high=.98, ends=2.6, extra=[slash(x, s, "#F6E6C4", .042) for x in (-.11, -.037, .037, .11) for s in (-1, 1)])
bread("wholegrain", "#8A5A30", "#6C4220", "#A87A4C", "#C9A472", extra=sprinkle(30, .160, .0062, "#E8D2A6", (1.7, .8, .45)))

# sourdough: a slice lying flat, crust round the edge
out = arc(.040, 6, (.062, .034), -20, 110) + arc(.040, 6, (-.062, .034), 70, 200) + [(-.096, -.068), (-.088, -.078), (.088, -.078), (.096, -.068)]
T = extrude(out, .032, (0, 0, 0), "#A8622C", bevel=.006, seg=2, mat="Gloss", angle=50); move(T, (0, 0, -.031), (90, 0, 0))
recolor(T, lambda co, n: "#F3DDB0" if co.z > -.0165 or co.z < -.0455 else "#A8622C")
join("Bread_toast", [T] + [ball(U(.003, .006), (U(-.075, .075), U(-.060, .050), -.0148), "#DDBE86", (1.4, 1, .12), (0, 0, U(0, 180)), 7, 4, "Gloss") for _ in range(16)])
def simit(top):
    R, r = .104, .037; v, f = [], []; segs = 30
    prof = [(math.cos(a), math.sin(a)) for a in [math.pi * k / 7 for k in range(8)]]
    if not top: prof = [(x, -y) for x, y in reversed(prof)]
    for i in range(segs):
        a = math.tau * i / segs; w = 1 + .10 * math.sin(a * 9)
        for c, s in prof: v.append((math.sin(a) * (R + c * r * w), -math.cos(a) * (R + c * r * w), s * r * (1.0 if top else .95)))
    n = len(prof)
    for i in range(segs):
        for j in range(n):
            f.append((i * n + j, ((i + 1) % segs) * n + j, ((i + 1) % segs) * n + (j + 1) % n, i * n + (j + 1) % n))
    me = from_pydata(v, f); fix_normals(me); o = finish(me, "#A85A22", "Gloss", 55)
    ca = o.data.color_attributes["Col"]
    for p in o.data.polygons:
        flat = abs(p.normal.z) > .97 and p.area > .0006
        for li in p.loop_indices: ca.data[li].color = lin("#F4DEAE" if flat else "#A85A22")
    P = [o]
    if top: P += [ball(.0050, (math.sin(a) * (R + d), -math.cos(a) * (R + d), r * .98 * math.sqrt(max(0, 1 - (d / r) ** 2)) + .001), "#FBEBC4", (1.5, 1, .6), (0, 0, k * 51), 5, 4) for k in range(54) for a, d in [(k * 2.399, (k % 5 - 2) * .0125)]]
    return [move(x, (0, 0, 0 if top else -.047 + r * .95)) for x in P]
join("Bread_simit", simit(False)); join("SimitTop", simit(True))
# lavash: a thin flatbread folded into a trough
prof = [(math.cos(a) * r_, .030 + math.sin(a) * r_ * .98) for a in [math.radians(-200 + 220 * k / 12) for k in range(13)] for r_ in (.076,)]
inn = [(y * .93, .030 + (z - .030) * .93) for y, z in reversed(prof)]; ring = prof + inn; n = len(ring); v, f = [], []
xs = [-.185 + .37 * k / 8 for k in range(9)]
for i, x in enumerate(xs): v += [(x + (.012 * math.sin(j * 1.3) if i in (0, 8) else 0), y * (1 + .03 * math.sin(i * 1.9)), z) for j, (y, z) in enumerate(ring)]
for i in range(8):
    for j in range(n): f.append((i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j))
f += [tuple(range(n)), tuple(8 * n + j for j in range(n))]
me = from_pydata(v, f); fix_normals(me); o = finish(me, "#EBCF9C", "Clay", 50)
join("Bread_lavash", [o] + [ball(U(.006, .011), (U(-.15, .15), math.cos(a) * .0765, .030 + math.sin(a) * .0755), "#A86C34", (1, .35, 1) if abs(math.sin(a)) < .6 else (1, 1, .3), segs=6, rings=4) for a in [math.radians(U(-170, 10)) for _ in range(16)]])
move(bpy.data.objects["Bread_lavash"], (0, 0, -.003))
join("Bread_paper", [box((.250, .190, .003), (0, 0, -.0455), "#F2E6CE", rot=(0, 0, 4)), box((.215, .165, .003), (.006, -.004, -.043), WHITE, rot=(0, 0, -7))])
def dish(R, h, col, rim, floor, mat="Gloss", t=.006):
    return lathe([(R * .62, 0), (R * .70, .002), (R * .96, h * .72), (R, h), (R - t, h), (R * .90 - t * .5, h * .70), (R * .66, floor), (0, floor)], 20, (0, 0, -.047), col, mat=mat, cols=[col, col, col, rim, rim, rim, rim], angle=50)
def sahan():  # the two-handled copper pan eggs are cooked and served in
    P = [lathe([(.078, 0), (.086, .003), (.096, .030), (.100, .031), (.100, .034), (.093, .034), (.083, .008), (0, .007)], 22, (0, 0, -.047), COPPER, mat="Metal", cols=[COPPER, COPPER, "#DFA070", "#DFA070", "#DFA070", "#E8D8C8", "#E8D8C8"], angle=50)]
    return P + [tube([(s * .096, -.026, -.020), (s * .122, -.020, -.014), (s * .126, 0, -.012), (s * .122, .020, -.014), (s * .096, .026, -.020)], .0048, 6, "#DFA070", "Metal", side=(0, 0, 1)) for s in (-1, 1)]
join("Bread_pan", sahan())
join("Bread_bowl", [dish(.105, .062, "#3E8FA6", "#F7F3EA", .012)])
join("Bread_box", [dish(.095, .058, "#D9A56A", "#F2DDB8", .010, "Clay")])   # what eggs are taken away in
join("Bread_cup", [lathe([(.046, 0), (.050, .002), (.066, .096), (.069, .098), (.069, .103), (.063, .103), (.060, .094), (0, .090)], 18, (0, 0, -.047), "#E8F3F5", mat="Gloss", cols=["#DDECEF", "#DDECEF", "#DDECEF", WHITE, WHITE, WHITE, "#F3C24A"], angle=50)])
join("Fork", [tube([(-.085, 0, .004), (-.02, 0, .006), (.030, 0, 0)], .0036, 6, STEEL, "Metal", side=(0, 1, 0)), box((.022, .020, .003), (.040, 0, 0), STEEL, mat="Metal")] + [box((.030, .0026, .0026), (.064, y, .001), STEEL, mat="Metal") for y in (-.0085, -.0028, .0028, .0085)])

# --- fillings, all in "Cook" ------------------------------------------------------------------------------
join("Main_sausage", [sausage_part(mat="Cook", segs=14)])
S = []
for k in range(24):
    x, y, z, a = -.125 + .25 * (k % 8) / 7 + U(-.008, .008), U(-.022, .022), -.022 + .014 * (k // 8), U(-65, 65)
    w = U(.024, .036)
    o = tube([(-w, 0, 0), (-w * .3, .004, U(.000, .006)), (w * .3, -.004, U(.000, .006)), (w, 0, 0)], U(.0062, .0082), 5, ["#8A4A2C", "#7A3C22", "#9C5A36"][k % 3], "Cook")
    S.append(move(o, (x, y, z), (0, U(-12, 12), a)))
join("Main_ribeye", S)
def fried(x=0, y=0, s=1.0, seed=0):
    q = __import__("random").Random(seed); v = [(0, 0, -.020)]; f = []; N = 22
    for ring, (rr, z) in enumerate(((.55, -.0185), (.90, -.021), (1.0, -.0275))):
        for k in range(N):
            a = math.tau * k / N; w = 1 + (.10 * math.sin(a * 3 + seed) + .06 * math.sin(a * 5 + seed * 2)) * (ring > 0)
            v.append((x + math.cos(a) * .062 * s * rr * w, y + math.sin(a) * .058 * s * rr * w, z + q.uniform(-.0006, .0012)))
    for k in range(N): f.append((0, 1 + k, 1 + (k + 1) % N))
    for ring in range(2):
        for k in range(N): f.append((1 + ring * N + k, 1 + (ring + 1) * N + k, 1 + (ring + 1) * N + (k + 1) % N, 1 + ring * N + (k + 1) % N))
    v0 = [(a, b, c) for a, b, c in v]
    o = finish(from_pydata(v0, f), "#FFFDF6", "Cook", None); edge = {1 + 2 * N + k for k in range(N)}
    ca = o.data.color_attributes["Col"]
    for lp in o.data.loops:
        if lp.vertex_index in edge: ca.data[lp.index].color = lin("#D8A860")
    return [o, ball(.0205 * s, (x + .004, y - .003, -.0195), "#FFAE1C", (1, 1, .62), segs=12, rings=8, mat="Cook")]
join("Main_egg", fried())
def curds(n, R, cols, r=(.011, .017), z=-.020, flat=.7):
    out = []
    for k in range(n):
        a, d = k * 2.399, R * math.sqrt((k + .5) / n)
        out.append(ball(U(*r), (math.cos(a) * d, math.sin(a) * d, z + U(-.002, .006) + .006 * (1 - d / R)), cols[k % len(cols)], (U(.9, 1.4), U(.8, 1.1), flat), (U(-20, 20), U(-20, 20), U(0, 180)), 7, 5, "Cook"))
    return out
def leaf(ln, w, col, mat="Gloss", curl=.3):  # a little curled leaf, tip to +X; two-sided through its thickness
    v, f = [], []; m = 6
    for side in (0, 1):
        for i in range(m + 1):
            t = i / m; x = (t - .5) * ln; h = w * .5 * math.sin(math.pi * min(1, t * .92 + .08)) ** .8 * (1.25 - .5 * t)
            z = curl * ln * ((t - .5) ** 2) * 1.6 + side * .0016
            v += [(x, -h, z + h * .35), (x, 0, z), (x, h, z + h * .35)]
    for side in (0, 1):
        o = side * 3 * (m + 1)
        for i in range(m):
            for j in range(2):
                q = (o + i * 3 + j, o + (i + 1) * 3 + j, o + (i + 1) * 3 + j + 1, o + i * 3 + j + 1)
                f.append(q if side else q[::-1])
    o = finish(from_pydata(v, f), col, mat, 60)
    ca = o.data.color_attributes["Col"]
    for lp in o.data.loops:
        if lp.vertex_index % 3 == 1: ca.data[lp.index].color = lin(shade(col, .28))
    return o
greens = lambda n, R, z: [move(leaf(U(.034, .046), .024, ["#3E7D2C", "#4E9438", "#2F6A25"][k % 3], "Cook"), (math.cos(k * 2.399 + 1) * R * math.sqrt((k + .5) / n), math.sin(k * 2.399 + 1) * R * math.sqrt((k + .5) / n), z), (U(-15, 15), U(-15, 15), U(0, 360))) for k in range(n)]
join("Main_greens_eggs", curds(26, .074, ["#FFD65A", "#FFE38A", "#F8C743"]) + greens(13, .070, -.006))
sucuk = lambda x, y, z, r=.019: lathe([(r, 0), (r, .006), (r * .9, .0075), (0, .0075)], 12, (x, y, z), "#8E2A18", (U(-9, 9), U(-9, 9), 0), cols=["#6E1E10", "#7C2414", "#A83A22"], mat="Cook")
S = curds(18, .074, ["#FFF7E4", "#FFFDF6"], (.015, .020), -.024, .35)
for k in range(7): S.append(sucuk(math.cos(k * .9) * .052, math.sin(k * .9) * .052, -.017))
for x, y in ((.006, .016), (-.012, -.014)): S.append(ball(.0185, (x, y, -.014), "#FFAE1C", (1, 1, .6), segs=12, rings=7, mat="Cook"))
join("Main_sucuk_eggs", S)
join("Main_menemen", [cyl(.082, .084, .010, (0, 0, -.030), "#D9502C", 20, mat="Cook")] + curds(20, .070, ["#F7C24A", "#E8632E", "#F9D468", "#D9482A"], (.011, .016), -.020, .6) + [torus(.011, .0034, 10, 5, (math.cos(k * 1.3) * .045, math.sin(k * 1.3) * .045, -.008), "#5F9A3A", (U(-20, 20), U(-20, 20), 0), mat="Cook") for k in range(5)] + greens(4, .05, -.004))
o = blob([("c", (-.095, 0, -.016), (.095, 0, -.016), .016), ("s", (0, .012, -.010), (.118, .030, .020)), ("s", (0, -.014, -.016), (.112, .024, .014))], "#FFD35E", 380, voxel=.006, smooth=4, mat="Cook")
recolor(o, lambda co, n: mix("#FFDE7E", "#E8A23A", min(1, max(0, n.z * .9 + .28 * math.sin(co.x * 90) * math.cos(co.y * 120))))); join("Main_omelette", [o] + [move(x, (0, 0, .010)) for x in greens(5, .055, -.004)])
S = []
for x, y in ((-.030, .010), (.032, -.008)): S += [blob([("s", (x, y, -.006), (.034, .030, .021)), ("s", (x + .014, y - .016, -.014), (.022, .016, .012))], "#FFFEFA", 190, voxel=.005, smooth=3, mat="Cook"), ball(.0140, (x - .002, y + .002, .0065), "#FFC24A", (1, 1, .55), segs=10, rings=6, mat="Cook")]
join("Main_poached", S)
join("Main_halloumi", [box((.092, .086, .024), (x, 0, -.019), "#FBEFC8", bevel=.006, seg=2, rot=(0, U(-3, 3), U(-5, 5)), mat="Cook") for x in (-.100, 0, .100)])
flap = lambda w, d, z, col: box((w, d, .009), (0, 0, z), col, bevel=.004, seg=2, mat="Cook")
S = [flap(.236, .168, -.0270, "#F2DEB2"), move(flap(.222, .120, -.0185, "#F6E5BE"), (0, -.018, 0)), move(flap(.222, .060, -.0110, "#F2DEB2"), (0, .040, 0))]
for k in range(26):
    x, y = U(-.100, .100), U(-.070, .064); S.append(ball(U(.006, .014), (x, y, -.0062 if y > .012 else -.0138), ["#A8642C", "#C48444", "#8C4E20"][k % 3], (1.3, 1, .10), (0, 0, U(0, 180)), 8, 4, "Cook"))
for k in range(22): # the other side, seen once it is turned over
    S.append(ball(.007 + .0016 * (k % 5), (-.100 + .0095 * k, .070 * math.sin(k * 2.4), -.0316), ["#A8642C", "#C48444", "#8C4E20"][k % 3], (1.3, 1, .10), (0, 0, k * 40), 8, 4, "Cook"))
join("Main_gozleme", S + [move(leaf(.034, .018, "#3E7D2C", "Cook"), (x, -.088, -.020), (20, 0, U(-30, 30))) for x in (-.08, -.03, .03, .085)])
S = []
for k in range(15):
    a, d = k * 2.399, .062 * math.sqrt((k + .5) / 15); o = extrude([(-.0045, -.014), (.0045, -.014), (.005, -.002), (.017, .000), (.0185, .006), (.012, .0145), (0, .0175), (-.012, .0145), (-.0185, .006), (-.017, .000), (-.005, -.002)], .006, (0, 0, 0), ["#C08C58", "#9A6434", "#D8AC78"][k % 3], bevel=.0012, mat="Cook")
    S.append(move(o, (math.cos(a) * d * 1.15, math.sin(a) * d * .90, -.018 + .009 * (k % 3)), (90 + U(-18, 18), U(-18, 18), U(0, 360)), (1.35, 1.2, 1.35)))
join("Main_mushrooms", S + [move(leaf(.016, .006, "#5E8A3E", "Cook"), (U(-.06, .06), U(-.04, .04), .006), (U(-30, 30), 0, U(0, 360))) for _ in range(7)])
join("Main_banana", [lathe([(.0200, 0), (.0205, .0075), (.0150, .0085), (.0070, .0085), (0, .0080)], 12, (-.066 + .033 * (k % 5), -.032 + .034 * (k // 5) + .004 * (k % 2), -.031 + .0018 * (k % 3)), "#F7E6A6", (U(-8, 8), U(-8, 8), 0), cols=["#E2B93C", "#F2D878", "#F9E9A8", "#D9B455"], mat="Gloss") for k in range(15)])
S = [lathe([(.080, 0), (.085, .012), (.060, .020), (.030, .018), (0, .024)], 18, (0, 0, -.012), "#FFFDF8", mat="Gloss", angle=None)]
for k in range(34): S.append(ball(U(.005, .0085), (-.030 + U(-.030, .030), U(-.045, .045), .010 + U(-.002, .005)), ["#B9783A", "#D69A52", "#8C5526", "#E8C48A"][k % 4], (1.3, 1, .8), (0, 0, U(0, 180)), 5, 4))
S.append(tube([(.002 + .044 * t, .045 * math.sin(t * 15), .0125 - .004 * t) for t in [k / 24 for k in range(25)]], .0042, 6, "#E8A21C", "Gloss", side=(0, 0, 1)))
S += [ball(.0095, (.040 + .012 * math.cos(k * 2.1), -.030 + .012 * math.sin(k * 2.1), .016), "#5A4A9A", segs=8, rings=6, mat="Gloss") for k in range(3)]
join("Main_yogurt", S)
S = []
for k in range(22):
    a, d = k * 2.399, .052 * math.sqrt((k + .5) / 22); at = (math.cos(a) * d, math.sin(a) * d, .050 + .014 * (1 - d / .052) + U(0, .004)); kind = k % 5
    if kind == 0: S.append(ball(.0135, at, "#E2382C", (1, 1, 1.15), (U(0, 60), 0, 0), 8, 6, "Gloss"))
    elif kind == 1: S.append(ball(.0100, at, "#4A4592", segs=8, rings=6, mat="Gloss"))
    elif kind == 2: S.append(box((.020, .018, .016), at, "#F7A83A", bevel=.003, rot=(U(0, 40), U(0, 40), U(0, 90)), mat="Gloss"))
    elif kind == 3: S.append(ball(.0125, at, "#8FC74A", (1, 1, .9), segs=8, rings=6, mat="Gloss"))
    else: S.append(lathe([(.014, 0), (.0145, .005), (.004, .0055), (0, .0055)], 12, at, "#7DB53C", (U(0, 50), U(0, 50), 0), cols=["#6A4A2A", "#8FCB4E", "#F3F7D8"], mat="Gloss"))
join("Main_fruit", S)
# --- toppings ------------------------------------------------------------------------------------------------
def slice_(r, rim, flesh, mid, h=.0062, seeds=None):
    P = [lathe([(r, 0), (r, h * .8), (r * .86, h), (r * .45, h), (0, h)], 12, col=flesh, cols=[rim, rim, flesh, mid], mat="Gloss")]
    return P + [ball(.0021, (math.cos(k * 1.047) * r * .55, math.sin(k * 1.047) * r * .55, h), seeds, (1.5, 1, .5), (0, 0, k * 60), 4, 3) for k in range(6 if seeds else 0)]
rings = lambda R, r, col: [torus(R, r, 12, 6, (0, 0, r), col, mat="Gloss")]
def shreds(cols, n, ln, r, spread=.014): return [move(tube([(-ln / 2, 0, 0), (-ln / 6, U(-.005, .005), U(.002, .006)), (ln / 6, U(-.005, .005), U(.002, .006)), (ln / 2, 0, 0)], r, 4, cols[k % len(cols)], "Gloss"), (U(-spread, spread), U(-spread, spread), .003 + k * .0018), (0, 0, U(0, 180))) for k in range(n)]
PIECES = {
    "pickles": lambda: slice_(.0225, "#2F7A20", "#8FD453", "#C6EC98"),
    "caramelized_onion": lambda: [torus(.0175, .0046, 11, 5, (0, 0, .005), ["#9A5220", "#B86824", "#7C3E18"][rnd.randrange(3)], (U(-14, 14), U(-14, 14), 0), (1, U(.7, 1), 1), "Gloss")] + shreds(["#A8602A", "#8C4A1E"], 2, .034, .0034, .008),
    "lettuce": lambda: [move(leaf(.056, .050, ["#7DBE48", "#94CF5C"][rnd.randrange(2)], curl=.55), (0, 0, .002), (U(-12, 12), 0, U(-25, 25)))],
    "tomato": lambda: slice_(.0265, "#C22A1C", "#E5483A", "#F0705A", .0066, "#F8D890"),
    "cucumber": lambda: slice_(.0235, "#3F7F2E", "#D6EDB4", "#E8F6CE", .0056, "#F5FAE4"),
    "red_onion": lambda: rings(.0200, .0032, "#B04A8C") + [torus(.0135, .0028, 10, 5, (.002, 0, .004), "#E3A6CC", mat="Gloss")],
    "rocket": lambda: [move(leaf(.052, .018, ["#3F8A2C", "#57A23C"][k % 2], curl=.35), (U(-.008, .008), U(-.006, .006), .002 + k * .003), (U(-15, 15), 0, 40 + k * 70 + U(-20, 20))) for k in range(3)],
    "spinach": lambda: [move(leaf(.046, .032, ["#2F6E28", "#3E8433"][k], curl=.30), (U(-.006, .006), U(-.006, .006), .002 + k * .004), (U(-10, 10), 0, U(0, 360))) for k in range(2)],
    "jalapeno": lambda: [torus(.0130, .0042, 11, 5, (0, 0, .004), "#4FA032", (U(-12, 12), U(-12, 12), 0), mat="Gloss")] + [ball(.0032, (.004, 0, .004), "#F3EBC0", segs=5, rings=4)],
    "sauerkraut": lambda: shreds(["#F0E6B4", "#E3D696", "#F8F1CC"], 7, .040, .0028, .012),
    "feta": lambda: [box((U(.013, .020), U(.012, .018), U(.010, .014)), (U(-.013, .013), U(-.012, .012), .007), "#FFFDF6", bevel=.0025, rot=(U(-15, 15), U(-15, 15), U(0, 90))) for _ in range(3)],
    "avocado": lambda: [move(extrude([(-.026, -.002), (-.018, .012), (0, .018), (.018, .012), (.026, -.002), (.014, .003), (0, .006), (-.014, .003)], .009, (0, 0, 0), "#B9D46A", bevel=.0018, mat="Gloss"), (0, .004, .005), (82, 0, U(-15, 15)))],
}
def lay(make, spots, lift): return [move(o, (x, y, z + lift), (tx, ty, a)) for x, y, z, tx, ty, a in spots for o in make()]
LINE = [(-.112 + i * .056, .012 if i % 2 else -.012, .0565 + .0012 * i, 9 if i % 2 else -9, 6, 0) for i in range(5)]
FLAT = [(x + .008 * j, y, -.0115 + .0012 * (i + j), 3, 3, 30 * (i + j)) for j, y in enumerate((.040, -.040)) for i, x in enumerate((-.062, -.002, .056))] + [(-.030, .002, -.008, 0, 4, 20), (.030, -.002, -.008, 4, 0, 70)]
RING = [(math.cos(a) * .116, math.sin(a) * .116, -.011 + .002 * (k % 3), 0, 0, math.degrees(a)) for k, a in enumerate(math.tau * k / 11 for k in range(11))]
def heap(make, n=13):
    out = []
    for k in range(n):
        x, y = (k % 4 - 1.5) * .034 + U(-.005, .005), (k // 4 % 3 - 1) * .044 + U(-.006, .006)
        out += [move(o, (x, y, .026 + .010 * (k // 6)), (U(-16, 16), U(-16, 16), U(0, 360))) for o in make()]
    return out
def pan(w, d, h=.046, t=.007):
    Q = [box((w - 2 * t, d - 2 * t, .004), (0, 0, .018), STEEL_D, mat="Metal", skip="xXyYz")]
    for sx in (-1, 1): Q.append(box((t, d, h), (sx * (w - t) / 2, 0, h / 2), STEEL, bevel=.002, mat="Metal", skip="z"))
    for sy in (-1, 1): Q.append(box((w - 2 * t, t, h), (0, sy * (d - t) / 2, h / 2), STEEL, mat="Metal", skip="xXz"))
    for sy in (-1, 1): Q.append(box((w, .010, .005), (0, sy * (d / 2 - .002), h + .001), STEEL, bevel=.0015, mat="Metal"))
    return Q
for name, make in PIECES.items():
    join("Top_" + name, lay(make, LINE, 0)); join("Flat_" + name, lay(make, FLAT, 0)); join("Ring_" + name, lay(make, RING, 0))
    if name != "caramelized_onion": join("Box_" + name, pan(.162, .188) + heap(make))
# --- sauces -----------------------------------------------------------------------------------------------------
SAUCES = {"mustard": "#F5C518", "ketchup": "#D8261C", "mayo": "#FFF8E1", "bbq": "#4E1A0E", "chili": "#F0501E", "garlic_yogurt": "#F4F6EE", "honey_mustard": "#DE9A22", "chimichurri": "#4E8A2C", "tahini": "#D8BC88"}
def bottle(col, cap="#F4EEE2"):
    c2 = shade(col, -.12)
    return lathe([(.034, 0), (.041, .007), (.042, .060), (.039, .108), (.030, .130), (.024, .134), (.0255, .136), (.0255, .152), (.018, .156), (.0165, .158), (.006, .196), (.0045, .199), (0, .199)], 14, col=col, mat="Gloss", cols=[c2, col, col, col, col, col, cap, cap, cap, col, col, col])
for i, (name, col) in enumerate(SAUCES.items()):
    bias, ph, lift = (-.006, .006, -.010, .010)[i % 4], i * 1.5, .0022 * (i % 4)
    join("Top_" + name, [tube([(-.145 + .29 * t, -(bias + math.sin(t * math.tau * 2.5 + ph) * .017), .058 + lift - .0015 * math.cos(t * math.tau)) for t in [k / 28 for k in range(29)]], .0082, 6, col, "Gloss", side=(0, 1, 0))])
    join("Flat_" + name, [tube([(-.072 + .144 * t, math.sin(t * math.tau * 3.5 + ph) * .050, -.0095 + lift) for t in [k / 36 for k in range(37)]], .0075, 6, col, "Gloss", side=(0, 0, 1))])
    join("Ring_" + name, [tube([(math.cos(a) * (.104 + .016 * math.sin(a * 9 + ph)), math.sin(a) * (.104 + .016 * math.sin(a * 9 + ph)), -.009 + lift) for a in [math.tau * k / 60 for k in range(60)]], .0068, 5, col, "Gloss", side=(0, 0, 1))])
    label = {"honey_mustard": "#F4EEE2", "garlic_yogurt": "#3E8FA6", "chimichurri": "#F4EEE2", "tahini": "#8A4B25", "chili": "#F5C518"}
    join("Bottle_" + name, [bottle(col, label.get(name, "#F4EEE2"))] + ([lathe([(.0428, .040), (.0424, .078)], 14, col=label[name], mat="Gloss")] if name in label else []))
# --- drinks: the glass, and the machine that fills it ---------------------------------------------------------------
Z = -.047
tulip = [(.018, 0), (.027, .004), (.030, .016), (.021, .042), (.022, .052), (.029, .078), (.0275, .078), (.0200, .052), (0, .050)]
join("Drink_tea", [lathe([(.026, 0), (.046, .006), (.047, .009), (.030, .005), (0, .005)], 18, (0, 0, Z), WHITE, mat="Gloss", cols=[WHITE, "#D8403A", WHITE, WHITE]),
    lathe([(r * 1.25, z * 1.15) for r, z in tulip[:5]] + [(.033, .078), (.0355, .090), (.034, .090), (.0315, .079), (0, .079)], 16, (0, 0, Z + .006), "#B8481A", mat="Gloss", cols=["#8E2E0E"] * 2 + ["#A83C12", "#B8481A", "#C05420", "#F2E4DA", "#F2E4DA", "#F2E4DA", "#C8561E"]), move(box((.046, .007, .002), (0, 0, 0), STEEL, mat="Metal"), (.044, -.022, Z + .012), (0, 0, 30))])
join("Drink_coffee", [lathe([(.030, 0), (.033, .003), (.043, .108), (.046, .110), (.046, .116), (.040, .121), (0, .122)], 18, (0, 0, Z), WHITE, mat="Clay", cols=[WHITE, WHITE, WHITE, "#3A2A22", "#3A2A22", "#4A372C"]), lathe([(.0362, .034), (.0412, .078)], 18, (0, 0, Z), "#A8683A")])
def tall(col, top, straw): return [lathe([(.031, 0), (.034, .003), (.040, .108), (.0425, .128), (.0405, .128), (.038, .112), (0, .112)], 18, (0, 0, Z), col, mat="Gloss", cols=[shade(col, -.10), col, col, "#F2F7F8", "#F2F7F8", top]), tube([(.006, .004, Z + .09), (.018, .010, Z + .170)], .0040, 6, straw, "Gloss")]
join("Drink_orange_juice", tall("#FFA61E", "#FFC45A", "#E5533D") + [lathe([(.024, 0), (.024, .005), (.020, .0055), (0, .0055)], 14, (-.036, -.010, Z + .126), "#FFB53A", (90, 0, 30), cols=["#F08A1C", "#FFF0CE", "#FFB53A"], mat="Gloss")])
join("Drink_green_smoothie", tall("#7DB53C", "#9CCB5C", WHITE) + [move(leaf(.030, .020, "#3E8433"), (-.014, -.010, Z + .120), (0, -25, 130))])
H = lambda name, parts: join("Machine_" + name, parts)
R_ = "#C8382B"
kettle = lambda r, h, z, col, lid: [lathe([(r * .86, 0), (r, h * .16), (r * .96, h * .55), (r * .66, h * .92), (r * .62, h), (r * .30, h * 1.10), (0, h * 1.12)], 20, (0, 0, z), col, mat="Gloss" if lid else "Metal", angle=45)]
H("tea", [box((.170, .150, .020), (0, 0, .010), IRON, bevel=.005, mat="Gloss"), torus(.044, .005, 18, 6, (0, 0, .022), "#FF8A3A", mat="Glow")] + kettle(.072, .110, .026, STEEL, 0) + kettle(.052, .086, .138, R_, 1) + [ball(.010, (0, 0, .241), IRON, mat="Gloss"),
    tube([(0, -.060, .068), (0, -.092, .086), (0, -.104, .118)], .0095, 7, STEEL, "Metal", taper=.6, side=(1, 0, 0)), tube([(0, -.042, .172), (0, -.070, .186), (0, -.082, .208)], .0080, 7, R_, "Gloss", taper=.6, side=(1, 0, 0)), tube([(.066, 0, .060), (.100, 0, .070), (.100, 0, .118), (.056, 0, .122)], .0062, 6, IRON, "Gloss", side=(0, 1, 0)), tube([(.046, 0, .166), (.076, 0, .172), (.076, 0, .208), (.040, 0, .214)], .0055, 6, IRON, "Gloss", side=(0, 1, 0))])
H("coffee", [box((.175, .150, .045), (0, 0, .0225), IRON, bevel=.006, mat="Gloss"), box((.175, .070, .230), (0, .040, .115), R_, bevel=.012, seg=2, mat="Gloss"), box((.175, .150, .070), (0, 0, .225), R_, bevel=.014, seg=2, mat="Gloss"), box((.135, .070, .004), (0, -.036, .047), STEEL, mat="Metal"), cyl(.022, .018, .030, (0, -.036, .178), STEEL, 14, mat="Metal"), tube([(0, -.050, .172), (0, -.105, .168)], .0080, 7, IRON, "Gloss"), ball(.010, (-.050, -.076, .232), CREAM, mat="Gloss"), ball(.010, (.050, -.076, .232), "#6FBF5B", mat="Glow"), cyl(.040, .046, .034, (0, .010, .276), "#5A3A24", 16, mat="Glass")])
H("orange_juice", [box((.165, .140, .026), (0, 0, .013), IRON, bevel=.006, mat="Gloss"), box((.040, .040, .250), (0, .044, .140), STEEL, bevel=.006, mat="Metal"), lathe([(.020, 0), (.052, .018), (.056, .034), (.050, .034), (.020, .016), (0, .030)], 18, (0, -.012, .130), STEEL, mat="Metal"), ball(.036, (0, -.012, .176), "#FF9A1E", (1, 1, .8), segs=12, rings=8, mat="Gloss"), box((.050, .100, .016), (0, .006, .214), STEEL, bevel=.005, mat="Metal"), tube([(.026, .040, .240), (.060, .020, .252), (.066, -.060, .276)], .0070, 6, STEEL, "Metal", side=(0, 0, 1)), ball(.013, (.066, -.064, .277), R_, mat="Gloss")] + [ball(.029, (x, y, .053), "#FF9A1E", segs=10, rings=7, mat="Gloss") for x, y in ((-.052, .020), (.054, .026))])
H("green_smoothie", [lathe([(.062, 0), (.064, .010), (.052, .070), (.046, .076), (0, .076)], 4, (0, 0, 0), IRON, phase=.5, mat="Gloss"), ball(.012, (0, -.046, .036), "#6FBF5B", (1, .6, 1), mat="Glow"), lathe([(.036, 0), (.040, .004), (.056, .100), (.056, .104)], 18, (0, 0, .076), "#86BC46", mat="Gloss", cols=["#86BC46", "#8FC74A", "#DDEBEE"]), lathe([(.056, 0), (.058, .060), (.055, .060), (0, .062)], 18, (0, 0, .180), "#DDEBEE", mat="Gloss", cols=["#DDEBEE", IRON, IRON]), cyl(.026, .022, .018, (0, 0, .250), IRON, 14, mat="Gloss"), tube([(.054, 0, .100), (.090, 0, .112), (.090, 0, .190), (.056, 0, .206)], .0075, 6, IRON, "Gloss", side=(0, 1, 0))])

# --- where things come from ---------------------------------------------------------------------------------------------
def copy_of(name, loc, rot=(0, 0, 0), s=1.0):
    o = bpy.data.objects[name].copy(); o.data = o.data.copy(); bpy.context.scene.collection.objects.link(o); return move(o, loc, rot, (s, s, s))
W1, W2 = "#C08A4C", "#A8743C"
P = [box((.400, .270, .010), (0, 0, .010), W2, mat="Wood")]
for k, z in enumerate((.022, .042, .062)):
    for s in (-1, 1): P += [box((.416, .010, .017), (0, s * .138, z), [W1, W2][k % 2], bevel=.003, mat="Wood"), box((.010, .280, .017), (s * .205, 0, z), [W2, W1][k % 2], bevel=.003, mat="Wood")]
P.append(box((.386, .256, .006), (0, 0, .022), "#F4EBDA"))
P += [copy_of("Bread_classic", (0, -.066, .072), (0, 0, 4), .86), copy_of("Bread_classic", (.004, .070, .072), (0, 0, -3), .86), copy_of("Bread_sesame", (.006, .004, .120), (4, 0, 2), .86)]
join("BreadCrate", P)
P = pan(.300, .250, .060)
ice = [ball(U(.014, .020), (U(-.13, .13), U(-.105, .105), .034 + U(-.004, .004)), "#E6F4F8", (1, 1, .8), (U(0, 90), 0, 0), 5, 4, "Gloss") for _ in range(46)]
P += ice + [move(sausage_part(.205, .0200, c, "Gloss", 10, 0), (x, .006, .064 + .004 * (k % 2)), (0, 0, 90 + 4 * (k % 2))) for k, (x, c) in enumerate(((-.108, "#E0796B"), (-.062, "#D66A5C"), (-.016, "#E8A08A")))]
o = blob([("s", (.080, 0, .064), (.056, .086, .016))], "#B8322C", 300, voxel=.006, smooth=3, mat="Gloss")
recolor(o, lambda co, n: "#F6E6DC" if (co.x - .08) ** 2 / .045 ** 2 + co.y ** 2 / .074 ** 2 > 1 or math.sin(co.x * 120 + co.y * 60) > .86 else "#B8322C"); join("MeatBox", P + [o])
P = [box((.300, .240, .012), (0, 0, .012), "#9AA890", bevel=.004)]
for s in (-1, 1): P += [box((.300, .010, .050), (0, s * .117, .034), "#8C9B82", bevel=.003), box((.010, .226, .050), (s * .146, 0, .034), "#8C9B82", bevel=.003)]
for i in range(3):
    for j in range(3): P += [lathe([(.022, .002), (.030, .016), (.026, .016), (0, .006)], 10, (-.100 + i * .060, -.068 + j * .068, .020), "#AEBBA4"), ball(.0250, (-.100 + i * .060, -.068 + j * .068, .052), ["#F0D2AE", "#E2B184", "#F7E6D2"][(i + 2 * j) % 3], (1, 1, 1.24), segs=12, rings=8, mat="Gloss")]
P += [box((.070, .100, .046), (.092, .050, .042), "#FBF1D2", bevel=.008, seg=2, mat="Gloss"), ball(.030, (.090, -.058, .046), "#D8301F", (1, 1, .86), segs=12, rings=8, mat="Gloss"), tube([(.090, -.058, .070), (.092, -.056, .080)], .003, 5, "#3F7D2B")] + [move(leaf(.060, .036, "#3E8433"), (.060 + .018 * k, -.004, .050), (20, 0, 60 + 30 * k)) for k in range(3)]
join("EggBox", P)
# --- grill: twelve places under a cover that comes off, and a warm zone with six; real size -----------------------------------
GD, CELL, FIRE, WARM = .480, .112, .682, .344   # places are CELL wide in two rows
DARK, WX = "#2F3338", -(.682 / 2 + .010 + .344 / 2)
W = FIRE + WARM + .044
CX = (FIRE / 2 + .016 + WX - WARM / 2 - .016) / 2
P = [box((W, GD + .030, .085), (CX, 0, 0), DARK, bevel=.012, seg=2, skip="z")]
for s in (-1, 1): P.append(box((W - .020, .020, .012), (CX, s * (GD / 2 + .002), .0475), STEEL, bevel=.003, mat="Metal", skip="z"))
for x in (FIRE / 2 + .005, -FIRE / 2 - .005, WX - WARM / 2 - .005): P.append(box((.012, GD - .014, .012), (x, 0, .0475), STEEL, bevel=.003, mat="Metal", skip="z"))
P.append(move(pane(FIRE, GD - .018, (0, 0, 0), "#B32C0A", "Glow"), rot=(-90, 0, 0), loc=(0, 0, .0440)))
for k in range(25): P.append(box((.0080, GD - .018, .012), (-.324 + k * .027, 0, .0535), "#25282C", bevel=.002, skip="z"))
P.append(box((WARM, GD - .018, .008), (WX, 0, .0500), "#A9B0B5", bevel=.002, mat="Metal", skip="z"))
for k in range(4): P.append(box((.004, GD - .030, .004), (WX - .168 + k * .112, 0, .0552), "#8C949A", mat="Metal", skip="z"))
P.append(box((WARM - .010, .004, .004), (WX, 0, .0552), "#8C949A", mat="Metal", skip="z"))
for x in (.26, .14, .02, WX): P += [lathe([(.021, 0), (.019, .018), (.015, .021), (0, .021)], 12, (x, GD / 2 + .014, -.004), "#C2BDB3", rot=(-90, 0, 0)), box((.005, .005, .017), (x, GD / 2 + .036, .004), "#33363B")]
P += [box((.022, .008, .012), (-.08, GD / 2 + .016, -.004), "#FF5038", mat="Glow"), box((.022, .008, .012), (WX + .06, GD / 2 + .016, -.004), "#FFB03A", mat="Glow")]
join("Grill", P, weighted=True)
P = [box((CELL * 2 + .004, GD - .016, .020), (0, 0, .066), "#50565C", bevel=.006, seg=2, mat="Metal", skip="z")] + [box((.006, GD - .07, .004), (x, 0, .0775), "#3E4348", mat="Metal") for x in (-.07, -.035, 0, .035, .07)]
P.append(tube([(0, -.060, .076), (0, -.050, .100), (0, .050, .100), (0, .060, .076)], .0070, 7, IRON, "Gloss", side=(1, 0, 0))); join("GrillCover", P, weighted=True)
join("OnionPot", [box((.168, .168, .030), (0, 0, .015), DARK, bevel=.008, seg=2, mat="Gloss"), torus(.046, .006, 20, 6, (0, 0, .032), "#FF7A33", mat="Glow"), lathe([(.066, 0), (.074, .004), (.080, .054), (.084, .055), (.084, .060), (.076, .060), (.070, .012), (0, .010)], 22, (0, 0, .036), IRON, mat="Gloss", cols=[IRON, IRON, IRON, "#5A6168", "#5A6168", "#454B51", "#454B51"]), *[tube([(x * .080, -.022, .084), (x * .098, -.014, .090), (x * .098, .014, .090), (x * .080, .022, .084)], .0055, 6, "#8A4B25", "Gloss", side=(0, 0, 1)) for x in (-1, 1)], lathe([(.011, 0), (.010, .010), (0, .010)], 10, (.050, .084, .015), "#C2BDB3", rot=(-90, 0, 0))])
join("OnionMass", [cyl(.070, .072, .006, (0, 0, .075), "#8A4A1E", 18, mat="Cook")] + [torus(U(.012, .020), .0042, 10, 5, (math.cos(k * 2.399) * .052 * math.sqrt((k + .5) / 20), math.sin(k * 2.399) * .052 * math.sqrt((k + .5) / 20), .081 + U(0, .006)), ["#B86824", "#A85A20", "#9A4E1C", "#C67A34"][k % 4], (U(-22, 22), U(-22, 22), 0), (1, U(.7, 1), 1), "Cook") for k in range(20)])
P = [box((.400, .300, .046), (0, 0, .035), R_, bevel=.014, seg=2, mat="Gloss"), box((.376, .274, .010), (0, 0, .061), STEEL, bevel=.004, mat="Metal")]
for c in (-.125, 0, .125):
    for k in range(3): P.append(box((.012, .245, .006), (c - .034 + k * .034, 0, .0665), "#FF7A33", mat="Glow"))
    for k in range(2): P.append(box((.006, .255, .014), (c - .017 + k * .034, 0, .070), "#3A3F44", bevel=.002, mat="Gloss"))
for x in (-.170, .170):
    for y in (-.115, .115): P.append(cyl(.013, .013, .014, (x, y, .007), IRON, 8))
for x in (-.125, 0, .125): P.append(lathe([(.014, 0), (.013, .012), (0, .012)], 12, (x, .150, .036), CREAM, rot=(-90, 0, 0), mat="Gloss"))
join("Toaster", P)
join("Board", [box((.540, .0815, .030), (0, -.1245 + k * .083, 0), ["#E0A468", "#D3935A", "#E6AE74", "#D99C62"][k], bevel=.004, mat="Wood", skip="z") for k in range(4)], weighted=True)
for o in list(bpy.data.objects):  # each thing only shades itself
    if o.name.startswith(("Box_", "Machine_", "Bread", "Meat", "Egg", "Grill", "Onion", "Toaster", "Board", "Main_")) and o.name != "Main_sausage": bake_ao([o], dist=.045, strength=.5, occluders=[o])
save("food")
