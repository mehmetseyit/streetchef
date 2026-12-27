"""Accessories modelled on the first mannequin (hats, glasses, bags, badges, shoes) and the food.
wardrobe.py re-fits them to the new bodies: hats to the skull, things on the chest around the trunk, shoes to the feet."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from kit import *

SLOTS = "LITERAL SKIN HAIR TOP OUTER BOTTOM SHOES ACCENT HAT METAL BAG LIPS SLEEVE LEGWEAR BELT GLOVES EYE".split()
SLOT = {n: i for i, n in enumerate(SLOTS)}
HIP, KNEE, SHOULDER, ELBOW, HEAD = 0.74, 0.40, 1.185, 0.945, 1.29   # joint heights of the mannequin
HX, SX, HZ, HS = 0.080, 0.183, 1.475, 1.13                          # joint offsets, head centre, head size
WHITE, INK = "#F7F4EC", "#17130F"
CHEST, BELLY, BACK, HIP_L, HIP_R, NECK = 1, 2, 3, 4, 5, 6
def P(slot, k=0.0):
    """Paint: a slot colour made lighter (k > 0) or darker (k < 0), smuggled through the kit as a hex code."""
    return "#%02X%02X01" % (0x10 + SLOT[slot], max(0, min(255, round(128 + k * 100))))

def weigh(ob, fn):
    for v in ob.data.vertices:
        for b, w in fn(v.co).items():
            if w > 0.001:
                g = ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)
                g.add([v.index], w, "REPLACE")
    return ob
def smooth(z, lo, hi): t = min(1, max(0, (z - lo) / (hi - lo))); return t * t * (3 - 2 * t)
def blend(z, lo, hi, below, above): t = smooth(z, lo, hi); return {below: 1 - t, above: t}
rigid = lambda b: (lambda co: {b: 1.0})
torso_w = lambda co: blend(co.z, 0.78, 0.98, "hips", "spine")
arm_w = lambda S: (lambda co: blend(co.z, ELBOW - .045, ELBOW + .045, "fore_" + S, "arm_" + S))
leg_w = lambda S: (lambda co: blend(co.z, KNEE - .05, KNEE + .05, "shin_" + S, "leg_" + S))
def drape_w(co):
    """Skirts and coat tails follow both legs, the front most of all, so knees do not poke through and laps stay covered."""
    if co.z > .80: return torso_w(co)
    lap = 1 - smooth(co.y, -.06, .06)
    f = (.68 + .29 * lap) * (1 - smooth(co.z, .45 + .11 * lap, .74 + .03 * lap)); l = smooth(co.x, -.12, .12)
    return {"hips": 1 - f, "leg_L": f * l, "leg_R": f * (1 - l)}
spine, head, hips = rigid("spine"), rigid("head"), rigid("hips")
SIDES = ((-1, "R"), (1, "L"))

PARTS = {}
def part(name, obs, anchor=0):
    PARTS[name] = join(name, [o for o in obs if o]); return PARTS[name]

BODY = [(.665, .040, .036), (.690, .092, .066), (.735, .136, .097), (.775, .148, .109), (.815, .145, .108), (.848, .144, .108), (.90, .143, .108), (.95, .149, .112), (1.00, .156, .116),
        (1.05, .163, .116), (1.10, .168, .114), (1.17, .163, .102), (1.215, .125, .084), (1.24, .076, .066), (1.262, .055, .055), (1.335, .053, .053)]
def at(z):
    for a, b in zip(BODY, BODY[1:]):
        if a[0] <= z <= b[0]: t = (z - a[0]) / (b[0] - a[0]); return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
    return BODY[-1][1:] if z > 1 else BODY[0][1:]
def front(z, out=0.0): return -(at(z)[1] + out)
def plate(poly, z, col, out=.004, depth=.010, x=0.0, bevel=.002, rot=-3, w=spine, back=False):
    y = -front(z, out) if back else front(z, out)
    return weigh(extrude(poly, depth, (x, y, z), col, rot=(rot if not back else -rot, 0, 0), bevel=bevel), w)
def rect(w, h): return [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]
def button(x, z, col, out=.006, r=.0085, mat="Clay"): return weigh(cyl(r, r * .9, .007, (x, front(z, out) + (abs(x) * .25), z), col, 8, rot=(90, 0, 0)), torso_w)
def shirt_collar(slot="TOP"):
    c = [weigh(loft([((0, .002, 1.232), .080, .072, None, 160), ((0, .004, 1.275), .066, .064, None, 158)], 12, P(slot, .08), solid=.008, centre=180), spine)]
    for s in (-1, 1): c.append(weigh(extrude([(0, 0), (s * .050, .012), (s * .046, .046), (s * .004, .040)][::s], .010, (s * .006, -.083, 1.212), P(slot, .08), rot=(-28, 0, 0), bevel=.002), spine))
    return c

def lapels(col, w=1.0, z=1.055, h=1.0, x=.038):
    return [weigh(extrude([(0, 0), (.034 * w, .055 * h), (.030 * w, .150 * h), (-.004, .160 * h)] if s > 0 else [(0, 0), (.004, .160 * h), (-.030 * w, .150 * h), (-.034 * w, .055 * h)], .012, (s * x, -.130, z), col, rot=(-7, 0, 0), bevel=.003), spine) for s in (-1, 1)]

def fronts():
    bib = [weigh(loft([((0, 0, z), at(z)[0] + .009, at(z)[1] + .009, P("BOTTOM"), arc) for z, arc in ((.835, 44), (.90, 42), (.97, 37), (1.04, 32), (1.095, 29), (1.110, 28.5))], 8, P("BOTTOM"), solid=.008), torso_w),
           weigh(loft([((0, 0, z), at(z)[0] + .015, at(z)[1] + .015, P("BOTTOM", -.12), 16) for z in (.99, 1.02, 1.055)], 4, P("BOTTOM", -.12), solid=.006), torso_w)]
    bib += [weigh(tube([(s * .060, front(1.08, .008), 1.085), (s * .078, front(1.17, .006), 1.17), (s * .086, 0, 1.232), (s * .070, -front(1.12, .006), 1.12), (s * .040, -front(.86, .008), .86)], .0105, 5, P("BOTTOM", -.08), ends=False), torso_w) for s in (-1, 1)]
    part("over_bib", bib + [weigh(cyl(.010, .010, .008, (s * .060, front(1.08, .016), 1.075), P("METAL"), 8, rot=(90, 0, 0)), spine) for s in (-1, 1)])
    n = [weigh(xform_back(text(t, .150, (0, 0, 0), P("ACCENT"), res=2)), spine) for t in ("10",)]
    part("over_number", n)

def xform_back(ob):
    """Bend flat lettering onto the back."""
    xform(ob.data, rot=(0, 0, 180))
    for v in ob.data.vertices: v.co = Vector((v.co.x, .1235 - (v.co.x / .165) ** 2 * .042, v.co.z + 1.055))
    ob.data.update(); fix_normals(ob.data)
    if sum(p.normal.y for p in ob.data.polygons) < 0: ob.data.flip_normals()
    return ob

def lapels(col, w=1.0, z=1.055, h=1.0, x=.038):
    return [weigh(extrude([(0, 0), (.034 * w, .055 * h), (.030 * w, .150 * h), (-.004, .160 * h)] if s > 0 else [(0, 0), (.004, .160 * h), (-.030 * w, .150 * h), (-.034 * w, .055 * h)], .012, (s * x, -.130, z), col, rot=(-7, 0, 0), bevel=.003), spine) for s in (-1, 1)]
def shoes():
    def sole(x, S, col, h=.024, grow=0.0, lift=0.0):
        o = [(x + math.sin(a) * ((.052 if math.cos(a) > -.2 else .046) + grow), -.034 - math.cos(a) * ((.122 if math.cos(a) > 0 else .110) + grow)) for a in [math.tau * k / 12 for k in range(12)]]
        so = extrude(o, h, (0, 0, 0), col)
        so.data.transform(Matrix.Rotation(math.radians(90), 4, 'X')); so.data.transform(Matrix.Scale(-1, 4, (0, 1, 0))); so.data.flip_normals()
        z0 = min(v.co.z for v in so.data.vertices); xform(so.data, (0, 0, -z0 + lift)); fix_normals(so.data)
        return weigh(so, rigid("shin_" + S))
    sh = P("SHOES"); K = {n: [] for n in ("sneaker", "hitop", "boot", "loafer", "heel", "sandal")}
    for s, S in SIDES:
        x = s * HX; w = rigid("shin_" + S)
        low = [("s", (x, -.075, .044), (.049, .078, .038)), ("s", (x, .018, .056), (.044, .055, .050)), ("c", (x, .012, .06), (x, .016, .110), .040, .038)]
        laces = lambda: [weigh(tube([(x - .022, -.052 + k * .022, .083 + k * .011), (x + .022, -.052 + k * .022, .083 + k * .011)], .0045, 4, WHITE), w) for k in range(3)]
        K["sneaker"] += [weigh(blob(low, sh, 120, voxel=.011, smooth=3), w), sole(x, S, WHITE, .026, .002), *laces()]
        K["hitop"] += [weigh(blob(low + [("c", (x, .014, .10), (x, .016, .165), .045, .046)], sh, 150, voxel=.011, smooth=3), w), sole(x, S, WHITE, .028, .002), *laces(), weigh(cyl(.013, .013, .006, (x + s * .046, .012, .125), WHITE, 8, rot=(0, 90, 0)), w)]
        K["boot"] += [weigh(blob([("s", (x, -.075, .050), (.053, .080, .044)), ("s", (x, .018, .060), (.048, .058, .054)), ("c", (x, .012, .08), (x, .014, .235), .050, .056)], sh, 160, voxel=.012, smooth=3), w), sole(x, S, P("SHOES", -.45), .034, .005)]
        K["loafer"] += [weigh(blob([("s", (x, -.078, .036), (.045, .080, .032)), ("s", (x, .018, .046), (.041, .052, .042)), ("c", (x, .014, .05), (x, .018, .085), .038, .036)], sh, 110, voxel=.011, smooth=3), w), sole(x, S, P("SHOES", -.40), .018)]
        K["heel"] += [weigh(blob([("s", (x, -.082, .036), (.040, .066, .026)), ("c", (x, -.050, .046), (x, .030, .080), .032, .034)], sh, 100, voxel=.010, smooth=2), w), weigh(cyl(.013, .020, .062, (x, .052, .031), P("SHOES", -.2), 7), w), weigh(tube([(x - .036, .030, .118), (x, -.012, .108), (x + .036, .030, .118)], .005, 4, sh), w)]
        K["sandal"] += [weigh(blob([("s", (x, -.075, .040), (.042, .072, .022)), ("c", (x, .012, .05), (x, .016, .095), .036, .036)], P("SKIN"), 100, voxel=.010, smooth=2), w), sole(x, S, P("SHOES", -.25), .020), weigh(tube([(x - .046, -.080, .030), (x - .028, -.078, .066), (x + .028, -.078, .066), (x + .046, -.080, .030)], .009, 5, sh), w), weigh(tube([(x - .044, -.020, .032), (x - .034, -.016, .078), (x + .034, -.016, .078), (x + .044, -.020, .032)], .008, 5, sh), w)]
    for n, o in K.items(): part("shoes_" + n, o)

# === gear ==============================================================================
def hats():
    c, d, w = P("HAT"), P("HAT", -.18), head; at0 = (0, .008, HZ)
    dome = lambda r0, top, z0=.072, col=c, n=16: [(r0, z0), (r0 * 1.01, z0 + .045), (r0 * .93, z0 + (top - z0) * .62), (r0 * .62, z0 + (top - z0) * .90), (0, top)]
    H = {}
    H["chef"] = [lathe([(.166, .088), (.170, .092), (.172, .150), (.168, .156)], 16, at0, c, cols=[d, c, c]), blob([("s", (0, .008, HZ + .215), (.185, .185, .072))] + [("s", (math.sin(a) * .125, .008 - math.cos(a) * .125, HZ + .215), (.075, .075, .066)) for a in [math.tau * k / 7 for k in range(7)]] + [("s", (0, .008, HZ + .165), (.150, .150, .035))], c, 320, voxel=.013, smooth=3)]
    H["straw"] = [lathe([(.150, .078), (.285, .066), (.292, .074), (.285, .082), (.168, .098), (.166, .135), (.158, .190), (.120, .212), (0, .216)], 18, (0, .010, HZ), c, rot=(4, 0, 0), cols=[d, c, c, c, P("ACCENT"), c, c, c])]
    H["sunhat"] = [lathe([(.150, .078), (.345, .036), (.352, .044), (.345, .052), (.170, .098), (.168, .130), (.150, .195), (.100, .218), (0, .222)], 20, (0, .010, HZ), c, rot=(5, 0, 0), cols=[d, c, c, c, P("ACCENT"), c, c, c])]
    H["fedora"] = [lathe([(.150, .080), (.235, .076), (.240, .084), (.235, .092), (.170, .098), (.168, .128), (.150, .215), (.110, .228), (0, .205)], 18, (0, .010, HZ), c, rot=(3, 0, 0), scale=(.96, 1.06, 1), cols=[d, c, c, c, P("ACCENT"), c, c, c])]
    def cowboy():
        o = lathe([(.150, .080), (.270, .080), (.280, .088), (.270, .096), (.170, .098), (.166, .128), (.140, .235), (.090, .250), (0, .222)], 20, (0, 0, 0), c, cols=[d, c, c, c, P("ACCENT"), c, c, c])
        for v in o.data.vertices:
            if math.hypot(v.co.x, v.co.y) > .20: v.co.z += (abs(v.co.x) / .28) ** 2 * .075; v.co.x *= .90
        xform(o.data, (0, .010, HZ)); return [o]
    H["cowboy"] = cowboy()
    def peak(rot=0, col=c, y=-.158, wid=.105, z=.088):
        o = blob([("s", (0, y - .035, HZ + z), (wid, .085, .012), (12, 0, 0))], col, 90, voxel=.0085, smooth=2, cut=[("s", (0, .012, HZ + z), (.165, .162, .10))])
        if rot: xform(o.data, rot=(0, 0, rot))
        return o
    capd = lambda: lathe(dome(.176, .212, .070), 16, at0, c)
    H["cap"] = [capd(), peak(), ball(.012, (0, .008, HZ + .212), d, segs=8, rings=4), extrude(arc(.026, 10), .008, (0, -.166, HZ + .135), P("ACCENT"), rot=(-20, 0, 0))]
    H["capback"] = [capd(), peak(180), ball(.012, (0, .008, HZ + .212), d, segs=8, rings=4)]
    H["beanie"] = [lathe([(.176, .040), (.184, .046), (.184, .095), (.176, .102), (.172, .150), (.120, .215), (.050, .238), (0, .240)], 16, at0, c, cols=[d, d, d, c, c, c, c])]
    H["pompom"] = [lathe([(.176, .040), (.184, .046), (.184, .095), (.176, .102), (.172, .150), (.120, .215), (.050, .238), (0, .240)], 16, at0, c, cols=[d, d, d, c, P("ACCENT"), c, c]), blob([("s", (0, .008, HZ + .262), .046)] + [("s", (math.sin(a) * .03, .008 + math.cos(a) * .03, HZ + .262 + math.sin(a * 2) * .02), .026) for a in range(6)], P("ACCENT"), 90, voxel=.010, smooth=1)]
    H["hardhat"] = [lathe([(.178, .068), (.205, .064), (.208, .072), (.186, .082), (.184, .120), (.160, .190), (.095, .226), (0, .234)], 18, at0, c), box((.040, .300, .026), (0, .008, HZ + .218), c, bevel=.012), peak(0, c, wid=.115, z=.074)]
    H["police"] = [lathe([(.172, .072), (.176, .078), (.176, .118), (.212, .158), (.205, .180), (.120, .196), (0, .198)], 18, at0, c, rot=(6, 0, 0), cols=[INK, INK, c, c, c, c]), peak(0, INK), extrude([(-.022, .02), (0, .028), (.022, .02), (.018, -.012), (0, -.028), (-.018, -.012)], .010, (0, -.186, HZ + .142), P("METAL"), rot=(22, 0, 0), bevel=.002)]
    H["beret"] = [blob([("s", (.030, .010, HZ + .140), (.195, .185, .055), (0, -14, 0)), ("s", (0, .008, HZ + .100), (.168, .168, .040))], c, 220, voxel=.012, smooth=3), cyl(.008, .006, .022, (.040, .010, HZ + .200), d, 6)]
    H["bucket"] = [lathe([(.176, .078), (.232, .034), (.238, .042), (.180, .088), (.170, .170), (.158, .186), (0, .190)], 16, at0, c, cols=[d, c, c, c, c, c])]
    H["party"] = [lathe([(.080, .150), (.076, .152), (.004, .345), (0, .345)], 12, at0, c, cols=[c, c, c]), ball(.022, (0, .008, HZ + .350), P("ACCENT"), segs=8, rings=5)] + [lathe([(.0800 - k * .021, .158 + k * .055), (.0745 - k * .021, .172 + k * .055)], 12, (0, .008, HZ), P("ACCENT")) for k in range(3)]
    H["headband"] = [lathe([(.180, .085), (.183, .090), (.182, .112), (.177, .116)], 18, at0, c, rot=(8, 0, 0))]
    H["flowers"] = [torus(.170, .010, 18, 5, (0, .008, HZ + .118), "#4E8A3E", rot=(8, 0, 0))] + [ball(.024, (math.sin(a) * .174, .008 - math.cos(a) * .174, HZ + .124 + math.cos(a) * .020), [P("ACCENT"), P("HAT"), "#FFE08A"][k % 3], (1, 1, .8), segs=7, rings=4) for k, a in enumerate([math.tau * k / 11 for k in range(11)])]
    H["bunny"] = [tube([(math.sin(a) * .178, .008, HZ + math.cos(a) * .190) for a in [math.radians(-80 + 20 * k) for k in range(9)]], .008, 5, c)] + [o for s in (-1, 1) for o in (blob([("c", (s * .060, .010, HZ + .180), (s * .090, .020, HZ + .360), .026, .020)], c, 80, voxel=.010, smooth=1), blob([("c", (s * .060, -.008, HZ + .200), (s * .088, .002, HZ + .345), .015, .011)], P("ACCENT"), 50, voxel=.008, smooth=1))]
    H["headphones"] = [tube([(math.sin(a) * .192, .010, HZ + .006 + math.cos(a) * .205) for a in [math.radians(-88 + 22 * k) for k in range(9)]], .011, 6, c)] + [cyl(.048, .042, .040, (s * .188, .010, HZ - .010), P("ACCENT"), 12, rot=(0, 90 * s, 0), closed=True, bevel=.006) for s in (-1, 1)]
    H["veil"] = [lathe([(.150, .150), (.156, .162), (.148, .170)], 14, at0, P("METAL")), loft([((0, .060, HZ + .165), .100, .070, None, 95), ((0, .110, HZ + .060), .180, .110, None, 95), ((0, .130, HZ - .120), .210, .120, None, 90), ((0, .120, HZ - .320), .230, .130, None, 88)], 12, WHITE, solid=.004, centre=180)]
    H["headscarf"] = [blob([("s", (0, .024, HZ + .030), (.186, .178, .182)), ("s", (0, .060, HZ - .06), (.158, .125, .120)), ("c", (0, -.02, HZ - .155), (0, -.080, HZ - .170), .060, .024)], c, 380, voxel=.0115, smooth=4, cut=[("s", (0, -.165, HZ - .030), (.125, .125, .150))])]
    H["hair_bow"] = [blob([("s", (s * .040, 0, 0), (.040, .016, .028), (0, s * 14, 0)) for s in (-1, 1)] + [("s", (0, -.004, 0), .014)], c, 110, voxel=.006, smooth=1)]
    xform(H["hair_bow"][0].data, (.085, -.070, HZ + .165), (0, 28, 0))
    for n, o in H.items(): part("hat_" + n, [weigh(x, w) for x in o])

def glasses():
    fr = P("METAL")
    def pair(shape, r, lens, frame=fr, t=.0055, sy=1.0, wx=.062):
        o = []
        for s in (-1, 1):
            c = (s * wx, -.166, HZ + .024)
            pts = [(math.cos(a) * r, math.sin(a) * r * sy) for a in [math.tau * k / 14 for k in range(14)]] if shape == "round" else [(-r, -r * .62 * sy), (-r * .85, -r * .80 * sy), (r * .85, -r * .80 * sy), (r, -r * .62 * sy), (r * 1.04, r * .62 * sy), (r * .9, r * .78 * sy), (-r * .9, r * .78 * sy), (-r * 1.04, r * .62 * sy)]
            if shape == "aviator": pts = [(x * (1.0 if y > 0 else .86) * 1.12, y * (0.9 if y > 0 else 1.25)) for x, y in [(math.cos(a) * r, math.sin(a) * r * .85) for a in [math.tau * k / 14 for k in range(14)]]]
            if shape == "heart": pts = [(r * 1.05 * math.sin(a) ** 3, r * .95 * (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a)) / 15) for a in [-math.tau * k / 16 for k in range(16)]]
            ring = [(x, 0, z) for x, z in pts]
            f = tube(ring + ring[:1], t, 4, frame, side=(0, 1, 0), ends=False); xform(f.data, c, (0, 0, s * 16)); o.append(f)
            if lens:
                area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1])); g = extrude(pts if area > 0 else pts[::-1], .006, (0, 0, 0), lens); xform(g.data, c, (0, 0, s * 16)); o.append(g)
            o.append(tube([(s * (wx + r * 1.0), -.152, HZ + .030), (s * .162, -.070, HZ + .028), (s * .176, .010, HZ + .018)], .0045, 4, frame))
        o.append(tube([(-wx + r * .9, -.171, HZ + .030), (0, -.180, HZ + .036), (wx - r * .9, -.171, HZ + .030)], .0045, 4, frame))
        return [weigh(x, head) for x in o]
    part("glasses_round", pair("round", .040, None)); part("glasses_square", pair("square", .043, None, t=.007)); part("glasses_shades", pair("square", .043, "#1B1D24", INK, .006)); part("glasses_aviator", pair("aviator", .042, "#2F3A44"))
    part("glasses_heart", pair("heart", .046, P("ACCENT", -.1), P("ACCENT", .15))); part("glasses_cat", pair("square", .042, "#241C2A", P("ACCENT"), .0065, .85))

def gear():
    k, kd, kl = P("BAG"), P("BAG", -.18), P("BAG", .08); m = P("METAL"); a = P("ACCENT")
    strap = lambda grow, half=7, cx=36: [weigh(loft([((0, 0, z), at(z)[0] + grow, at(z)[1] + grow, None, half) for z in (.92, 1.00, 1.10, 1.17, 1.212)], 2, kd, solid=.010, centre=s * cx), torso_w) for s in (-1, 1)]
    pack = [weigh(o, spine) for o in (blob([("b", (0, .188, 1.02), (.235, .12, .32)), ("s", (0, .195, 1.165), (.112, .070, .05))], k, 180, voxel=.014, smooth=5), box((.18, .045, .13), (0, .262, .945), P("BAG", -.10), bevel=.018), box((.20, .02, .035), (0, .258, 1.095), kd, bevel=.006))]
    part("bag_backpack", pack, BACK); part("over_straps", strap(.010)); part("over_straps_wide", strap(.030))
    part("bag_roll", [weigh(lathe([(0, -.17), (.052, -.17), (.062, -.155), (.062, .155), (.052, .17), (0, .17)], 12, (0, .185, 1.262), a, rot=(0, 90, 0)), spine)] + [weigh(lathe([(.0655, -.011), (.0655, .011)], 12, (x, .185, 1.262), kd, rot=(0, 90, 0)), spine) for x in (-.085, .085)], BACK)
    part("bag_guitar", [weigh(o, spine) for o in (blob([("s", (0, .185, .90), (.135, .055, .130)), ("s", (0, .185, 1.05), (.105, .052, .100)), ("c", (0, .185, 1.10), (0, .185, 1.52), .040, .036), ("s", (0, .185, 1.52), (.050, .036, .055))], k, 300, voxel=.014, smooth=4), box((.12, .018, .12), (0, .236, .90), kd, bevel=.008))], BACK)
    cross = [(.115, -.095, .84), (.075, -.128, .95), (-.02, -.130, 1.08), (-.085, -.100, 1.18), (-.100, -.010, 1.236), (-.080, .085, 1.18), (.02, .130, 1.05), (.115, .095, .86)]
    part("over_crossbody", [weigh(tube(cross, .010, 4, kd, side=(0, 0, 1), ends=False), torso_w)])
    part("bag_crossbody", [weigh(o, hips) for o in (box((.052, .150, .105), (.185, -.01, .785), k, bevel=.014), box((.058, .152, .050), (.186, -.01, .815), kd, bevel=.012), box((.062, .022, .016), (.190, -.01, .792), m, bevel=.003))], HIP_L)
    def carried(obs): return [weigh(o, rigid("fore_L")) for o in obs]
    hx = SX + .010 + (SHOULDER - .70) * .10
    handle = lambda z, y, c, r=.007: tube([(hx, -y, z), (hx, -y * .9, .655), (hx, y * .9, .655), (hx, y, z)], r, 5, c)
    part("bag_briefcase", carried([box((.075, .33, .235), (hx, 0, .505), k, bevel=.018), box((.079, .334, .016), (hx, 0, .545), kd, bevel=.004), handle(.622, .055, kd, .009), box((.086, .035, .03), (hx, 0, .545), m, bevel=.004)]))
    part("bag_handbag", carried([blob([("b", (hx, 0, .485), (.080, .215, .130)), ("s", (hx, 0, .455), (.050, .118, .070))], k, 130, voxel=.012, smooth=4), box((.094, .110, .055), (hx, 0, .530), kd, bevel=.012), handle(.545, .070, kd), box((.100, .020, .016), (hx, 0, .512), m, bevel=.003)]))
    part("bag_shopping", carried([box((.110, .20, .23), (hx + .012, .02, .47), a, skip=""), handle(.585, .050, kd, .005), box((.095, .17, .18), (hx - .03, -.055, .455), k), box((.114, .11, .05), (hx + .012, .02, .48), WHITE)]))
    part("bag_skateboard", [weigh(o, rigid("fore_L")) for o in (extrude([(-.36, -.085), (-.40, -.05), (-.40, .05), (-.36, .085), (.36, .085), (.40, .05), (.40, -.05), (.36, -.085)], .018, (0, 0, 0), a, bevel=.004), *[cyl(.026, .026, .030, (x, .030, z), "#F2E9C8", 9, rot=(0, 0, 0), closed=True) for x in (-.25, .25) for z in (-.060, .060)])])
    for v in PARTS["bag_skateboard"].data.vertices: x, y, z = v.co; v.co = Vector((hx - .010 + y, x * .95, .70 + z))
    fix_normals(PARTS["bag_skateboard"].data)
    part("neck_tie", [weigh(extrude([(-.012, .20), (.012, .20), (.022, .035), (0, .0), (-.022, .035)], .010, (0, -.121, .985), a, rot=(-4, 0, 0), bevel=.002), spine), weigh(box((.030, .018, .026), (0, -.098, 1.205), P("ACCENT", -.12), bevel=.006), spine)], CHEST)
    part("neck_bowtie", [weigh(extrude([(-.045, -.022), (0, -.006), (.045, -.022), (.045, .022), (0, .006), (-.045, .022)], .016, (0, -.095, 1.210), a, rot=(-14, 0, 0), bevel=.003), spine)], NECK)
    part("neck_scarf", [weigh(blob([("s", (0, 0, 1.252), (.092, .086, .034)), ("s", (0, -.082, 1.236), (.026, .018, .024)), ("c", (0, -.092, 1.225), (-.030, -.125, 1.080), .018, .022), ("c", (0, -.090, 1.225), (.030, -.120, 1.140), .017, .020)], a, 190, voxel=.0085, smooth=2), spine)], NECK)
    part("neck_kerchief", [weigh(blob([("s", (0, 0, 1.252), (.086, .080, .026)), ("s", (0, -.082, 1.236), (.024, .016, .022)), ("c", (0, -.088, 1.225), (-.030, -.108, 1.165), .013, .018), ("c", (0, -.088, 1.225), (.028, -.108, 1.172), .013, .018)], k, 160, voxel=.007, smooth=2), spine)], NECK)
    part("neck_beads", [weigh(ball(.0095, (math.sin(t) * .070, -.012 - math.cos(t) * .082, 1.236 - .034 * (1 + math.cos(t)) / 2), a, segs=6, rings=4), spine) for t in [math.tau * i / 18 for i in range(18)]], NECK)
    part("neck_chain", [weigh(tube([(math.sin(t) * .072, -.020 - math.cos(t) * .096, 1.236 - .060 * (1 + math.cos(t)) / 2) for t in [math.tau * i / 16 for i in range(17)]], .0065, 4, m, side=(0, 0, 1), ends=False), spine), weigh(ball(.014, (0, -.122, 1.166), m, (1, .5, 1.2), segs=8, rings=5), spine)], NECK)
    part("neck_headphones", [weigh(tube([(math.sin(t) * .098, .012 - math.cos(t) * -.098, 1.252) for t in [math.radians(-100 + 25 * i) for i in range(9)]], .010, 5, P("HAT"), side=(0, 0, 1)), spine)] + [weigh(cyl(.040, .036, .034, (s * .072, -.080, 1.222), a, 10, rot=(70, 0, s * 30), closed=True, bevel=.005), spine) for s in (-1, 1)], NECK)
    part("neck_stethoscope", [weigh(tube([(-.066, -.108, 1.09), (-.070, -.080, 1.200), (0, .066, 1.262), (.070, -.080, 1.200), (.064, -.116, 1.06)], .007, 5, "#2E3440", side=(0, 0, 1)), spine), weigh(cyl(.020, .018, .012, (-.066, -.122, 1.08), m, 10, rot=(90, 0, 0)), spine)], CHEST)
    part("neck_lanyard", [weigh(tube([(0, -.128, 1.01), (-.052, -.104, 1.17), (-.058, -.02, 1.255)], .005, 4, a), spine), weigh(tube([(0, -.128, 1.01), (.052, -.104, 1.17), (.058, -.02, 1.255)], .005, 4, a), spine), weigh(box((.058, .008, .078), (0, -.130, .965), WHITE, bevel=.003), spine), weigh(box((.030, .010, .030), (0, -.131, .975), a), spine)], CHEST)
    part("neck_camera", [weigh(box((.085, .035, .058), (0, -.142, 1.0), "#33363B", bevel=.008), spine), weigh(cyl(.022, .019, .026, (0, -.170, 1.0), "#1C1E22", 10, rot=(90, 0, 0)), spine)] + [weigh(tube([(s * .040, -.135, 1.02), (s * .070, -.112, 1.14), (s * .064, -.030, 1.258)], .006, 4, "#5A3A24"), spine) for s in (-1, 1)], CHEST)
    part("over_sash", [weigh(tube([(-.125, -.085, .86), (-.060, -.132, .97), (.030, -.130, 1.09), (.090, -.092, 1.185), (.104, 0, 1.236), (.080, .085, 1.18), (-.03, .130, 1.05), (-.125, .090, .87)], .020, 5, a, side=(0, 0, 1), ends=False), torso_w)])
    part("over_badge", [weigh(extrude([(-.020, .018), (0, .026), (.020, .018), (.016, -.010), (0, -.026), (-.016, -.010)], .009, (.078, -.112, 1.11), m, rot=(-4, 0, 22), bevel=.002), spine)] + [weigh(box((.070, .050, .010), (s * .125, 0, 1.226), INK, bevel=.003, rot=(0, s * 22, 0)), spine) for s in (-1, 1)], CHEST)
    part("over_dutybelt", [weigh(loft([((0, 0, .795), .162, .124), ((0, 0, .838), .162, .124)], 14, INK, solid=.005, cap=False), torso_w)] + [weigh(o, hips) for o in (box((.040, .022, .036), (0, -.132, .816), m, bevel=.004), box((.034, .060, .080), (.170, .0, .785), INK, bevel=.008), box((.034, .050, .060), (-.168, -.03, .795), INK, bevel=.008), box((.050, .030, .055), (-.080, .125, .80), INK, bevel=.008))])
    ap = P("ACCENT"); ad = P("ACCENT", -.12)
    R = [((0, 0, .50), .172, .152, ap, 78), ((0, 0, .70), .168, .134, ap, 78), ((0, 0, .80), .160, .123, ap, 74), ((0, 0, .90), .156, .122, ap, 62), ((0, 0, 1.00), .168, .129, ap, 50), ((0, 0, 1.10), .180, .127, ap, 38)]
    part("over_apron", [weigh(loft(R, 10, ap, solid=.010), drape_w), weigh(loft([((0, 0, .808), .160, .122), ((0, 0, .832), .160, .122)], 14, ad, cap=False), torso_w), weigh(box((.12, .014, .075), (0, -.137, .885), P("ACCENT", -.07), bevel=.006, rot=(3, 0, 0)), torso_w)] + [weigh(tube([(s * .088, -.120, 1.10), (s * .080, -.098, 1.19), (s * .062, -.030, 1.262)], .009, 5, ad), spine) for s in (-1, 1)])
    part("ear_studs", [weigh(ball(.010, (s * .178, .004, HZ - .040), m, segs=6, rings=4), head) for s in (-1, 1)]); part("ear_hoops", [weigh(torus(.024, .0045, 12, 4, (s * .180, .006, HZ - .066), m, rot=(0, 90, 0)), head) for s in (-1, 1)])
    part("wrist_watch", [weigh(lathe([(.0445, -.010), (.0465, 0), (.0445, .010)], 10, (SX + .010 + (SHOULDER - .765) * .10, 0, .765), INK), rigid("fore_L")), weigh(cyl(.017, .016, .010, (SX + .010 + (SHOULDER - .765) * .10 + .046, 0, .765), m, 10, rot=(0, 90, 0)), rigid("fore_L"))])
    part("wrist_bands", [weigh(torus(.040, .006, 10, 4, (s * (SX + .010 + (SHOULDER - z) * .10), 0, z), c, scale=(1, 1.05, 1)), rigid("fore_" + S)) for s, S in SIDES for z, c in ((.765, a), (.780, INK))])

def food():
    """Not skinned: lies along X, its middle in the hand."""
    B, BD = "#DE8F3E", "#F0B46A"
    P_ = {}
    P_["food_classic"] = [sausage_part(.205, .0250, "#C4622E", "Clay", 9, .005), blob([("c", (-.080, .022, -.004), (.080, .022, -.004), .026), ("c", (-.080, -.022, -.004), (.080, -.022, -.004), .026), ("c", (-.080, 0, -.018), (.080, 0, -.018), .026)], B, 150, voxel=.008, smooth=3)]
    xform(P_["food_classic"][0].data, (0, 0, .012))
    P_["food_sesame"] = [ball(.0042, (x, s * .046, .006 + (i % 2) * .008), "#FFF1CE", (1.4, 1, 1), segs=5, rings=3) for i, x in enumerate((-.075, -.05, -.025, 0, .025, .05, .075)) for s in (-1, 1)]
    wave = lambda col, amp, ph, y=0.0: [tube([(-.088 + .176 * k / 14, y + math.sin(k * 1.35 + ph) * amp, .040) for k in range(15)], .0058, 5, col, side=(0, 1, 0))]
    P_["food_mustard"] = wave("#F4CC22", .010, 0); P_["food_ketchup"] = wave("#D9281E", .010, 1.6); P_["food_mayo"] = wave("#FFFBEA", .012, 3.1); P_["food_bbq"] = wave("#4A180D", .011, 4.4)
    P_["food_pickles"] = [cyl(.014, .014, .006, (x, .017, .034), "#8FC44A", 8, rot=(50, 0, 0), closed=True) for x in (-.06, -.02, .02, .06)]
    P_["food_caramelized_onion"] = [torus(.012, .0035, 8, 4, (x, -.014, .036), "#C98A3E", rot=(-40, 0, 0)) for x in (-.05, -.01, .03, .065)]
    P_["food_paper"] = [blob([("b", (0, 0, -.022), (.150, .078, .040))], WHITE, 60, voxel=.012, smooth=2)]
    P_["food_phone"] = [box((.070, .010, .138), (0, 0, 0), "#22252B", bevel=.005), box((.060, .003, .122), (0, .006, 0), "#8FC7E8")]
    P_["food_cup"] = [lathe([(0, -.055), (.028, -.055), (.036, .040), (.039, .042), (.039, .050), (.032, .056), (0, .056)], 12, (0, 0, 0), WHITE, cols=[WHITE, "#C0653A", WHITE, WHITE, "#3A2A20", "#3A2A20"])]
    P_["food_magazine"] = [box((.150, .008, .105), (0, 0, 0), "#D9584A"), box((.144, .010, .098), (0, .002, 0), WHITE)]
    for n, o in P_.items(): ob = join(n, o); ob["anchor"] = 0; PARTS[n] = ob

