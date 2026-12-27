"""Everybody in the street: a wardrobe of skinned parts that Godot assembles into people.

  people_body.glb  torsos, coats, sleeves, legs, skirts, shoes
  people_head.glb  heads, eyes, brows, mouths, beards, hair
  people_gear.glb  hats, glasses, bags and other accessories
  people_food.glb  small props held in the hand

All parts are modelled on one mannequin. scripts/world/person_builder.gd picks parts, reshapes them to
a body type, colours them and merges them into one mesh. A part carries, per vertex:
  UV.x  colour slot (see SLOTS; LITERAL keeps the painted colour)
  UV.y  0 = reshaped with the body, n = rigid item hanging from anchor n (see ANCHORS in Godot)
  COLOR shading, multiplied with the slot colour (0.5 = unchanged)
"""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from kit import *

SLOTS = "LITERAL SKIN HAIR TOP OUTER BOTTOM SHOES ACCENT HAT METAL BAG LIPS SLEEVE LEGWEAR BELT GLOVES".split()
SLOT = {n: i for i, n in enumerate(SLOTS)}
HIP, KNEE, SHOULDER, ELBOW, HEAD = 0.74, 0.40, 1.185, 0.945, 1.29   # joint heights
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
    ob = join(name, [o for o in obs if o])
    for v in ob.data.vertices:
        if not v.groups: (ob.vertex_groups.get("spine") or ob.vertex_groups.new(name="spine")).add([v.index], 1.0, "REPLACE")
    ids = {g.index for g in ob.vertex_groups if g.name in ("head", "eyes", "brows", "mouth", "mouth_open")}
    for v in ob.data.vertices:  # slightly larger head: friendlier, reads better at distance
        if any(g.group in ids for g in v.groups): v.co = Vector((0, 0, HEAD)) + (v.co - Vector((0, 0, HEAD))) * HS
    ob["anchor"] = anchor; PARTS[name] = ob
    return ob

# === body ==============================================================================
BODY = [(.665, .040, .036), (.690, .092, .066), (.735, .136, .097), (.775, .148, .109), (.815, .145, .108), (.848, .144, .108), (.90, .143, .108), (.95, .149, .112), (1.00, .156, .116),
        (1.05, .163, .116), (1.10, .168, .114), (1.17, .163, .102), (1.215, .125, .084), (1.24, .076, .066), (1.262, .055, .055), (1.335, .053, .053)]
def at(z):
    for a, b in zip(BODY, BODY[1:]):
        if a[0] <= z <= b[0]: t = (z - a[0]) / (b[0] - a[0]); return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
    return BODY[-1][1:] if z > 1 else BODY[0][1:]
def torso(top_from=.848, top_to=1.215, grow=0.0, neck="SKIN", belt="BELT", mid=None):
    R = []
    for z, rx, ry in BODY:
        c = P("BOTTOM") if z < .81 else P(belt) if z < .84 else P("TOP") if top_from <= z <= top_to else P(neck) if z > top_to else P(mid or "SKIN")
        g = grow if .84 < z < 1.22 else 0
        R.append(((0, 0, z), rx + g, ry + g, c))
    return weigh(loft(R, 14, P("TOP")), torso_w)
def ring_collar(k=-.10, r=.0, h=0.0): return weigh(loft([((0, 0, 1.222), .088 + r, .078 + r), ((0, 0, 1.262 + h), .070 + r, .066 + r), ((0, 0, 1.258 + h), .056, .056)], 12, P("TOP", k), cap=False), spine)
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

def tops():
    part("top_tee", [torso(), ring_collar()])
    part("top_long", [torso(), ring_collar(-.06, .003)])
    part("top_shirt", [torso(), *shirt_collar(), plate(rect(.026, .36), 1.03, P("TOP", .07), .0035, .008, rot=1, w=torso_w)] + [button(0, z, P("TOP", -.35)) for z in (.89, .97, 1.05, 1.13)])
    part("top_polo", [torso(), *shirt_collar(), plate(rect(.028, .10), 1.145, P("TOP", .07), .001, .010, rot=-7)] + [button(0, z, P("TOP", -.35), .005) for z in (1.125, 1.165)])
    part("top_turtle", [torso(top_to=1.27), weigh(loft([((0, 0, 1.245), .068, .066), ((0, 0, 1.262), .069, .067), ((0, 0, 1.300), .066, .064), ((0, 0, 1.306), .056, .055)], 12, P("TOP", .05), cap=False), spine)])
    scoop = [(-.066, .060), (-.058, .010), (-.034, -.030), (0, -.044), (.034, -.030), (.058, .010), (.066, .060)]
    part("top_tank", [torso(), plate(scoop, 1.170, P("SKIN"), .001, .012, rot=-19), plate([(x * .8, z * .55) for x, z in scoop], 1.195, P("SKIN"), .001, .012, rot=-19, back=True),
         weigh(tube([(x * 1.03, front(1.17 + z, .005 if z < .04 else .008), 1.170 + z) for x, z in scoop], .006, 5, P("TOP", -.12)), spine)])
    part("top_crop", [torso(top_from=.99), ring_collar(), weigh(loft([((0, 0, .985), .164, .124), ((0, 0, 1.004), .164, .124)], 14, P("TOP", -.10), cap=False), spine)])
    part("top_vneck", [torso(), plate([(-.052, .055), (0, -.075), (.052, .055)], 1.175, P("SKIN"), .001, .012, rot=-19)] +
         [weigh(tube([(s * .058, front(1.225) + .006, 1.232), (s * .030, front(1.17, .006), 1.168), (0, front(1.10, .006), 1.100)], .0065, 5, P("TOP", -.12)), spine) for s in (-1, 1)])
    fat = [((0, 0, z), at(z)[0] + g, at(z)[1] + g, c) for z, g, c in ((.786, .010, P("TOP", -.12)), (.79, .018, P("TOP", -.12)), (.835, .018, P("TOP")), (.845, .022, P("TOP")), (.95, .018, P("TOP")), (1.05, .014, P("TOP")), (1.10, .012, P("TOP")), (1.17, .010, P("TOP")), (1.215, .010, P("TOP")), (1.243, .008, P("TOP")))]
    legs_top = lambda: weigh(loft([((0, 0, z), rx, ry) for z, rx, ry in BODY if z < .82], 14, P("BOTTOM")), torso_w)
    neck = lambda: weigh(loft([((0, 0, z), rx, ry) for z, rx, ry in ((1.225, .070, .062), (1.262, .055, .055), (1.335, .053, .053))], 14, P("SKIN")), spine)
    part("top_sweater", [legs_top(), neck(), weigh(loft(fat, 14, P("TOP"), cap=False), torso_w), weigh(torus(.066, .012, 14, 6, (0, 0, 1.252), P("TOP", -.10), scale=(1, .95, 1)), spine)])
    hood = weigh(blob([("s", (0, .070, 1.235), (.098, .062, .050)), ("s", (0, .100, 1.185), (.075, .040, .055)), ("c", (-.080, .030, 1.245), (-.040, -.062, 1.232), .022, .014), ("c", (.080, .030, 1.245), (.040, -.062, 1.232), .022, .014)], P("TOP", -.06), 190, voxel=.011, smooth=3), spine)
    part("top_hoodie", [legs_top(), neck(), weigh(loft(fat, 14, P("TOP"), cap=False), torso_w), hood, plate([(-.095, -.055), (.095, -.055), (.095, 0), (.062, .055), (-.062, .055), (-.095, 0)], .905, P("TOP", -.10), .016, .012, rot=2, w=torso_w)] +
         [weigh(tube([(s * .026, -.106, 1.228), (s * .030, -.137, 1.16), (s * .027, -.136, 1.10)], .0045, 4, P("ACCENT")), spine) for s in (-1, 1)])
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
def open_shell(z0, arc=(160, 152), low=.775, grow=.010, flare=.0, w=torso_w, top=True):
    o = P("OUTER"); R = []
    if low < .75:
        n = 4
        for k in range(n):
            z = low + (.76 - low) * k / n; f = flare * (1 - k / n); R.append(((0, 0, z), .166 + f, .132 + f, o, arc[0]))
    R += [((0, 0, max(low, .775)), .168, .130, o, arc[0] - 2)] + [((0, 0, z), at(z)[0] + grow, at(z)[1] + grow + .002, o, arc[0] if z < 1.05 else arc[1]) for z in (.86, .95, 1.05, 1.10, 1.17, 1.215)]
    if top: R.append(((0, .006, 1.252), .074, .070, o, arc[1] - 6))
    return weigh(loft(R, 14, o, solid=.012, centre=180), w)
def closed_shell(zg, k=0.0): return weigh(loft([((0, 0, z), at(z)[0] + g, at(z)[1] + g, P("OUTER", c)) for z, g, c in zg], 16, P("OUTER"), cap=False), torso_w)

def outers():
    d = P("OUTER", -.14)
    part("outer_blazer", [open_shell(0)] + lapels(d) + [weigh(box((.045, .008, .030), (-.085, -.112, 1.095), d, rot=(-4, 0, -28)), spine)])
    part("outer_cardigan", [open_shell(0, low=.70, arc=(158, 156)), *[weigh(tube([(s * .052, -.128, .72), (s * .050, -.124, .90), (s * .058, -.128, 1.08), (s * .062, -.082, 1.225)], .009, 5, d), torso_w) for s in (-1, 1)]])
    part("outer_coat", [open_shell(0, low=.40, flare=.030, arc=(166, 154), w=drape_w)] + lapels(d, 1.25, 1.03, 1.15, .036) + [button(s * .062, z, P("OUTER", -.45), .020, .011) for s in (-1, 1) for z in (.87, .97)])
    part("outer_trench", [open_shell(0, low=.40, flare=.040, arc=(172, 156), w=drape_w)] + lapels(d, 1.35, 1.03, 1.15, .034) + [weigh(loft([((0, 0, .885), .165, .130), ((0, 0, .915), .166, .131)], 14, d, solid=.006, cap=False), torso_w), weigh(box((.045, .014, .042), (0, -.139, .90), P("METAL"), bevel=.006), torso_w)])
    ribs = [(.788, .010, -.18), (.79, .024, -.18), (.825, .024, -.18), (.835, .030, 0), (.90, .038, 0), (1.00, .032, 0), (1.10, .022, 0), (1.17, .018, 0), (1.215, .016, 0), (1.240, .018, -.18), (1.268, .018, -.18), (1.272, .006, -.18)]
    part("outer_bomber", [closed_shell(ribs), weigh(tube([(0, -.142, .80), (0, -.152, .90), (0, -.150, 1.00), (0, -.138, 1.10), (0, -.122, 1.17), (0, -.090, 1.235)], .0055, 4, P("METAL")), torso_w)] + [weigh(box((.055, .006, .008), (s * .085, -.137, .90), d, rot=(0, s * 40, s * 28)), torso_w) for s in (-1, 1)])
    q = [(.788, .008, -.1)]
    for k in range(6): z = .795 + k * .072; q += [(z, .014, -.10), (z + .020, .038, 0), (z + .052, .038, 0)]
    q += [(1.222, .014, -.10), (1.236, .024, 0), (1.275, .026, 0), (1.285, .010, -.1)]
    part("outer_puffer", [closed_shell(q), weigh(tube([(0, -.150, .80), (0, -.156, .90), (0, -.160, 1.00), (0, -.158, 1.10), (0, -.140, 1.18), (0, -.100, 1.26)], .005, 4, P("ACCENT")), torso_w)])
    m = P("METAL")
    part("outer_biker", [open_shell(0, arc=(160, 146), low=.80)] + lapels(P("OUTER", .10), 1.7, 1.06, 1.0, .040) + [weigh(tube([(s * .088, -.126, .93), (s * .110, -.105, .975)], .005, 4, m), spine) for s in (-1, 1)] +
         [weigh(ball(.0065, (s * x, y, z), m, segs=6, rings=4), spine) for s in (-1, 1) for x, y, z in ((.150, -.062, 1.200), (.135, -.030, 1.222), (.155, .020, 1.212))] + [weigh(loft([((0, 0, .805), .160, .128, None, 158), ((0, 0, .835), .160, .128, None, 158)], 14, P("OUTER", -.2), solid=.006, centre=180), torso_w)])
    part("outer_denim", [open_shell(0, low=.80)] + shirt_collar("OUTER") + [plate(rect(.062, .058), 1.09, d, .018, .010, x=s * .092, rot=-2) for s in (-1, 1)] + [button(s * .092, 1.112, m, .034) for s in (-1, 1)])
    ref = "#E8ECE6"
    part("outer_hivis", [closed_shell([(.775, .014, 0), (.85, .018, 0), (1.00, .015, 0), (1.10, .013, 0), (1.17, .012, 0), (1.215, .012, 0), (1.232, .010, 0)])] + [weigh(loft([((0, 0, z), at(z)[0] + .020, at(z)[1] + .020), ((0, 0, z + .030), at(z + .03)[0] + .020, at(z + .03)[1] + .020)], 16, ref, cap=False), torso_w) for z in (.86, .98)] +
         [weigh(tube([(s * .085, -.128, 1.00), (s * .092, -.122, 1.12), (s * .098, -.02, 1.224), (s * .092, .112, 1.12), (s * .085, .128, 1.00)], .012, 4, ref, ends=False), spine) for s in (-1, 1)])
    part("outer_waistcoat", [open_shell(0, arc=(172, 146), low=.80, grow=.006, top=False)] + [button(0, z, P("OUTER", -.4), .018) for z in (.87, .93, .99)])

def sleeves():
    up = lambda s, z: s * (SX + .010 + (SHOULDER - z) * .10)
    def arm(s, S, style):
        c, k = P("SLEEVE"), P("SLEEVE", -.10); sk = P("SKIN"); g = {"puffy": .016, "sweater": .006}.get(style, 0)
        if style == "bare": A = [((up(s, 1.225) - s * .030, 0, 1.228), .024, .032, sk), ((up(s, 1.205) - s * .012, 0, 1.208), .044, .048, sk), ((up(s, SHOULDER), 0, 1.165), .050, .052, sk), ((up(s, 1.08), 0, 1.08), .046, .047, sk), ((up(s, 1.02), 0, 1.02), .042, .043, sk), ((up(s, ELBOW), .002, ELBOW), .038, .039, sk)]
        else: A = [((up(s, 1.225) - s * .030, 0, 1.232 + g / 2), .026 + g, .034 + g, c), ((up(s, 1.205) - s * .012, 0, 1.215 + g / 2), .050 + g, .054 + g, c), ((up(s, SHOULDER), 0, 1.165), .056 + g, .058 + g, c), ((up(s, 1.08), 0, 1.08), .052 + g, .053 + g, c), ((up(s, 1.02), 0, 1.02), .050 + g, .051 + g, c)]
        if style == "short": A += [((up(s, 1.015), 0, 1.008), .053, .054, k), ((up(s, 1.01), 0, 1.004), .039, .040, sk), ((up(s, ELBOW), .002, ELBOW), .038, .039, sk)]
        if style == "cap":
            A = A[:3] + [((up(s, 1.12), 0, 1.125), .056, .057, k), ((up(s, 1.12), 0, 1.120), .044, .045, sk), ((up(s, 1.02), 0, 1.02), .042, .043, sk), ((up(s, ELBOW), .002, ELBOW), .038, .039, sk)]
        if style == "rolled": A += [((up(s, ELBOW), .002, ELBOW), .043, .044, c), ((up(s, .915), 0, .918), .047, .048, P("SLEEVE", .10)), ((up(s, .90), 0, .890), .047, .048, P("SLEEVE", .10)), ((up(s, .90), 0, .888), .036, .037, sk)]
        if style in ("short", "cap", "rolled", "bare"): A += [((up(s, .84), 0, .84), .034, .035, sk)]
        else: A += [((up(s, ELBOW), .002, ELBOW), .043 + g, .044 + g, c), ((up(s, .84), 0, .84), .039 + g, .041 + g, c), ((up(s, .79), 0, .790), .040 + g, .042 + g, k), ((up(s, .775), 0, .768), .041, .043, k), ((up(s, .76), 0, .756), .038, .040, k), ((up(s, .76), 0, .755), .026, .028, sk)]
        A += [((up(s, .745), 0, .738), .025, .028, sk)]
        return weigh(loft(A, 10, c), arm_w(S))
    for style in ("long", "short", "cap", "rolled", "bare", "puffy"): part("sleeve_" + style, [arm(s, S, style) for s, S in SIDES])
    H = []
    for s, S in SIDES:
        hx = up(s, .70); B = [("s", (hx, -.002, .705), (.022, .034, .040)), ("c", (hx - s * .006, -.030, .715), (hx - s * .016, -.048, .682), .012, .010)]
        for k in range(4): fy = -.024 + k * .0165; B.append(("c", (hx, fy, .682), (hx - s * .008, fy - .003, .640 + .006 * abs(k - 1.3)), .0100, .0085))
        H.append(weigh(blob(B, P("GLOVES"), 130, voxel=.0062, smooth=2), rigid("fore_" + S)))
    part("hands", H)

def legs():
    def leg(s, S, rows): return weigh(loft([((s * HX, y, z), rx, ry, c) for z, rx, ry, c, y in rows], 10, P("BOTTOM")), leg_w(S))
    b, sk, d = P("BOTTOM"), P("SKIN"), P("BOTTOM", -.10); lw = P("LEGWEAR")
    top = [(HIP + .055, .046, .070, b, 0), (HIP + .015, .072, .100, b, 0), (.68, .078, .098, b, 0), (.60, .074, .084, b, 0)]
    bare = lambda c: [(.47, .058, .063, c, 0), (KNEE, .050, .055, c, -.004), (.32, .050, .055, c, 0), (.20, .046, .051, c, 0), (.095, .037, .040, c, 0), (.055, .035, .038, c, 0)]
    K = {
     "slim": top + [(.47, .060, .066, b, 0), (KNEE, .053, .058, b, -.004), (.32, .051, .056, b, 0), (.20, .048, .053, b, 0), (.115, .047, .052, d, 0), (.095, .047, .052, d, 0)],
     "straight": top + [(.47, .062, .068, b, 0), (KNEE, .056, .062, b, -.004), (.32, .055, .060, b, 0), (.20, .056, .061, b, 0), (.090, .058, .064, b, 0)],
     "wide": top + [(.47, .073, .080, b, 0), (KNEE, .073, .080, b, -.002), (.32, .075, .082, b, 0), (.20, .077, .086, b, 0), (.065, .080, .092, b, 0)],
     "flare": top + [(.47, .058, .064, b, 0), (KNEE, .052, .058, b, -.004), (.32, .054, .060, b, 0), (.20, .066, .074, b, 0), (.060, .082, .096, b, 0)],
     "joggers": top + [(.47, .066, .072, b, 0), (KNEE, .061, .067, b, -.004), (.32, .060, .066, b, 0), (.20, .056, .062, b, 0), (.145, .044, .049, d, 0), (.100, .042, .047, d, 0)],
     "shorts": top[:3] + [(.60, .076, .083, b, 0), (.47, .078, .085, b, 0), (.445, .078, .085, d, 0), (.440, .056, .061, sk, 0)] + bare(sk)[1:],
     "hotpants": top[:3] + [(.62, .077, .083, b, 0), (.60, .077, .083, d, 0), (.595, .066, .072, sk, 0)] + bare(sk),
     "bare": [(z, rx, ry, sk, y) for z, rx, ry, _, y in top] + bare(sk),
     "tights": [(z, rx, ry, lw, y) for z, rx, ry, _, y in top] + bare(lw),
    }
    for n, rows in K.items(): part("legs_" + n, [leg(s, S, rows) for s, S in SIDES])
    part("over_cargo", [weigh(box((.026, .072, .088), (s * (HX + .070), .004, .50), P("BOTTOM", -.07), bevel=.007), rigid("leg_" + S)) for s, S in SIDES] + [weigh(box((.030, .076, .022), (s * (HX + .070), .004, .538), P("BOTTOM", -.16), bevel=.004), rigid("leg_" + S)) for s, S in SIDES])
    K = {"mini": [(.565, .172, .148), (.66, .164, .134), (.78, .153, .115), (.838, .149, .112)],
         "pencil": [(.43, .148, .128), (.55, .160, .136), (.66, .163, .133), (.78, .153, .115), (.838, .149, .112)],
         "aline": [(.44, .222, .198), (.56, .196, .168), (.68, .170, .138), (.78, .153, .115), (.838, .149, .112)],
         "long": [(.095, .215, .200), (.25, .205, .186), (.44, .192, .168), (.60, .176, .146), (.78, .153, .115), (.838, .149, .112)]}
    for n, R in K.items(): part("skirt_" + n, [weigh(loft([((0, 0, z), rx, ry) for z, rx, ry in R], 16, b, solid=.006, cap=False), drape_w)])
    n = 20; V, F, C = [], [], []
    for i, (z, r, q) in enumerate(((.50, .205, .022), (.60, .186, .016), (.72, .162, .007), (.79, .152, 0), (.838, .149, 0))):
        for j in range(n * 2): a = math.tau * j / (n * 2); rr = r + (q if j % 2 else -q); V.append((math.sin(a) * rr, -math.cos(a) * rr * .84, z))
    for i in range(4):
        for j in range(n * 2): k = (j + 1) % (n * 2); F.append((i * n * 2 + j, i * n * 2 + k, (i + 1) * n * 2 + k, (i + 1) * n * 2 + j)); C.append(P("BOTTOM", -.16 if j % 2 else 0) if i < 3 else P("BOTTOM", -.12))
    part("skirt_pleated", [weigh(finish(from_pydata(V, F), b, angle=25, face_cols=C), drape_w)])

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

# === head ==============================================================================
def heads():
    base = [("s", (0, .004, HZ + .012), (.158, .158, .166)), ("s", (0, -.018, HZ - .075), (.118, .118, .100)), ("s", (0, -.030, HZ - .125), (.066, .070, .050)),
            ("s", (.078, -.085, HZ - .052), (.056, .052, .046)), ("s", (-.078, -.085, HZ - .052), (.056, .052, .046)), ("s", (.160, .012, HZ - .012), (.020, .031, .041)), ("s", (-.160, .012, HZ - .012), (.020, .031, .041))]
    noses = {"button": [("s", (0, -.166, HZ - .024), (.029, .032, .026))], "small": [("s", (0, -.163, HZ - .026), (.021, .024, .019))],
             "long": [("c", (0, -.150, HZ + .035), (0, -.176, HZ - .030), .015, .024)], "broad": [("s", (0, -.166, HZ - .026), (.034, .030, .025)), ("s", (.026, -.156, HZ - .032), (.018, .018, .016)), ("s", (-.026, -.156, HZ - .032), (.018, .018, .016))],
             "hook": [("c", (0, -.148, HZ + .045), (0, -.172, HZ + .005), .014, .021), ("s", (0, -.172, HZ - .022), (.022, .026, .028))]}
    for n, q in noses.items(): part("head_" + n, [weigh(blob(base + q, P("SKIN"), 560, voxel=.0095, smooth=4), head)])
    ew, bw = rigid("eyes"), rigid("brows")
    def eyes(r=.021, tall=1.32, lash=0, white=False, liner=None, lid=False):
        o = []
        for s in (-1, 1):
            if white: o.append(weigh(ball(r * 1.5, (s * .060, -.1395, HZ + .026), WHITE, (1, .55, 1.15), rot=(0, 0, s * 20), segs=10, rings=6), ew))
            if liner: o.append(weigh(ball(r * 1.45, (s * .061, -.1395, HZ + .028), liner, (1.12, .50, 1.22), rot=(0, 0, s * 20), segs=10, rings=6), ew))
            o.append(weigh(ball(r, (s * .060, -.145 - (.004 if white or liner else 0), HZ + .026), INK, (1, .55, tall), rot=(0, 0, s * 20), segs=10, rings=6), ew))
            o.append(weigh(ball(.0065, (s * .060 + .007, -.1575 - (.004 if white or liner else 0), HZ + .037), "#FFFFFF", (1, .6, 1), segs=6, rings=4), ew))
            for k in range(lash): a = .5 + k * .42; o.append(weigh(tube([(s * (.060 + math.sin(a) * .018), -.150 + a * .008, HZ + .030 + math.cos(a) * .024), (s * (.060 + math.sin(a) * .036), -.150 + a * .014, HZ + .034 + math.cos(a) * .040)], .0034, 4, INK, taper=.5), ew))
            if lid: o.append(weigh(ball(r * 1.22, (s * .060, -.1420, HZ + .040), P("SKIN", -.10), (1.05, .60, .85), rot=(0, 0, s * 20), segs=10, rings=6), ew))
        return o
    part("eyes_round", eyes()); part("eyes_small", eyes(.0165, 1.2)); part("eyes_lash", eyes(.0215, 1.32, 3)); part("eyes_wide", eyes(.0175, 1.15, white=True)); part("eyes_sleepy", eyes(.0195, 1.15, lid=True))
    part("eyes_liner", eyes(.0185, 1.2, 3, liner="#2A2030")); part("eyes_glam", eyes(.0195, 1.25, 3, liner=P("ACCENT")))
    def brows(t, arch, tilt=0): return [weigh(tube([(s * .032, -.157, HZ + .072 - tilt), (s * .060, -.153, HZ + .076 + arch), (s * .090, -.134, HZ + .074 + tilt * .5)], t, 6, P("HAIR", -.12), taper=.75), bw) for s in (-1, 1)]
    part("brows_normal", brows(.0085, .008)); part("brows_thin", brows(.0050, .013)); part("brows_thick", brows(.0125, .006)); part("brows_stern", brows(.0110, .000, .008))
    mz = HZ - .078; mw, mo = rigid("mouth"), rigid("mouth_open")
    smile = lambda w, d, r, col: weigh(tube([(-w, -.137, mz), (-w * .5, -.1435, mz - d * .72), (0, -.146, mz - d), (w * .5, -.1435, mz - d * .72), (w, -.137, mz)], r, 6, col), mw)
    def opened(w=1.0): return [weigh(ball(.030 * w, (0, -.133, mz - .012), "#5E1C1E", (1.05, .50, .92), segs=10, rings=6), mo), weigh(ball(.020 * w, (0, -.1405, mz - .026), "#D9626A", (1.0, .45, .55), segs=8, rings=4), mo), weigh(box((.036 * w, .010, .009), (0, -.1445, mz + .007), "#FFFDF6", bevel=.003), mo)]
    part("mouth_smile", [smile(.036, .015, .0062, "#8C3B30"), *opened()]); part("mouth_small", [smile(.022, .008, .0060, "#8C3B30"), *opened(.85)]); part("mouth_flat", [smile(.030, .002, .0062, "#8C3B30"), *opened()])
    part("mouth_lips", [weigh(blob([("c", (-.026, -.137, mz - .001), (-.004, -.146, mz + .001), .0055, .0095), ("c", (.026, -.137, mz - .001), (.004, -.146, mz + .001), .0055, .0095), ("c", (-.017, -.139, mz - .009), (.017, -.139, mz - .009), .0085, .0085)], P("LIPS"), 90, voxel=.0048, smooth=2), mw), *opened(.95)])
    h = P("HAIR"); full = [("s", (0, -.022, HZ - .080), (.136, .130, .108)), ("s", (0, -.060, HZ - .130), (.075, .080, .055)), ("s", (.140, -.010, HZ - .015), (.022, .040, .060)), ("s", (-.140, -.010, HZ - .015), (.022, .040, .060)),
             ("c", (-.045, -.150, HZ - .058), (0, -.160, HZ - .048), .013, .017), ("c", (.045, -.150, HZ - .058), (0, -.160, HZ - .048), .013, .017)]
    cut = [("s", (0, -.155, HZ + .035), (.105, .070, .074)), ("b", (0, .17, HZ - .05), (.40, .26, .40)), ("b", (0, 0, HZ + .15), (.5, .5, .22)), ("s", (0, -.185, HZ - .088), (.030, .040, .016))]
    lip = lambda: weigh(tube([(-.026, -.1555, mz - .003), (0, -.161, mz - .010), (.026, -.1555, mz - .003)], .0070, 6, "#B5584A"), mw)
    fo = lambda: [weigh(ball(.024, (0, -.152, mz - .010), "#5E1C1E", (1.05, .50, .85), segs=10, rings=6), mo)]
    part("beard_full", [weigh(blob(full, h, 400, voxel=.009, smooth=2, cut=cut), head), lip(), *fo()])
    part("beard_long", [weigh(blob(full + [("c", (0, -.095, HZ - .150), (0, -.100, HZ - .260), .072, .030)], h, 440, voxel=.0095, smooth=2, cut=cut), head), lip(), *fo()])
    M = lambda r0, r1, w, dz: ("c", (0, -.158, HZ - .054), (w, -.140, HZ - .054 + dz), r0, r1)
    part("beard_moustache", [weigh(blob([M(.017, .010, s * .052, -.010) for s in (-1, 1)], h, 110, voxel=.006, smooth=2), head)])
    part("beard_handlebar", [weigh(blob([M(.014, .008, s * .050, -.012) for s in (-1, 1)] + [("c", (s * .050, -.140, HZ - .066), (s * .074, -.132, HZ - .040), .008, .005) for s in (-1, 1)], h, 130, voxel=.0055, smooth=1), head)])
    part("beard_goatee", [weigh(blob([("s", (0, -.105, HZ - .140), (.036, .036, .034)), ("c", (0, -.128, HZ - .112), (0, -.112, HZ - .140), .016, .020)], h, 110, voxel=.007, smooth=2), head)])

def hairs():
    h = P("HAIR"); r3 = lambda seed: np.random.default_rng(seed)
    cap_ = [("s", (0, .016, HZ + .026), (.172, .172, .172)), ("s", (0, .060, HZ - .05), (.140, .118, .110))]
    ears = [("s", (.178, -.018, HZ - .020), (.030, .052, .055)), ("s", (-.178, -.018, HZ - .020), (.030, .052, .055))]
    face = [("s", (0, -.150, HZ - .045), (.128, .115, .135)), ("b", (0, -.10, HZ - .16), (.50, .24, .22))]
    short_cut = face + [("b", (0, 0, HZ - .20), (.5, .5, .16))] + ears
    lcut = [("s", (0, -.150, HZ - .040), (.112, .120, .130)), ("b", (0, -.13, HZ - .19), (.21, .20, .24))]
    under = [("b", (0, 0, HZ + .235), (.6, .6, .25))]          # flattened crown so a hat fits
    fringe = [("s", (-.045, -.105, HZ + .125), (.095, .065, .050), (18, -14, 0)), ("s", (.050, -.095, HZ + .135), (.090, .066, .046), (18, 12, 0)), ("s", (0, .0, HZ + .165), (.110, .110, .048))]
    def long_(d, w=1.0): return [("s", (0, .018, HZ + .026), (.178, .174, .174)), ("s", (0, .060, HZ - .06), (.158, .120, .130)), *[("c", (s * .140, .010, HZ + .02), (s * .150 * w, .010, HZ - d), .050, .034) for s in (-1, 1)], ("c", (0, .110, HZ), (0, .100, HZ - d * 1.12), .085, .060), *[("c", (s * .085, .085, HZ), (s * .090 * w, .082, HZ - d * 1.08), .075, .050) for s in (-1, 1)]]
    part_ = [("s", (-.060, -.115, HZ + .110), (.090, .055, .045), (20, -28, 0)), ("s", (.075, -.105, HZ + .115), (.070, .055, .045), (20, 30, 0))]
    def curls(n, r, size, seed, low=-.25, prim=cap_):
        rng = r3(seed); H = list(prim)
        for _ in range(n):
            d = rng.normal(size=3); d /= np.linalg.norm(d)
            if d[2] < low or (d[1] < -.55 and d[2] < .45): continue
            H.append(("s", (d[0] * r, .016 + d[1] * r, HZ + .035 + d[2] * r), size))
        return H
    bun = lambda y, z, r: [("s", (0, y, z), (r, r, r * .9))]
    strands = lambda pts, r0, r1: [("c", a, b, r0 + (r1 - r0) * i / len(pts), r0 + (r1 - r0) * (i + 1) / len(pts)) for i, (a, b) in enumerate(zip(pts, pts[1:]))]
    spikes = [("c", (math.sin(a) * r * .10, .01 - math.cos(a) * r * .10, HZ + .13), (math.sin(a) * r * .17, .01 - math.cos(a) * r * .17, HZ + .215 + (1 - r) * .05), .040, .006) for r, n in ((.15, 1), (.65, 6), (1.05, 9)) for a in [math.tau * k / n for k in range(n)]]
    HAIR = {  # name: (primitives, cut, tris, smooth, extra parts)
     "short": (cap_ + fringe, short_cut, 340, 5), "curly": (curls(38, .165, .042, 5), short_cut, 440, 2), "afro": (curls(70, .185, .062, 7, -.35, [("s", (0, .030, HZ + .055), (.215, .205, .200))]), face + ears, 460, 3),
     "buzz": ([("s", (0, .010, HZ + .022), (.166, .165, .168)), ("s", (0, .050, HZ - .05), (.134, .114, .105))], short_cut, 240, 4),
     "slick": (cap_ + [("c", (-.075, -.120, HZ + .115), (-.030, .080, HZ + .170), .040, .060), ("c", (.045, -.115, HZ + .125), (.070, .080, HZ + .150), .052, .060)], short_cut, 340, 5),
     "quiff": (cap_ + [("s", (0, -.110, HZ + .165), (.105, .062, .060), (-25, 0, 0)), ("s", (0, -.050, HZ + .190), (.095, .090, .052))], short_cut, 360, 4),
     "spiky": (cap_ + spikes, short_cut, 420, 1), "balding": ([("s", (0, .022, HZ + .010), (.174, .166, .150)), ("s", (0, .060, HZ - .05), (.142, .118, .110))], short_cut + [("s", (0, -.050, HZ + .150), (.150, .175, .125))], 260, 3),
     "mohawk": ([("s", (0, .010, HZ + .020), (.163, .163, .166))] + [("c", (0, -.13 + k * .040, HZ + .115 + math.sin(k / 7 * 3.14) * .055), (0, -.15 + k * .050, HZ + .225 + math.sin(k / 7 * 3.14) * .050), .024, .010) for k in range(8)], short_cut, 380, 1),
     "long": (long_(.21) + part_, lcut, 520, 5), "bob": (long_(.115) + part_, lcut, 480, 5), "pixie": (cap_ + [("s", (-.065, -.115, HZ + .100), (.100, .055, .052), (20, -30, 0)), ("s", (.070, -.100, HZ + .125), (.080, .060, .045), (20, 25, 0)), ("c", (.150, -.03, HZ + .02), (.150, -.05, HZ - .06), .030, .014), ("c", (-.150, -.03, HZ + .02), (-.150, -.05, HZ - .06), .030, .014)], face + [("b", (0, 0, HZ - .22), (.5, .5, .16))], 380, 4),
     "wavy": (long_(.25, 1.10) + part_ + [("s", (s * (.150 + .018 * (k % 2)), .030 + .025 * (k % 3), HZ - .03 - k * .045), .045) for s in (-1, 1) for k in range(6)] + [("s", (x, .150, HZ - .05 - k * .055), .048) for k in range(4) for x in (-.06, .06)], lcut, 600, 3),
     "bun": (cap_ + part_ + bun(.085, HZ + .215, .066), face + ears + [("b", (0, 0, HZ - .24), (.5, .5, .16))], 420, 4), "lowbun": (cap_ + part_ + bun(.200, HZ - .040, .064), face + ears + [("b", (0, 0, HZ - .24), (.5, .5, .16))], 420, 4),
     "ponytail": (cap_ + part_ + strands([(0, .165, HZ + .100), (0, .245, HZ + .070), (0, .262, HZ - .040), (0, .235, HZ - .160), (0, .215, HZ - .230)], .038, .016) + [("s", (0, .255, HZ - .020), (.046, .040, .070))], face + ears + [("b", (0, -.02, HZ - .24), (.5, .34, .16))], 460, 3),
     "pigtails": (cap_ + part_ + sum([strands([(s * .150, .060, HZ + .060), (s * .215, .070, HZ + .035), (s * .228, .065, HZ - .070), (s * .205, .055, HZ - .160)], .034, .014) for s in (-1, 1)], []), face + [("b", (0, 0, HZ - .24), (.36, .5, .16))], 480, 3),
     "emo": (cap_ + [("s", (.020, -.120, HZ + .110), (.150, .055, .050), (22, 24, 0)), ("c", (.070, -.140, HZ + .090), (.110, -.130, HZ - .045), .044, .014), ("c", (.020, -.145, HZ + .110), (.085, -.150, HZ + .005), .036, .016)] + [("c", (s * .145, .010, HZ), (s * .150, -.010, HZ - .140), .044, .016) for s in (-1, 1)] + [("c", (x, .110, HZ), (x * 1.2, .120, HZ - .165), .060, .022) for x in (-.07, 0, .07)], [("s", (-.030, -.165, HZ - .050), (.092, .095, .120)), ("b", (0, -.13, HZ - .19), (.21, .20, .22))], 480, 2),
     "dreads": (cap_ + sum([strands([(math.sin(a) * .135, .02 - math.cos(a) * .125, HZ + .06), (math.sin(a) * .185, .02 - math.cos(a) * .165, HZ - .04), (math.sin(a) * .180, .02 - math.cos(a) * .160, HZ - .20)], .024, .016) for a in [math.radians(75 + k * 21) for k in range(11)]], []) + [("s", (0, .0, HZ + .165), (.120, .120, .050))], face, 620, 1),
     "braid": (cap_ + part_ + [("s", (.10 + .012 * (k % 2), .100 - k * .034, HZ - .10 - k * .042), (.034, .034, .030)) for k in range(6)] + [("c", (.10, .110, HZ - .04), (.10, .105, HZ - .10), .040, .034)], face + ears + [("b", (-.1, 0, HZ - .24), (.36, .5, .16))], 480, 2),
    }
    no_hat = {"afro", "mohawk", "spiky", "bun", "quiff"}
    want = [a for a in os.environ.get("HAIR", "").split(",") if a] or list(HAIR)
    for n in want:
        H, c, t, sm = HAIR[n]
        part("hair_" + n, [weigh(blob(H, h, t, voxel=.0115, smooth=sm, cut=c), head)])
        if n not in no_hat: part("hair_" + n + "_hat", [weigh(blob(H, h, round(t * .8), voxel=.0125, smooth=sm, cut=c + under), head)])
    if "balding" in want:
        ho = P("HAT"); part("hair_hijab", [weigh(blob([("s", (0, .020, HZ + .026), (.186, .182, .186)), ("s", (0, .040, HZ - .09), (.165, .150, .130)), ("s", (0, .010, HZ - .190), (.150, .130, .075)), ("s", (0, -.055, HZ - .235), (.105, .078, .055)), ("c", (.05, -.110, HZ - .185), (.105, -.095, HZ - .315), .042, .034)], ho, 520, voxel=.0115, smooth=5, cut=[("s", (0, -.165, HZ - .020), (.112, .110, .132))]), head)])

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

# === export ============================================================================
def rig():
    arm = bpy.data.armatures.new("Rig"); ao = bpy.data.objects.new("Rig", arm); bpy.context.collection.objects.link(ao)
    bpy.context.view_layer.objects.active = ao; bpy.ops.object.mode_set(mode="EDIT")
    def bone(n, at_, parent=None):
        b = arm.edit_bones.new(n); b.head = at_; b.tail = (at_[0], at_[1], at_[2] + .1); b.roll = 0
        if parent: b.parent = arm.edit_bones[parent]
    big = lambda y, z: (0, y * HS, HEAD + (z - HEAD) * HS)
    bone("hips", (0, 0, HIP)); bone("spine", (0, 0, .86), "hips"); bone("head", (0, 0, HEAD), "spine")
    bone("eyes", big(-.140, HZ + .026), "head"); bone("brows", big(-.150, HZ + .078), "head"); bone("mouth", big(-.140, HZ - .086), "head"); bone("mouth_open", big(-.135, HZ - .086), "head")
    for s, S in SIDES:
        bone("arm_" + S, (s * SX, 0, SHOULDER), "spine"); bone("fore_" + S, (s * (SX + .034), 0, ELBOW), "arm_" + S); bone("leg_" + S, (s * HX, 0, HIP), "hips"); bone("shin_" + S, (s * HX, 0, KNEE), "leg_" + S)
    bpy.ops.object.mode_set(mode="OBJECT"); return ao

def encode(ob):
    """Turn paint codes into UV slots plus shading. Runs after the AO bake, which scaled the colours."""
    me = ob.data; ca = me.color_attributes["Col"]; uv = me.uv_layers["UVMap"]; an = ob["anchor"]; code = ob_codes[ob.name]
    n = len(me.loops); col = np.empty(n * 4, np.float32); ca.data.foreach_get("color", col); col = col.reshape(-1, 4); out = np.empty((n * 2,), np.float32)
    slot, base = code; ao = np.clip(col[:, :3] / np.maximum(base[:, :3], 1e-4), 0, 1)
    lit = slot == 0; g = lambda x: np.where(x <= .0031308, x * 12.92, 1.055 * np.maximum(x, 1e-6) ** (1 / 2.4) - .055)
    shade_ = base[:, 3:4] * ao ** (1 / 2.2) * .5
    col[:, :3] = np.where(lit[:, None], g(base[:, :3]) * ao ** (1 / 2.2), np.clip(shade_, 0, 1)); col[:, 3] = 1
    ca.data.foreach_set("color", col.ravel()); out[0::2] = slot; out[1::2] = 1.0 - an; uv.data.foreach_set("uv", out)

ob_codes = {}
def decode_paint(ob):
    """Remember the slot of every corner and leave plain grey behind for the AO bake."""
    me = ob.data; ca = me.color_attributes["Col"]; n = len(me.loops); col = np.empty(n * 4, np.float32); ca.data.foreach_get("color", col); col = col.reshape(-1, 4)
    s = np.where(col[:, :3] <= .0031308, col[:, :3] * 12.92, 1.055 * np.maximum(col[:, :3], 1e-6) ** (1 / 2.4) - .055); b = np.rint(s * 255).astype(int)
    coded = (b[:, 2] == 1) & (b[:, 0] >= 0x10) & (b[:, 0] < 0x10 + len(SLOTS)); slot = np.where(coded, b[:, 0] - 0x10, 0); k = np.where(coded, (b[:, 1] - 128) / 100, 0)
    base = np.array(col); base[coded, :3] = .5; base[:, 3] = 1 + k; ob_codes[ob.name] = (slot, np.array(base)); base[:, 3] = 1; ca.data.foreach_set("color", base.ravel())

GROUPS = {"people_body": (tops, outers, sleeves, legs, shoes), "people_head": (heads, hairs), "people_gear": (hats, glasses, gear), "people_food": (food,)}
if __name__ == "__main__":
    for name in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else GROUPS:
        reset(); PARTS.clear()
        for fn in GROUPS[name]: fn()
        for ob in PARTS.values(): decode_paint(ob)
        for ob in PARTS.values(): bake_ao([ob], dist=.12, strength=.42, rays=10, occluders=[ob])
        for ob in PARTS.values(): encode(ob)
        if name != "people_food":
            ao = rig()
            for ob in PARTS.values(): ob.parent = ao; m = ob.modifiers.new("arm", "ARMATURE"); m.object = ao
        m = material("Clay")
        for ob in PARTS.values(): ob.data.materials.clear(); ob.data.materials.append(m)
        print(f"[{name}] parts={len(PARTS)} tris={sum(tris(o) for o in PARTS.values())}"); print("[sizes] " + " ".join(f"{n}:{tris(o)}" for n, o in PARTS.items()))
        save(name, skins=name != "people_food", report=False)
