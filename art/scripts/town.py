"""The square and its two side streets. Godot (x, z) = Blender (x, -y).
Lots tile exactly: no overlaps, no gaps.

  x -11.5   -7.5   -3.5                              8.5      13
  z -12  +--laverie--bistro--+
   METRO |  corner           |
  z -8.5 +-------+   side    |
                 |   street  +--coiffeur-peach-mint-hotel-cinema--+  z -2.35
            west |                    c a r t                     | east
           shops |                sidewalk (y = 0)                | cafes
                 |     +---- cobbled square -0.07, fountain ---+  |
                 |     +---------------------------------------+  +-------+  z 13.5
                 |                                                   TRAM |
  z 17.5         +------------------ south shops -------------------------+
"""
import sys, os, random; sys.path.insert(0, os.path.dirname(__file__))
from kit import *
reset()
rnd = random.Random(1337)
X0, X1, ZN, ZS, ZA, XA = -7.5, 8.5, -2.35, 17.5, -12.0, -3.5   # square, end of the side street, its east wall
XW, ZW, XE, ZE = -11.5, -8.5, 13.0, 13.5                        # the two street ends: metro (west), tram (east)
SX0, SX1, SZ0, SZ1, SY = -4.8, 6.0, 3.4, 12.4, -0.07            # cobbled area
INSTANCES = []

# --- textures (tiny, tiling, shared) ----------------------------------------------------
def save_png(name, a):
    h, w, _ = a.shape
    im = bpy.data.images.new(name, w, h, alpha=False); im.colorspace_settings.name = "sRGB"
    im.pixels.foreach_set(np.dstack([np.clip(a, 0, 1), np.ones((h, w))]).astype(np.float32).ravel())
    im.filepath_raw = os.path.join(ROOT, "assets", "textures", name + ".png"); im.file_format = "PNG"; im.save(); bpy.data.images.remove(im)
def textures():
    n = 256; r = np.random.default_rng(3); y, x = np.mgrid[0:n, 0:n]
    # brick: 4 x 8 courses, tile = 1.0 m x 0.56 m
    row = y // 32; sx = (x + (row % 2) * 32) % n; col = sx // 64; ly, lx = y % 32, sx % 64
    d = np.minimum(np.minimum(lx, 63 - lx), np.minimum(ly, 31 - ly)).astype(float)
    m = np.clip((d - 1.2) / 1.6, 0, 1)[..., None]
    tone = r.uniform(.84, 1.06, (8, 4))[row, col][..., None]
    noise = r.normal(0, .012, (n, n, 1))
    top = np.where(31 - ly < 5, 1.05, 1.0)[..., None]
    save_png("brick", np.array([.80, .70, .60]) * (1 - m) + np.array([.74, .37, .26]) * tone * top * m + noise)
    # wood: neutral grain, multiplied by vertex colour. U runs along the grain
    g = np.zeros((n, n))
    for k in range(1, 7): g += np.sin(math.tau * (y * k * 3 / n) + 1.6 * np.sin(math.tau * x * (1 + k % 2) / n + k)) / k
    g = (g - g.min()) / (g.max() - g.min())
    fine = np.repeat(r.normal(0, 1, (n, 1)), n, 1); fine = (fine + np.roll(fine, 1, 0)) / 2
    w = .90 + .10 * g + .018 * fine
    save_png("wood", np.dstack([w, w * .985, w * .96]))
textures()

# --- foliage --------------------------------------------------------------------------
def foliage(name, prims, core_tris, leaves, size, cols, centre, lift=.0, voxel=.05):
    """Dark sculpted core + folded leaf cards that borrow the canopy's normals."""
    core = blob(prims, cols[0], core_tris, voxel=voxel, smooth=3, mat="Leaf")
    me = core.data; me.calc_loop_triangles()
    tl = me.loop_triangles; areas = np.array([t.area for t in tl]); cum = np.cumsum(areas / areas.sum())
    zs = [v.co.z for v in me.vertices]; z0, z1 = min(zs), max(zs)
    V = [tuple(v.co) for v in me.vertices]; F = [tuple(p.vertices) for p in me.polygons]
    N = [tuple(v.normal) for v in me.vertices]; FC = [mix(cols[0], cols[1], (p.center.z - z0) / (z1 - z0) * .8) for p in me.polygons]
    C = Vector(centre)
    for _ in range(leaves):
        t = tl[int(np.searchsorted(cum, rnd.random()))]
        a, b, c = (me.vertices[i].co for i in t.vertices); u, w = rnd.random(), rnd.random()
        if u + w > 1: u, w = 1 - u, 1 - w
        p = a + (b - a) * u + (c - a) * w; n = (t.normal * .5 + (p - C).normalized() * .5).normalized()
        n = (n + Vector((rnd.uniform(-.45, .45), rnd.uniform(-.45, .45), rnd.uniform(-.2, .5)))).normalized()
        s = size * rnd.uniform(.8, 1.25); q = n.cross(Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, .2)))).normalized(); r_ = n.cross(q)
        p = p + n * (lift + rnd.uniform(0, size * .35)); i = len(V)
        V += [tuple(p - q * s * .5), tuple(p + r_ * s * .30 + n * s * .12), tuple(p + q * s * .58 + n * s * .04), tuple(p - r_ * s * .30 + n * s * .12)]
        soft = (n * .35 + (p - C).normalized() * .65).normalized(); N += [tuple(soft)] * 4
        F += [(i, i + 2, i + 1), (i, i + 3, i + 2)]
        h = (p.z - z0) / (z1 - z0); k = mix(cols[1], cols[2], min(1, max(0, h * .9 + rnd.uniform(-.3, .3)))); FC += [k, shade(k, -.07)]
    m2 = from_pydata(V, F); bpy.data.objects.remove(core)
    ob = finish(m2, cols[1], "Leaf", None, name=name, face_cols=FC)
    m2.normals_split_custom_set_from_vertices(N)
    ob.name = name; m2.name = name
    return ob
GREEN = ("#2C6A28", "#4C9A34", "#8CCB4E")

def hide_template(obs): INSTANCES.extend(obs)
def place(parts, x, z, y=0.0, rot=0.0, s=1.0, tag=""):
    for o in parts:
        n = bpy.data.objects.new(f"{o.name}_{tag or len(bpy.data.objects)}", o.data)
        for m in o.modifiers:
            q = n.modifiers.new(m.name, m.type); q.keep_sharp = True; q.weight = 70
        n.location = (x, -z, y); n.rotation_euler = (0, 0, math.radians(rot)); n.scale = (s, s, s)
        bpy.context.collection.objects.link(n)

trunk = blob([("c", (0, 0, 0), (.02, .0, 1.1), .135, .085), ("c", (.02, 0, 1.1), (.0, .03, 2.3), .085, .060), ("c", (.02, 0, 1.45), (.50, -.10, 2.45), .055, .040), ("c", (.01, 0, 1.6), (-.48, .12, 2.5), .055, .040),
    ("c", (.01, .02, 1.8), (.05, -.45, 2.6), .048, .035)] + [("c", (0, 0, .10), (math.sin(a) * .22, math.cos(a) * .22, .0), .070, .040) for a in (0.4, 1.7, 2.9, 4.2, 5.4)], "#7A4E30", 420, voxel=.028, smooth=3)
trunk = join("TreeTrunk", [trunk])
canopy = foliage("TreeCanopy", [("s", p, r) for p, r in (((0, 0, 3.05), (.95, .95, .80)), ((.62, -.10, 2.75), (.62, .62, .52)), ((-.62, .12, 2.80), (.62, .62, .54)), ((.05, -.60, 2.80), (.60, .55, .50)), ((.0, .60, 2.85), (.62, .55, .52)), ((.25, -.1, 3.55), (.62, .62, .46)))],
    420, 560, .23, GREEN, (0, 0, 2.9), voxel=.075)
pot = join("Pot", [lathe([(.150, 0), (.215, .34), (.245, .345), (.245, .420), (.205, .420), (.195, .37), (0, .37)], 14, col="#C8683A", cols=["#B85C32", "#C8683A", "#D4774A", "#D4774A", "#A85028", "#4A3222"])])
bush = foliage("PotBush", [("s", (0, 0, .64), (.25, .25, .24)), ("s", (-.14, .06, .56), (.17, .17, .15)), ("s", (.14, -.05, .58), (.17, .17, .16)), ("s", (.02, .02, .86), (.17, .17, .17))], 130, 170, .125, GREEN, (0, 0, .62), voxel=.035)

# --- street lamp, bistro set, A-frame ------------------------------------------------------
IRON = "#34393E"
L = [lathe([(.150, 0), (.150, .07), (.115, .10), (.105, .30), (.062, .36), (.044, .42), (.034, 2.55), (.060, 2.58), (.064, 2.63), (.030, 2.68), (.030, 2.72), (.112, 2.76), (.112, 2.785), (0, 2.785)], 12, col=IRON, mat="Gloss")]
L.append(lathe([(.082, 2.79), (.128, 3.10), (0, 3.10)], 4, col="#FFE2A0", mat="Glow", phase=.5))
for k in range(4):
    a = math.tau * (k + .5) / 4; L.append(tube([(math.sin(a) * .098, -math.cos(a) * .098, 2.785), (math.sin(a) * .148, -math.cos(a) * .148, 3.11)], .011, 4, IRON, "Gloss", ends=False))
L.append(lathe([(0, 3.10), (.205, 3.10), (.205, 3.125), (.080, 3.235), (.036, 3.245), (.030, 3.29), (0, 3.31)], 4, col=IRON, mat="Gloss", phase=.5))
lamp = join("Lamp", L)
WL, WD = "#E2A566", "#A96A34"
S = []
for k in range(5): S.append(box((.80, .118, .032), (0, -.25 + k * .125, .735), shade(WL, (.05, -.05, .02, -.03, .04)[k]), bevel=.004, mat="Wood", skip=""))
for sx in (-1, 1):
    S.append(box((.050, .56, .040), (sx * .30, 0, .698), WD, mat="Wood", skip="Z"))
    for r in (28, -28): S.append(box((.042, .034, .78), (sx * (.30 - (.022 if r > 0 else -.022)), 0, .345), WD, rot=(r, 0, 0), mat="Wood"))
S.append(box((.54, .034, .034), (0, 0, .345), WD, mat="Wood", skip="xX"))
for sx in (-1, 1):   # round stools as in the concept art
    c = (sx * .66, 0)
    S.append(lathe([(0, .425), (.150, .425), (.158, .433), (.158, .458), (.150, .466), (0, .466)], 14, (c[0], 0, 0), WL, mat="Wood"))
    for k in range(4):
        a = math.tau * (k + .5) / 4; S.append(tube([(c[0] + math.sin(a) * .095, -math.cos(a) * .095, .428), (c[0] + math.sin(a) * .135, -math.cos(a) * .135, 0)], .017, 5, WD, "Wood", ends=False))
S.append(lathe([(.030, .751), (.036, .80), (.030, .80), (0, .785)], 10, (.18, -.10, 0), "#F2ECE0", mat="Gloss")); S.append(lathe([(.030, .751), (.058, .758), (0, .757)], 12, (.18, -.10, 0), "#F2ECE0", mat="Gloss"))
S.append(lathe([(.040, .751), (.052, .815), (.044, .815), (0, .80)], 10, (-.16, .06, 0), "#C8683A")); S.append(blob([("s", (-.16, .06, .86), (.060, .060, .055))], "#5DAE3A", 60, voxel=.014, smooth=1, mat="Clay"))
for k in range(5): S.append(ball(.017, (-.16 + math.sin(k * 1.26) * .038, .06 + math.cos(k * 1.26) * .038, .905 - .006 * (k % 2)), ["#F7C838", "#F288AF"][k % 2], segs=6, rings=4))
table = join("BistroSet", S)
A = []
for s in (-1, 1):
    r = s * 11
    A.append(box((.50, .026, .82), (0, s * .105, .405), "#C9833E", bevel=.005, rot=(r, 0, 0), mat="Wood"))
A.append(move(pane(.41, .60, (0, 0, 0), "#26343B", "Clay"), rot=(-11, 0, 0), loc=(0, -.1225, .43)))
def onboard(o, z): return move(o, rot=(-11, 0, 0), loc=(0, -.1255 + (z - .43) * .194, z))
A += [onboard(text("HOT", .13, (0, 0, 0), "#F6C33C"), .62), onboard(text("DOGS", .12, (0, 0, 0), "#F2ECE0"), .49), onboard(pane(.26, .012, (0, 0, 0), "#8FE6CB", "Clay"), .40), onboard(text("$ 5", .11, (0, 0, 0), "#8FE6CB"), .30)]
aframe = join("AFrame", A)
HT = [lathe([(0, 1.028), (.330, 1.028), (.345, 1.040), (.345, 1.062), (.330, 1.074), (0, 1.074)], 18, col=WL, mat="Wood"),
      lathe([(.030, .03), (.030, 1.03)], 8, col=IRON, mat="Gloss"), lathe([(.230, 0), (.230, .018), (.060, .045), (.030, .060)], 14, col=IRON, mat="Gloss")]
HT.append(lathe([(.040, 1.074), (.046, 1.150), (.038, 1.150), (0, 1.140)], 10, (.02, .05, 0), "#C9CED2", mat="Metal"))   # napkin tin
HT.append(box((.052, .052, .060), (.02, .05, 1.165), "#FFFDF6", bevel=.006, rot=(0, 0, 20)))
hightable = join("HighTable", HT)
BN = [box((1.50, .085, .035), (0, -.17 + k * .105, .445), shade(WL, (.04, -.04, .02, -.02)[k]), bevel=.005, mat="Wood") for k in range(4)]
BN += [box((1.50, .032, .085), (0, .215 + k * .030, .590 + k * .115), shade(WL, (.03, -.03, .02)[k]), bevel=.005, rot=(-14, 0, 0), mat="Wood") for k in range(3)]
for sx in (-1, 1):
    BN += [box((.045, .045, .43), (sx * .62, -.15, .215), IRON, bevel=.005, mat="Gloss"), box((.045, .045, .43), (sx * .62, .15, .215), IRON, bevel=.005, mat="Gloss"),
           box((.045, .40, .030), (sx * .62, 0, .418), IRON, mat="Gloss"), box((.045, .030, .46), (sx * .62, .255, .640), IRON, rot=(-14, 0, 0), mat="Gloss")]
bench = join("Bench", BN)
ST_ = "#CDBFA8"
FN = [lathe([(1.36, 0), (1.36, .10), (1.28, .12), (1.24, .36), (1.34, .40), (1.34, .48), (1.12, .48), (1.10, .20), (0, .20)], 28, col=ST_, cols=[shade(ST_, -.12), ST_, shade(ST_, -.05), ST_, shade(ST_, .06), shade(ST_, .10), shade(ST_, -.12), "#4E97A8"]),
      lathe([(1.105, .385), (0, .385)], 28, col="#7CC4D2", mat="Gloss"),
      lathe([(.24, .20), (.24, .42), (.13, .52), (.11, .95), (.17, 1.02), (.52, 1.14), (.55, 1.20), (.47, 1.20), (.10, 1.12), (.08, 1.42), (.12, 1.47), (.07, 1.58), (0, 1.62)], 18, col=ST_)]
FN.append(lathe([(.46, 1.175), (0, 1.175)], 18, col="#7CC4D2", mat="Gloss"))
for k in range(6):
    a = math.tau * k / 6; ca, sa = math.cos(a), math.sin(a)
    FN.append(tube([(ca * .50, sa * .50, 1.19), (ca * .66, sa * .66, 1.16), (ca * .76, sa * .76, .85), (ca * .80, sa * .80, .39)], .018, 5, "#BFE8F0", "Gloss", ends=False))
fountain = join("Fountain", FN)
hide_template([trunk, canopy, pot, bush, lamp, table, aframe, hightable, bench, fountain])

# --- architecture ------------------------------------------------------------------------
GLASS, GLASS_UP = "#5E8CA3", "#4F7990"
def window(x, z, w, h, frame, sill, flowers=False, shutters=None):
    Q = [pane(w, h, (x, -.012, z), GLASS_UP), picture_frame(w + .13, h + .13, .075, .055, (x, 0, z), frame)]
    Q += [box((w, .024, .032), (x, -.024, z + h * .14), frame, skip="xXY"), box((.032, .030, h), (x, -.027, z), frame, skip="zZY")]
    Q.append(box((w + .26, .15, .055), (x, -.075, z - h / 2 - .092), sill, bevel=.008, skip="Y"))
    if shutters:
        for s in (-1, 1):
            Q.append(box((w * .42, .034, h + .06), (x + s * (w / 2 + .075 + w * .21), -.017, z), shutters, bevel=.006, skip="Y"))
            for k in range(4): Q.append(box((w * .30, .012, .028), (x + s * (w / 2 + .075 + w * .21), -.040, z - h * .3 + k * h * .2), shade(shutters, -.16), skip="Y"))
    if flowers:
        zz = z - h / 2 - .064
        Q.append(box((w + .10, .15, .12), (x, -.135, zz + .06), "#B5623A", bevel=.010, skip="z"))
        Q.append(blob([("s", (x - (w + .02) * (.5 - (k + .5) / 5), -.135, zz + .145 + .012 * (k % 2)), (.080, .072, .062)) for k in range(5)], "#4F9A36", 110, voxel=.026, smooth=1))
        for k in range(7):
            Q.append(ball(.026, (x - w * .5 + w * (k + .5) / 7, -.160 + .040 * (k % 2), zz + .205 + .010 * ((k * 7) % 3)), ["#F7C838", "#F288AF", "#FFFFFF", "#C88CE8"][(k + int(abs(x) * 10)) % 4], (1, 1, .75), segs=6, rings=4))
    return Q
def door(x, w, h, col, frame, open_=False):
    Q = [picture_frame(w + .16, h + .16, .08, .07, (x, 0, h / 2 + .012), frame)]   # threshold sits 12 mm above the pavement
    if open_:
        Q += [pane(w, h, (x, -.012, h / 2), "#4A3020", "Clay"), pane(w * .55, h * .5, (x, -.016, h * .60), "#C98A4C", "Clay")]
        return Q
    Q.append(box((w, .030, h), (x, -.015, h / 2), col, skip="Yz"))
    Q += [pane(w * .62, h * .36, (x, -.040, h * .70), GLASS), picture_frame(w * .62 + .06, h * .36 + .06, .035, .018, (x, -.030, h * .70), shade(col, -.2))]
    Q.append(box((w * .62, .014, h * .24), (x, -.036, h * .26), shade(col, -.14), bevel=.004, skip="Y")); Q.append(ball(.026, (x + w * .39, -.055, h * .46), "#E2B44C", segs=8, rings=5, mat="Metal"))
    return Q
def awning(x, w, z, ca, cb, out=.62, drop=.30, n=8):
    Q = []; sw = w / n
    pr = [(0, 0), (-out * .5, -drop * .38), (-out, -drop), (-out, -drop - .026), (-out * .5, -drop * .38 - .026), (0, -.026)]
    for k in range(n):
        c = ca if k % 2 == 0 else cb; xx = x - w / 2 + sw * (k + .5)
        o = extrude(pr, sw, (0, 0, 0), c, caps=k in (0, n - 1), angle=30); xform(o.data, (xx, 0, z), (0, 0, 90)); xform(o.data, (0, 0, 0)); Q.append(o)
        r = sw / 2 - .001; Q.append(extrude([(-r, 0)] + arc(r, 5, (0, -.035), 180, 360) + [(r, 0)], .012, (xx, -out + .004, z - drop - .010), c))
    # extrude() rotated +90deg about Z maps outline x -> +Y; the outline is negative so it already points to -Y
    return Q
def roof_gable(w, d, z, h, col, wallcol, wallmat, ridge_x=True, over=.16):
    Q = []
    if ridge_x:
        t = .09
        prof = [(-over, -over * h / (d / 2)), (d / 2, h), (d + over, -over * h / (d / 2)), (d + over, -over * h / (d / 2) + t), (d / 2, h + t * 1.15), (-over, -over * h / (d / 2) + t)]
        o = extrude(prof, w, (0, 0, 0), col, angle=20); xform(o.data, (0, 0, z), (0, 0, 90)); Q.append(o)
        o = extrude([(0, 0), (d, 0), (d / 2, h)], w - .02, (0, 0, 0), wallcol, mat=wallmat); xform(o.data, (0, 0, z), (0, 0, 90)); Q.append(o)
    else:  # gable end faces the street
        t = .09; k = h / (w / 2); e = .10
        for s in (-1, 1):
            p = [(0, h), (s * (w / 2), 0), (s * (w / 2), t * 1.2), (0, h + t * 1.2)]
            Q.append(extrude(p if s > 0 else list(reversed(p)), d + over, (0, d / 2 - over / 2, z), col))
        Q.append(extrude([(-w / 2, 0), (w / 2, 0), (0, h)], d - .02, (0, d / 2, z), wallcol, mat=wallmat))
        Q.append(lathe([(.17, 0), (.17, .05), (0, .05)], 12, (0, 0, z + h * .42), "#F2E3CE", rot=(90, 0, 0))); Q.append(lathe([(.125, .052), (0, .052)], 12, (0, 0, z + h * .42), GLASS_UP, rot=(90, 0, 0), mat="Glass"))
    return Q
def chimney(x, y, z): return [box((.42, .42, 1.0), (x, y, z + .5), "#FFFFFF", mat="Brick", skip="z"), box((.52, .52, .08), (x, y, z + 1.04), "#8A7668", bevel=.01), cyl(.08, .07, .20, (x, y, z + 1.18), "#C8683A", 8)]

def building(name, cx, cz, rot, w, d, gh, uh, shop, trim, upper, umat="Clay", roof="#5E524C", rtype="x", rh=1.1, sign=None, sign_col="#FFF4DC", front=(), wins=(), extra=(), chim=None, side=None):
    """Local space: facade on y = 0 facing -Y, x along the street, z up."""
    Q = [slab(-w / 2, w / 2, 0, d, 0, gh, shop, skip="zZ"), slab(-w / 2, w / 2, 0, d, gh, gh + uh, upper, mat=umat, skip="zZ")]
    building.n = getattr(building, "n", 0) + 1; ph = .205 + .005 * (building.n % 6)   # plinths differ in height so corners never tie
    Q.append(box((w, .05, ph), (0, -.025, ph / 2), shade(trim, -.18), skip="Yz"))                                            # plinth
    Q.append(box((w, .15, .11), (0, -.075, gh + .015), trim, bevel=.012, skip="Y")); Q.append(box((w, .09, .07), (0, -.045, gh - .075), shade(trim, -.12), skip="Y"))   # string course
    Q.append(box((w, .17, .13), (0, -.085, gh + uh - .065), shade(upper if umat == "Clay" else "#E8D6BE", -.07), bevel=.014, skip="Y"))                                  # eaves
    if sign:
        sw = min(w - .40, .30 + len(sign) * .165)
        Q.append(box((sw, .07, .34), (0, -.075, gh - .30), shade(trim, -.22), bevel=.012, skip="Y")); Q.append(text(sign, .20 if len(sign) < 14 else .165, (0, -.1125, gh - .30), sign_col, spacing=1.05))
    Q += front
    for a in wins: Q += window(*a[:4], **a[4])
    Q += roof_gable(w, d, gh + uh, rh, roof, upper, umat, rtype == "x")
    if chim: Q += chimney(*chim)
    Q += extra
    ob = join(name, Q, weighted=False)
    ob.location = (cx, -cz, 0); ob.rotation_euler = (0, 0, math.radians(rot))
    c = box((w, d, 4.0), (0, d / 2, 2.0), "#FFFFFF"); c.name = "Col_" + name + "-convcolonly"
    c.location = ob.location; c.rotation_euler = ob.rotation_euler
    return ob
def shopfront(w, trim, frame, door_x, dw=.86, dh=2.02, sill=.46, top=2.18, open_=False, dcol="#8C4824"):
    """Pilasters, one door and glazed bays that fill whatever width is left."""
    Q = []; shopfront.n = getattr(shopfront, "n", 0) + 1; cz_ = 2.30 + .008 * (shopfront.n % 5)
    for s in (-1, 1): Q.append(box((.20, .10, 2.30), (s * (w / 2 - .106), -.05, 1.15), trim, bevel=.010, skip="Yz")); Q.append(box((.25, .13, .10), (s * (w / 2 - .131), -.065, cz_), shade(trim, .10), bevel=.008, skip="Y"))
    Q += door(door_x, dw, dh, dcol, frame, open_)
    for a, b in ((-w / 2 + .28, door_x - dw / 2 - .16), (door_x + dw / 2 + .16, w / 2 - .28)):
        bw = b - a
        if bw < .45: continue
        c = (a + b) / 2; h = top - sill
        Q += [pane(bw - .10, h - .10, (c, -.012, (top + sill) / 2), GLASS), picture_frame(bw, h, .07, .065, (c, 0, (top + sill) / 2), frame), box((bw + .06, .14, .06), (c, -.070, sill - .032), shade(trim, .12), bevel=.008, skip="Y")]
        n = max(1, round(bw / .75))
        for k in range(1, n): Q.append(box((.035, .036, h - .14), (c - bw / 2 + bw * k / n, -.030, (top + sill) / 2), frame, skip="zZY"))
        Q.append(box((bw - .14, .030, .030), (c, -.027, top - .42), frame, skip="xXY")); Q.append(box((bw, .022, sill - .34), (c, -.011, .22 + (sill - .30) / 2), shade(trim, -.10), skip="Yz"))
    return Q
def gateway(w, h, frame, glow="#F2B25C"):
    """Big open entrance people stream in and out of."""
    Q = [pane(w, h, (0, -.012, h / 2), "#2C211B", "Clay"), picture_frame(w + .30, h + .30, .15, .12, (0, 0, h / 2 + .012), frame)]
    for k in range(3): Q.append(pane(w * .62, .05, (0, -.020, .20 + k * .16), shade("#4A3A2E", .10 * k), "Clay"))
    Q.append(pane(w * .70, .16, (0, -.020, h - .22), glow, "Glow"))
    return Q
def row(xs, z, w, h, sill, frame=None, flowers=()):
    return [(x, z, w, h, dict(frame=frame or CR, sill=sill, flowers=k in flowers)) for k, x in enumerate(xs)]
F = dict(flowers=True); CR = "#F5F0E6"
# west side, facing +X (local +x = north)
OR, TE, OC, SG = "#F0932E", "#2C7D92", "#D9A02E", "#7E9C6A"
building("Boulangerie", X0, 2.10, 90, 4.4, 3.0, 2.95, 2.5, OR, "#D87A18", "#F4DDB8", roof="#A8502F", sign="BOULANGERIE", front=shopfront(4.4, "#D87A18", "#FCE9CC", .15, open_=True) + awning(1.35, 1.35, 2.42, "#E5573D", "#FFF6E6", .50, .22, 6) + awning(-1.27, 1.35, 2.42, "#E5573D", "#FFF6E6", .50, .22, 6),
         wins=[(x, 4.10, .72, 1.12, dict(frame=CR, sill="#D68C58", flowers=True)) for x in (-1.35, 0, 1.35)], chim=(1.2, 1.9, 5.7))
building("Confiserie", X0, -2.15, 90, 4.1, 3.0, 2.85, 3.0, TE, "#1E5E70", "#FFFFFF", "Brick", roof="#4E5A66", sign="CONFISERIE", front=shopfront(4.1, "#1E5E70", "#D9EEF2", -.9, dcol="#E8C15A"),
         wins=[(x, 4.25, .72, 1.16, dict(frame=CR, sill="#CDBBA2", flowers=x == 0)) for x in (-1.3, 0, 1.3)])
building("Fromagerie", X0, -6.35, 90, 4.3, 4.0, 2.95, 2.4, OC, "#A87618", "#F2DFC0", roof="#A8502F", sign="FROMAGERIE", front=shopfront(4.3, "#A87618", "#FFF2D2", .9),
         wins=[(x, 4.05, .72, 1.10, dict(frame=CR, sill="#D68C58", shutters="#5E8C76")) for x in (-1.25, 1.25)], chim=(-1.2, 1.9, 5.6))
building("Galerie", X0, 7.05, 90, 5.5, 3.0, 3.0, 2.9, SG, "#587546", "#F0D2B4", roof="#4E5A66", sign="GALERIE D'ART", front=shopfront(5.5, "#587546", "#F3F0DF", 0),
         wins=[(x, 4.35, .74, 1.16, dict(frame=CR, sill="#D68C58", flowers=x != 0)) for x in (-1.75, 0, 1.75)])
building("Pharmacie", X0, 11.65, 90, 3.7, 3.0, 2.90, 2.6, "#5FA88C", "#3C7A64", "#F1E6D2", roof="#A8502F", sign="PHARMACIE", front=shopfront(3.7, "#3C7A64", "#F2F7F0", -.7, dcol="#D9E8DE"), wins=row((-1.1, 0, 1.1), 4.15, .70, 1.10, "#D68C58", flowers=(1,)))
building("Musique", X0, 15.50, 90, 4.0, 3.0, 2.95, 2.9, "#3F4C7A", "#2B355A", "#FFFFFF", "Brick", roof="#4E5A66", sign="MUSIQUE", sign_col="#FFD36B", front=shopfront(4.0, "#2B355A", "#E9ECF6", .9, open_=True), wins=row((-1.2, 0, 1.2), 4.35, .72, 1.14, "#CDBBA2"), chim=(1.0, 1.9, 5.8))
# side street: far wall facing +Z, metro facing +X
building("Bistro", (X0 + XA) / 2, ZA, 0, 4.0, 2.6, 2.75, 2.3, "#E57E5B", "#C45E3E", "#F0AC84", roof="#A8502F", rtype="g", rh=1.35, sign="BISTRO", front=shopfront(4.0, "#C45E3E", "#FBE6CC", .32, open_=True),
         wins=row((-1.1, 0, 1.1), 3.85, .74, 1.10, "#D68C58", "#5A4438", (0, 2)))
building("Laverie", (XW + X0) / 2, ZA, 0, 4.0, 2.6, 2.85, 2.5, "#6FA9C4", "#46809C", "#F0E4D0", roof="#4E5A66", sign="LAVERIE", front=shopfront(4.0, "#46809C", "#F2F8FA", -.8), wins=row((-1.1, 0, 1.1), 4.05, .70, 1.08, "#D68C58"))
building("Metro", XW, (ZA + ZW) / 2, 90, 3.5, 3.0, 3.10, 2.3, "#B9B0A0", "#8A8070", "#E6D8C2", roof="#4E5A66", sign="METRO", sign_col="#FFE08A", front=gateway(2.3, 2.45, "#6E6558"), wins=row((-.95, .95), 4.25, .70, 1.00, "#CDBBA2"))
# north row behind the cart, facing +Z
PE, MI, HO = "#F0A07A", "#7DBBA3", "#F3C76B"
alley = []
for k, yy in enumerate((1.2, 3.1, 5.0, 6.9, 8.6)):  # windows on the wall that lines the side street
    for z, fl in ((1.55, False), (3.75, k % 2 == 1)):
        W_ = window(0, z, .66, 1.05, "#6A5044", "#D68C58", flowers=fl)
        for o in W_: xform(o.data, (0, 0, 0), (0, 0, -90)); xform(o.data, (-1.05, yy, 0))
        alley += W_
building("Coiffeur", XA + 1.05, ZN, 0, 2.1, ZN - ZA, 2.80, 2.75, "#D98CA0", "#A85C72", "#F3DCD6", roof="#4E5A66", rtype="g", rh=1.15, sign="COIFFEUR", front=shopfront(2.1, "#A85C72", "#FFF1F2", .40, dw=.76, dcol="#F2E3CE"), wins=row((-.48, .48), 4.05, .58, 1.10, "#D68C58", "#6A5044", (1,)), extra=alley)
building("Peach", -.35, ZN, 0, 2.1, 3.0, 2.65, 2.7, PE, "#D07C58", shade(PE, .10), roof="#A8502F", rtype="g", rh=1.2, front=window(-.1, 1.42, 1.15, 1.10, "#6A5044", "#D68C58") + awning(-.1, 1.55, 2.30, "#5FAE95", "#FBF2E4", .48, .22, 7),
         wins=[(x, 3.90, .58, 1.12, dict(frame="#6A5044", sill="#D68C58", flowers=True)) for x in (-.48, .48)])
building("MintCafe", 1.70, ZN, 0, 2.0, 3.0, 2.60, 3.0, MI, "#5A977F", shade(MI, .08), roof="#4E5A66", sign="CAFE", front=shopfront(2.0, "#5A977F", "#F0F6EC", .36, dw=.78, dcol="#A85A30"),
         wins=[(x, 3.95, .56, 1.14, dict(frame="#6A5044", sill="#D68C58", flowers=True)) for x in (-.47, .47)], chim=(.5, 2.0, 6.0))
building("Hotel", 3.65, ZN, 0, 1.9, 3.0, 2.75, 2.5, HO, "#D29A3C", shade(HO, .10), roof="#A8502F", rtype="g", rh=1.25, sign="HOTEL", sign_col="#FFE9B8", front=door(-.30, .86, 2.02, "#7A3E1E", "#FBEBD0") + window(.52, 1.35, .40, 1.05, "#6A5044", "#D68C58"),
         wins=[(x, 3.95, .54, 1.12, dict(frame="#6A5044", sill="#D68C58", flowers=True)) for x in (-.44, .44)])
building("Cinema", 6.55, ZN, 0, 3.9, 3.0, 3.15, 2.9, "#8E3B46", "#C99A3C", "#F0D9B8", roof="#A8502F", sign="CINEMA", sign_col="#FFE08A",
         front=gateway(1.9, 2.25, "#C99A3C") + window(-1.42, 1.45, .62, 1.30, "#C99A3C", "#C99A3C") + window(1.42, 1.45, .62, 1.30, "#C99A3C", "#C99A3C") + awning(0, 3.4, 2.62, "#C99A3C", "#FFF6E6", .70, .16, 9), wins=row((-1.2, 0, 1.2), 4.55, .72, 1.12, "#D68C58"))
# east side, facing -X (local +x = south)
building("CafePlace", X1, .525, -90, 5.75, 3.2, 2.85, 2.8, "#4C8052", "#2F5B37", "#FFFFFF", "Brick", roof="#4E5A66", sign="CAFE DE LA PLACE", front=shopfront(5.75, "#2F5B37", "#EFE8D2", .80, open_=True) + awning(-1.30, 2.7, 2.44, "#D9432F", "#FFF6E6", .70, .30, 9) + awning(2.05, 1.30, 2.44, "#D9432F", "#FFF6E6", .70, .30, 5),
         wins=[(x, 4.15, .74, 1.16, dict(frame=CR, sill="#CDBBA2")) for x in (-1.95, -.65, .65, 1.95)], chim=(-1.6, 2.0, 5.9))
building("BistroJardin", X1, 6.40, -90, 6.0, 3.2, 2.95, 2.4, "#A8404A", "#7A2832", "#F2E3CE", roof="#A8502F", sign="BISTRO LE JARDIN", front=shopfront(6.0, "#7A2832", "#F6E6D2", 0),
         wins=[(x, 4.05, .72, 1.08, dict(frame="#6A5044", sill="#D68C58", flowers=x in (-.75, .75))) for x in (-2.2, -.75, .75, 2.2)])
building("Gymnase", X1, 11.45, -90, 4.1, 4.5, 3.0, 2.5, "#D9773A", "#A8541F", "#FFFFFF", "Brick", roof="#4E5A66", sign="GYMNASE", front=shopfront(4.1, "#A8541F", "#FFF0E0", -.8, open_=True), wins=row((-1.25, 0, 1.25), 4.2, .72, 1.12, "#CDBBA2"))
building("Tram", XE, (ZE + ZS) / 2, -90, 4.0, 3.0, 3.10, 2.2, "#A9B3A6", "#6F7D6C", "#E9DCC6", roof="#A8502F", sign="TRAM", sign_col="#FFE08A", front=gateway(2.6, 2.45, "#566252"), wins=row((-1.1, 1.1), 4.2, .72, 1.0, "#CDBBA2"))
# south row, facing -Z: kept low so the afternoon sun reaches the cart (local +x = west)
for nm, cx, w, sh_, tr, up, um, rf, sg, aw, dx in (
    ("Epicerie", -5.95, 3.1, "#6E9A4E", "#4A7032", "#F4E8D0", "Clay", "#A8502F", "EPICERIE", "#7FAE5C", .60),
    ("Patisserie", -3.05, 2.7, "#E9826E", "#C05A48", "#F6E6D0", "Clay", "#4E5A66", "PATISSERIE", "#F28C78", -.50),
    ("Librairie", -.35, 2.7, "#4F7F5C", "#345A40", "#FFFFFF", "Brick", "#A8502F", "LIBRAIRIE", "#4C8A62", .50),
    ("Fleuriste", 2.30, 2.6, "#8A74AC", "#624F80", "#F3E2CC", "Clay", "#4E5A66", "FLEURISTE", "#9C86BE", -.45),
    ("Theatre", 6.05, 4.9, "#A33E52", "#6E2636", "#F2E3CE", "Clay", "#A8502F", "THEATRE", "#C24A60", 0),
    ("Tailleur", 10.75, 4.5, "#4A7C94", "#30586C", "#FFFFFF", "Brick", "#4E5A66", "TAILLEUR", "#5C94AE", -.9)):
    building(nm, cx, ZS, 180, w, 3.0, 2.80, 1.55, sh_, tr, up, um, roof=rf, rtype="g" if nm != "Librairie" else "x", rh=.95, sign=sg, front=shopfront(w, tr, "#F6EFE0", dx, dw=.78) + awning(0, w - .5, 2.34, aw, "#FFF6E6", .52, .22, 8),
             wins=[(x, 3.62, .60, .86, dict(frame=CR, sill="#D68C58", flowers=nm != "Librairie")) for x in (-.62, .62)])
# drainpipes and hanging signs
Q = []
for x in (.70, 2.70, 4.60, -1.40):
    Q.append(cyl(.038, .038, 5.2, (x, -(ZN + .23), 2.6), "#7E868C", 8, mat="Gloss"))
    for z in (.5, 2.05, 3.4, 4.8): Q.append(cyl(.050, .050, .05, (x, -(ZN + .23), z), "#666E74", 8, mat="Gloss", closed=True)); Q.append(box((.03, .22, .03), (x, -(ZN + .11), z), "#666E74"))
def hanging(x, z, y, col, kind):
    yy = -z; R = [tube([(x, yy, y + .34), (x, yy - .56, y + .34)], .014, 5, IRON, side=(1, 0, 0)), tube([(x, yy, y + .12), (x, yy - .30, y + .33)], .010, 4, IRON, side=(1, 0, 0))]
    for q in (.16, .46): R.append(tube([(x, yy - q, y + .34), (x, yy - q, y + .20)], .006, 4, IRON, side=(1, 0, 0)))
    c = (x, yy - .31, y)
    R.append(lathe([(0, -.030), (.205, -.030), (.215, -.022), (.215, .022), (.205, .030), (0, .030)], 20, c, col, rot=(0, 90, 0)))
    for s in (-1, 1):
        R.append(lathe([(.175, .0350), (0, .0350)], 20, c, "#FFF3DA", rot=(0, 90 * s, 0)))
        o = []
        if kind == "cup":
            o = [extrude([(-.07, .03), (-.055, -.075), (.055, -.075), (.07, .03)], .016, (0, 0, 0), "#8A4A2A"), torus(.032, .009, 10, 5, (.085, 0, -.015), "#8A4A2A", rot=(90, 0, 0)), box((.17, .016, .014), (0, 0, -.092), "#8A4A2A")]
            o += [tube([(k * .035, 0, .05), (k * .035 + .012, 0, .075), (k * .035 - .010, 0, .10), (k * .035 + .006, 0, .125)], .006, 4, "#8A4A2A", side=(0, 1, 0)) for k in (-1, 0, 1)]
        else:
            o = [blob([("c", (-.085, 0, 0), (.085, 0, 0), .048)], "#E09A48", 90, voxel=.012, smooth=1), move(sausage_part(.25, .026, "#B8402A", "Clay", 8, 0), (0, -.034, .008))]
        for a in o: xform(a.data, (0, 0, 0), (0, 0, 90 * s)); xform(a.data, (c[0] + s * .040, c[1], c[2])); R.append(a)
    return R
Q += hanging(-1.28, ZN, 2.55, "#C87A48", "dog") + hanging(2.52, ZN, 2.95, "#E07848", "cup")
join("StreetFittings", Q)

# --- ground: rolled-edge paving, one mesh per surface, no hidden faces ----------------------------
def paving(name, regions):
    V, Fc, C, S = [], [], [], []
    def stone(x0, x1, z0, z1, y, col, roll, drop):
        i = len(V)
        for a, b in ((x0, z0), (x1, z0), (x1, z1), (x0, z1)):
            sx, sz = (1 if a == x0 else -1), (1 if b == z0 else -1); V.append((a + sx * roll, -(b + sz * roll), y))
        for a, b in ((x0, z0), (x1, z0), (x1, z1), (x0, z1)): V.append((a, -b, y - drop))
        Fc.append((i + 3, i + 2, i + 1, i)); C.append(col)
        for k in range(4): q = (k + 1) % 4; Fc.append((i + k, i + q, i + 4 + q, i + 4 + k)); C.append(shade(col, -.12))
    for (x0, x1, z0, z1, y, w, d, gap, roll, drop, pal, grout) in regions:
        nz = max(1, round((z1 - z0) / d)); dz = (z1 - z0) / nz; nx = max(1, round((x1 - x0) / w)); dx = (x1 - x0) / nx
        for r in range(nz):
            edges = [x0 + dx * k for k in range(nx + 1)] if r % 2 == 0 else [x0] + [x0 + dx * (k + .5) for k in range(nx)] + [x1]
            edges = [e if e in (x0, x1) else e + rnd.uniform(-.05, .05) * dx for e in edges]
            for a, b in zip(edges, edges[1:]):
                if b - a > .08: stone(a + gap / 2, b - gap / 2, z0 + r * dz + gap / 2, z0 + (r + 1) * dz - gap / 2, y - rnd.uniform(0, .004), shade(rnd.choice(pal), rnd.uniform(-.05, .05)), roll, drop)
        i = len(V); g = y - drop + .003
        V.extend([(x0, -z0, g), (x1, -z0, g), (x1, -z1, g), (x0, -z1, g)]); Fc.append((i + 3, i + 2, i + 1, i)); C.append(grout)
    me = from_pydata(V, Fc)
    if me.polygons[0].normal.z < 0: me.flip_normals()
    return join(name, [finish(me, "#FFFFFF", "Clay", None, face_cols=C)], weighted=True)
SW = ["#C6B39A", "#BCA98F", "#CDBCA4", "#C1AE96"]; CO = ["#9C948B", "#8D857D", "#A79F95", "#857C74", "#958A7E"]
sw = lambda x0, x1, z0, z1: (x0, x1, z0, z1, 0.0, .74, .58, .014, .016, .022, SW, "#8F7E6B")
paving("Sidewalk", [sw(XA, X1, ZN, SZ0 - .14), sw(X0, XA, ZA, SZ0 - .14), sw(XW, X0, ZA, ZW), sw(X0, SX0 - .14, SZ0 - .14, SZ1 + .14), sw(SX1 + .14, X1, SZ0 - .14, SZ1 + .14), sw(X0, X1, SZ1 + .14, ZS), sw(X1, XE, ZE, ZS)])
paving("Cobbles", [(SX0, SX1, SZ0, SZ1, SY, .37, .255, .016, .020, .030, CO, "#5F574F")])
cb = []
kerb = lambda x0, x1, z0, z1, n, ax: [box(((x1 - x0) / (n if ax == 0 else 1) - .010 * (ax == 0), (z1 - z0) / (n if ax else 1) - .010 * (ax == 1), .15), ((x0 + (x1 - x0) * (k + .5) / n) if ax == 0 else (x0 + x1) / 2, -((z0 + (z1 - z0) * (k + .5) / n) if ax else (z0 + z1) / 2), -.063), ["#B5A58F", "#AC9C86"][k % 2], bevel=.016, skip="z") for k in range(n)]
cb += kerb(SX0 - .14, SX1 + .14, SZ0 - .14, SZ0, 16, 0) + kerb(SX0 - .14, SX1 + .14, SZ1, SZ1 + .14, 16, 0) + kerb(SX0 - .14, SX0, SZ0, SZ1, 13, 1) + kerb(SX1, SX1 + .14, SZ0, SZ1, 13, 1)
join("Kerbs", cb, weighted=True)
def floor(n, x0, x1, z0, z1, top):
    c = slab(x0, x1, -z1, -z0, top - .5, top, "#FFFFFF"); c.name = "Floor_" + n + "-convcolonly"
floor("street", SX0, SX1, SZ0, SZ1, SY); floor("n", XW - 1, X1 + 1, ZA - 1, SZ0, 0); floor("w", X0 - 1, SX0, SZ0, SZ1, 0); floor("e", SX1, X1 + 1, SZ0, SZ1, 0); floor("s", X0 - 1, XE + 1, SZ1, ZS + 1, 0)

# --- dressing ----------------------------------------------------------------------------
def solid(x, z, r, h):
    c = lathe([(0, 0), (r, 0), (r, h), (0, h)], 8, (0, 0, 0), "#FFFFFF"); c.location = (x, -z, 0); c.name = f"Col_{len(bpy.data.objects)}-convcolonly"
def block(x, z, y, w, d, h, r=0):
    c = box((w, d, h), (0, 0, h / 2), "#FFFFFF"); c.location = (x, -z, y); c.rotation_euler = (0, 0, math.radians(r)); c.name = f"Col_{len(bpy.data.objects)}-convcolonly"
for x, z, r in ((-6.05, 4.9, 20), (7.15, 4.6, 160), (-3.4, 13.5, 75), (4.6, 13.5, 210), (-5.9, -4.6, 300)):
    place([trunk], x, z, rot=r); place([canopy], x, z, rot=r); solid(x, z, .20, 2.6)
for x, z, s in ((-7.18, .55, 1.0), (-7.18, 3.70, 1.0), (-7.18, -4.15, .95), (-3.18, -2.02, .9), (4.35, -2.02, .95), (8.18, -2.02, 1.0), (8.18, 3.35, .95), (8.18, 9.45, 1.0), (-7.18, 9.85, 1.0), (-7.15, 17.15, 1.0), (-1.72, 17.2, .85), (3.62, 17.2, .9), (12.65, 17.15, 1.0), (-3.85, -11.65, .95), (-7.6, -11.7, .9)):
    place([pot, bush], x, z, rot=rnd.uniform(0, 360), s=s); solid(x, z, .24 * s, 1.0)
for x, z in ((-5.35, 2.85), (6.55, 2.85), (-5.35, 12.95), (6.55, 12.95), (.60, 13.2), (-3.95, -6.2), (-7.95, -8.95), (9.2, 13.95)):
    place([lamp], x, z); solid(x, z, .15, 3.0)
for x, z, r, y in ((7.55, -.60, 90, 0), (7.55, 6.25, 90, 0), (7.55, 8.35, 90, 0), (-6.55, 7.1, 90, 0), (-2.9, 16.4, 0, 0), (2.2, 16.4, 0, 0), (-6.60, -11.35, 0, 0)):
    place([table], x, z, y, rot=r); block(x, z, y, 1.62, .66, .80, r)
for x, z, y in ((2.95, 1.90, 0), (-2.95, 1.95, 0), (3.50, 5.20, SY), (-3.50, 5.20, SY), (-4.10, 8.20, SY), (5.00, 9.20, SY), (-3.70, 11.20, SY)):
    place([hightable], x, z, y, rot=rnd.uniform(0, 360)); solid(x, z, .34, 1.07)
for x, z, r in ((-6.75, 11.0, 90), (-6.75, 12.75, 90), (7.85, 12.6, -90), (.60, 14.3, 180), (-6.95, -7.2, 90)):
    place([bench], x, z, rot=r); block(x, z, 0, 1.5, .55, .85, r)
place([fountain], .60, 8.7, SY); solid(.60, 8.7, 1.38, 1.0)
place([aframe], -1.62, 1.02, rot=-14); block(-1.62, 1.02, 0, .52, .36, .85, -14)
for o in INSTANCES: bpy.data.objects.remove(o)
# clouds (moved by code)
for k, (x, z, y, s) in enumerate(((-9, -26, 13, 1.5), (3, -30, 15.5, 1.8), (13, -25, 13.5, 1.4), (-14, -18, 11.5, 1.2), (-8, 30, 13, 1.6), (9, 28, 14, 1.4))):
    if k < 2:
        r2 = random.Random(k); cl = blob([("s", (0, 0, 0), (1.5, .9, .85)), ("s", (-1.35, .1, -.22), (1.05, .7, .58)), ("s", (1.35, -.1, -.20), (1.1, .75, .60)), ("s", (.55 - k, .1, .50), (.85, .7, .62)), ("s", (2.2 - 4.4 * k, 0, -.38), (.65, .5, .36))], "#FFFFFF", 260, voxel=.12, smooth=3, mat="Clay")
        tint_vertical(cl, -.9, .5, .16); tmpl = [tmpl0, cl] if k else None
        if not k: tmpl0 = cl
        ob = cl
    else:
        ob = bpy.data.objects.new("c", (tmpl0 if k % 2 else cl_b).data); bpy.context.collection.objects.link(ob)
    if k == 1: cl_b = cl
    ob.name = f"Cloud_{k}"; ob.location = (x, -z, y); ob.scale = (s, s, s)
bake_ao(dist=.45, strength=.42, rays=9)
save("town")
