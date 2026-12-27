"""Everything on the counter. Each object keeps the origin gameplay code expects."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from kit import *
reset()
STEEL, STEEL_D = "#C9CED2", "#9AA1A7"
CRUST, CRUST_D, BASE, CRUMB = "#D08038", "#AC5C26", "#E6BC7E", "#F0D49C"

def bake(co, n):  # oven gradient: dark glazed top -> pale base
    t = min(1, max(0, n.z * .5 + .5))
    return mix(BASE, CRUST, min(1, t / .55)) if t < .55 else mix(CRUST, CRUST_D, (t - .55) / .45)

# --- grill -----------------------------------------------------------------
P = [box((.68, .44, .085), (0, 0, 0), "#2F3338", bevel=.012, seg=2, skip="z")]
for a in ((.64, .022, 0, .189), (.64, .022, 0, -.189)): P.append(box((a[0], a[1], .012), (a[2], a[3], .0475), STEEL, bevel=.003, mat="Metal", skip="z"))
for sx in (-1, 1): P.append(box((.022, .356, .012), (sx * .309, 0, .0475), STEEL, bevel=.003, mat="Metal", skip="z"))
P.append(move(pane(.596, .356, (0, 0, 0), "#B32C0A", "Glow"), rot=(-90, 0, 0), loc=(0, 0, .0440)))
for k in range(13): P.append(box((.014, .354, .014), (-.27 + k * .045, 0, .0535), "#25282C", bevel=.003, skip="z"))
P.append(lathe([(.024, 0), (.022, .020), (.018, .024), (0, .024)], 12, (.26, .220, -.004), "#C2BDB3", rot=(-90, 0, 0)))
P.append(box((.005, .006, .020), (.26, .246, .004), "#33363B"))
P.append(box((.022, .008, .012), (.19, .222, -.004), "#FF5038", mat="Glow"))
for sx in (-1, 1): P.append(tube([(sx * .345, .10, .0), (sx * .372, .08, .0), (sx * .372, -.08, .0), (sx * .345, -.10, .0)], .008, 6, STEEL, "Metal", side=(0, 0, 1)))
join("Grill", P, weighted=True)

# --- cutting board ---------------------------------------------------------
P = []
for k in range(4): P.append(box((.46, .1035, .032), (0, -.15675 + k * .1045, 0), ["#E0A468", "#D3935A", "#E6AE74", "#D99C62"][k], bevel=.004, mat="Wood", skip="z"))
join("Board", P, weighted=True)

# --- buns ------------------------------------------------------------------
def closed_bun(loc=(0, 0, 0)):
    b = blob([("c", (-.020, -.105, .008), (-.020, .105, .008), .036), ("c", (.020, -.105, .008), (.020, .105, .008), .036), ("s", (0, 0, -.006), (.054, .140, .026))], CRUST, 260, voxel=.0065, smooth=4, mat="Gloss")
    recolor(b, lambda co, n: CRUMB if abs(co.x) < .006 and co.z > .02 else bake(co, n))
    return move(b, loc)

P = [box((.24, .35, .010), (0, 0, .005), STEEL, bevel=.002, mat="Metal", skip="z")]
for sx in (-1, 1): P.append(box((.010, .35, .024), (sx * .115, 0, .022), STEEL_D, bevel=.003, mat="Metal", skip="z"))
for sy in (-1, 1): P.append(box((.220, .010, .024), (0, sy * .170, .022), STEEL_D, bevel=.003, mat="Metal", skip="z"))
P.append(box((.205, .318, .004), (0, 0, .0125), "#F4EBDA", skip="z"))
P += [closed_bun((-.053, 0, .046)), closed_bun((.053, 0, .046))]
join("BunTray", P)

# split bun: one closed cross-section swept along X, groove included
prof = [(.040, .046, 0), (.056, .049, 0), (.071, .038, 0), (.080, .014, 0), (.077, -.012, 0), (.064, -.033, 0), (.040, -.045, 0), (0, -.047, 0)]
prof = prof + [(-y, z, c) for y, z, c in reversed(prof[:-1])] + [(-.032, .032, 1), (-.029, .010, 1), (-.016, -.006, 1), (0, -.010, 1), (.016, -.006, 1), (.029, .010, 1), (.032, .032, 1)]
xs = [-.208, -.203, -.190, -.165, -.125, -.06, .06, .125, .165, .190, .203, .208]
v, f = [], []
for x in xs:
    s = max(.0, 1 - (abs(x) / .2085) ** 4.2) ** .42
    v += [(x, y * s, (z - .004) * s + .004 - (1 - s) * .012) for y, z, _ in prof]
n = len(prof)
for i in range(len(xs) - 1):
    for j in range(n):
        k = (j + 1) % n; f.append((i * n + j, i * n + k, (i + 1) * n + k, (i + 1) * n + j))
f.append(tuple(range(n))); f.append(tuple((len(xs) - 1) * n + j for j in range(n)))
me = from_pydata(v, f); fix_normals(me)
b = finish(me, CRUST, "Gloss", None)
mv = b.data
inner = {i for i in range(len(v)) if prof[i % n][2]}
ca = mv.color_attributes["Col"]
for p in mv.polygons:
    isin = sum(vi in inner for vi in p.vertices) >= 3
    for li in p.loop_indices:
        vv = mv.vertices[mv.loops[li].vertex_index]
        ca.data[li].color = lin(CRUMB if isin else bake(vv.co, vv.normal))
join("Bun", [b])
P = []
for k in range(16):
    sy = -1 if k % 2 else 1
    P.append(ball(.0062, (-.150 + k * .020, sy * (.052 + .008 * math.sin(k * 2.1)), .047 - .003 * abs(math.sin(k * 2.1))), "#FBEFCB", (1.5, .95, .55), (0, 0, k * 37), 6, 4))
join("BunSeeds", P)

join("Sausage", [sausage_part()])

# --- sauces: single continuous squiggle ribbons ------------------------------
for name, col, bias, phase, lift in (("mustard", "#F5C518", -.006, 0.0, 0), ("ketchup", "#D8261C", .006, 1.6, .0025), ("mayo", "#FFF8E1", -.010, 3.1, .005), ("bbq", "#4E1A0E", .010, 4.5, .0075)):
    pts = []
    for k in range(29):
        t = k / 28
        pts.append((-.145 + .29 * t, -(bias + math.sin(t * math.tau * 2.5 + phase) * .017), .058 + lift - .0015 * math.cos(t * math.tau)))
    join("Sauce_" + name, [tube(pts, .0085, 6, col, "Gloss", side=(0, 1, 0))])

def pickle(loc, rot, r=.024):
    return lathe([(r, 0), (r, .0062), (r * .84, .0078), (r * .45, .0078), (0, .0078)], 12, loc, "#86CC4A", rot, cols=["#2F7A20", "#4E9A30", "#8FD453", "#C6EC98"], mat="Gloss")
join("Pickles", [pickle((-.110 + i * .055, (.013 if i % 2 else -.013), .061 + .001 * i), (10 if i % 2 else -10, 8, i * 18)) for i in range(5)])
join("Onions", [torus(.0185, .0050, 12, 6, (-.105 + i * .052, (-.012 if i % 2 else .012), .069), ["#B86824", "#C97B34"][i % 2], (10 if i % 2 else -10, 6, i * 35), mat="Gloss") for i in range(5)])

# --- prep pans ---------------------------------------------------------------
def pan(w, d, h=.050):
    t = .008
    Q = [box((w - 2 * t, d - 2 * t, .004), (0, 0, .004), STEEL_D, mat="Metal", skip="xXyYz")]
    for sx in (-1, 1): Q.append(box((t, d, h), (sx * (w - t) / 2, 0, h / 2), STEEL, bevel=.002, mat="Metal", skip="z"))
    for sy in (-1, 1): Q.append(box((w - 2 * t, t, h), (0, sy * (d - t) / 2, h / 2), STEEL, mat="Metal", skip="xXz"))
    for sy in (-1, 1): Q.append(box((w + .016, .014, .005), (0, sy * (d / 2 + .002), h + .001), STEEL, bevel=.0015, mat="Metal"))
    return Q
P = pan(.19, .21)
for i, (x, y, z) in enumerate([(-.048, .052, .020), (0, .056, .022), (.048, .050, .020), (-.052, 0, .021), (0, .004, .025), (.052, -.004, .021), (-.046, -.052, .020), (.004, -.050, .023), (.048, -.054, .020), (-.026, .026, .031), (.028, .024, .032), (.002, -.026, .033), (-.036, -.028, .031), (.040, -.028, .030)]):
    P.append(pickle((x, y, z), (((i % 3) - 1) * 12, (i % 2) * 14 - 7, i * 37), .025))
for x, y, r in ((-.030, -.012, 26), (.036, .020, -22)):
    g = blob([("c", (0, -.036, 0), (0, 0, .004), .012, .0145), ("c", (0, 0, .004), (0, .036, 0), .0145, .012)], "#3E8A2A", 90, voxel=.0045, smooth=2, mat="Gloss")
    P.append(move(g, (x, y, .049), (0, 0, r)))
join("PicklePan", P)
P = pan(.19, .25)
def onion(loc, col, s=1.0):
    return [lathe([(0, -.036), (.016, -.034), (.036, -.018), (.042, .002), (.036, .020), (.018, .034), (.007, .044), (.005, .060), (0, .062)], 12, loc, col, scale=(s, s, s), mat="Gloss", angle=None)]
P += onion((-.040, .060, .040), "#F1E9DB") + onion((.042, .054, .042), "#CF7F3C", 1.06)
for i, (x, y, z) in enumerate([(-.046, -.030, .016), (.010, -.026, .017), (.050, -.040, .016), (-.040, -.080, .018), (.016, -.078, .018), (.056, -.088, .017), (-.012, -.054, .028), (.034, -.060, .028), (-.034, -.052, .031), (.012, -.090, .029)]):
    P.append(torus(.021, .0058, 12, 6, (x, y, z), "#B8621E" if i % 2 else "#A24A7C", (((i % 3) - 1) * 14, (i % 2) * 16 - 8, i * 42), mat="Gloss"))
join("OnionPan", P)

# --- butcher pack -------------------------------------------------------------
P = [box((.175, .22, .016), (0, 0, .008), "#39424B", bevel=.004, skip="z")]
for i in range(3): P.append(move(sausage_part(.205, .0195, "#E0796B", "Gloss", 10, 0), (-.050 + i * .050, -.004, .034), (0, 0, 90)))
P.append(blob([("b", (0, .052, .034), (.176, .100, .040)), ("s", (0, .052, .050), (.080, .045, .012))], "#F4E9D6", 160, voxel=.007, smooth=2))
P.append(box((.186, .012, .053), (0, .052, .034), "#C89B62", bevel=.003, skip="z"))
P.append(lathe([(.024, 0), (.024, .005), (.020, .008), (0, .008)], 14, (0, .052, .0605), "#C8382B", mat="Gloss"))
join("SausagePack", P)

# --- squeeze bottles, plate -----------------------------------------------------
def bottle(col, cap="#F4EEE2"):
    c2 = shade(col, -.12)
    return lathe([(.034, 0), (.041, .007), (.042, .060), (.039, .108), (.030, .130), (.024, .134), (.0255, .136), (.0255, .152), (.018, .156), (.0165, .158), (.006, .196), (.0045, .199), (0, .199)], 14,
                 col=col, mat="Gloss", cols=[c2, col, col, col, col, col, cap, cap, cap, col, col, col])
for n, c in (("ketchup", "#D42A1E"), ("mustard", "#F0BE14"), ("mayo", "#F3ECD8"), ("bbq", "#6A2015")): join("Bottle_" + n, [bottle(c)])
join("Plate", [lathe([(.095, -.008), (.100, -.006), (.160, .006), (.170, .0095), (.166, .0125), (.150, .009), (.112, .001), (0, .001)], 24, col="#D9D3C8", scale=(1.24, .80, 1), mat="Gloss",
     cols=["#D8D2C6", "#D8D2C6", "#D8D2C6", "#C86B30", "#C86B30", "#D9D3C8", "#DDD7CC"])])

# --- first-person hands ----------------------------------------------------------
SK, SL, CU = "#EFAF8A", "#247A73", "#F2ECE0"
def arm(s):
    e, w = Vector((s * .125, .40, -.225)), Vector((s * .036, .120, -.058))
    d = (e - w)
    q = lambda t: w + d * t
    return [loft([(q(1), .066, .066), (q(.55), .062, .062), (q(.10), .054, .054)], 12, SL, side=(1, 0, 0)),
            loft([(q(.16), .058, .058, CU), (q(.12), .061, .061, CU), (q(-.06), .057, .057, CU), (q(-.09), .052, .052, CU), (q(-.08), .038, .038, SK)], 12, CU, side=(1, 0, 0), cap=False)]
s = 1
H = [("c", (s * .060, .20, -.100), (s * .014, .050, -.012), .037, .029), ("s", (0, .004, 0), (.040, .046, .023))]
for k in range(4):
    fx = -.028 + k * .0188; ln = [.88, 1.0, .97, .80][k if s < 0 else 3 - k]
    H += [("c", (fx, -.030, .003), (fx * 1.12, -.030 - .044 * ln, .002), .0122, .0115), ("c", (fx * 1.12, -.030 - .044 * ln, .002), (fx * 1.15, -.030 - .068 * ln, -.018), .0115, .0100)]
H += [("c", (-s * .026, .012, -.004), (-s * .054, -.022, -.004), .0145, .0125), ("c", (-s * .054, -.022, -.004), (-s * .052, -.050, -.012), .0125, .0105)]
join("HandL", arm(s) + [blob(H, SK, 620, voxel=.0045, smooth=2)])
s = -1
H = [("c", (s * .060, .20, -.100), (s * .018, .055, -.010), .037, .029), ("s", (s * .020, .008, -.002), (.026, .046, .032))]
for k in range(4):  # fingers wrapped around the handle
    y = .030 - k * .0195
    pts = [(math.radians(a), .0235) for a in (170, 110, 50, -10, -60)]
    pr = [(s * -math.cos(a) * r * (1 if s < 0 else -1), y, .002 + math.sin(a) * r) for a, r in pts]
    for a, b_ in zip(pr, pr[1:]): H.append(("c", a, b_, .0108, .0104))
H += [("c", (s * .020, -.012, .020), (s * .004, -.055, .020), .0135, .0115)]
W = "#8A4B25"
P = arm(s) + [blob(H, SK, 620, voxel=.0045, smooth=2)]
P.append(lathe([(0, -.085), (.011, -.083), (.0145, -.070), (.0120, -.02), (.0145, .050), (.0115, .070), (0, .070)], 10, (0, -.005, 0), W, rot=(90, 0, 0), mat="Gloss"))
P.append(lathe([(.0125, 0), (.0125, .014), (0, .014)], 10, (0, -.070, 0), STEEL, rot=(90, 0, 0), mat="Metal"))
P.append(tube([(0, -.080, 0), (0, -.125, -.004), (0, -.165, -.024), (0, -.192, -.028)], .0050, 6, STEEL, "Metal", side=(1, 0, 0)))
P += [box((.092, .016, .004), (0, -.198, -.028), STEEL, mat="Metal"), box((.092, .020, .004), (0, -.306, -.028), STEEL, mat="Metal")]
for k in range(5): P.append(box((.0112, .090, .004), (-.0404 + k * .0202, -.251, -.028), STEEL, mat="Metal", skip="yY"))
join("HandR", P)

# --- active bun marker ---------------------------------------------------------------
G = "#FFC83A"
P = [box((.012, .36, .008), (sx * .073, 0, 0), G, mat="Glow", skip="z") for sx in (-1, 1)] + [box((.134, .012, .008), (0, sy * .174, 0), G, mat="Glow", skip="xXz") for sy in (-1, 1)]
join("SelectorFrame", P)
join("SelectorArrow", [lathe([(0, 0), (.026, .036), (.011, .036), (.011, .066), (0, .066)], 10, col=G, mat="Glow")])
for o in list(bpy.data.objects):  # each prop only occludes itself
    if not o.name.startswith(("Sausage", "Sauce_", "Selector")) or o.name == "SausagePack": bake_ao([o], dist=.045, strength=.5, occluders=[o])
save("kitchen")
