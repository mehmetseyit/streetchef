"""Skinned low-poly characters. One mesh + 10 bones each; Godot drives the bones."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from kit import *

CAST = {
 "chef": dict(skin="#E9A178", hair="#3B2516", shirt="#247A73", pants="#3D352E", shoes="#261E1A", apron="#F3EBDD", scarf="#D6402F",
              hat="chef", beard="moustache", sleeves="rolled", hairstyle="short"),
 "traveler": dict(skin="#E6A67C", hair="#5A3820", shirt="#D97824", pants="#3A5675", shoes="#5C3820", beard="full", pack="#9C6E44",
              roll="#8FA8B8", sleeves="rolled", hairstyle="short"),
 "businessman": dict(skin="#DF9B72", hair="#2E1D12", shirt="#F2EFE9", jacket="#46506A", pants="#343B4D", shoes="#261A12", beard="full",
              tie="#B8402F", briefcase="#6B452B", hairstyle="short"),
 "tourist": dict(skin="#F0B490", hair="#8A5630", shirt="#E05A47", pants="#D8B888", shoes="#7A482A", hat="straw", sleeves="short",
              camera=True, hairstyle="short"),
 "student": dict(skin="#C68658", hair="#3B2314", shirt="#EDE6DA", jacket="#6F8F72", pants="#3F6080", shoes="#E8E2D8", pack="#C8593A",
              hairstyle="long"),
 "ped_man": dict(skin="#9C6644", hair="#241812", shirt="#F5EFE6", jacket="#3F749A", pants="#465668", shoes="#33271F", hairstyle="curly"),
 "ped_woman": dict(skin="#EDB08C", hair="#E0AE4E", shirt="#F2C95E", jacket="#C9925E", pants="#C2504A", shoes="#8A4A30", skirt=True, hairstyle="bob"),
}
HIP, KNEE, SHOULDER, ELBOW, HEAD = 0.74, 0.40, 1.185, 0.945, 1.29   # joint heights
HX, SX = 0.080, 0.183

def weigh(ob, fn):
    """fn(co) -> {bone: weight}"""
    for v in ob.data.vertices:
        for b, w in fn(v.co).items():
            if w > 0.001:
                g = ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)
                g.add([v.index], w, "REPLACE")
    return ob

def blend(z, lo, hi, below, above):
    t = min(1, max(0, (z - lo) / (hi - lo))); t = t * t * (3 - 2 * t)
    return {below: 1 - t, above: t}

def build(name, c):
    reset()
    P = []
    skin, shirt, pants = c["skin"], c["shirt"], c["pants"]
    torso_w = lambda co: blend(co.z, 0.78, 0.98, "hips", "spine")
    rigid = lambda b: (lambda co: {b: 1.0})
    belt = shade(c["shoes"], -0.1)
    # -- torso: one continuous loft, colour changes per band
    def ring(z, rx, ry, col=None, dy=0.0): return ((0, dy, z), rx, ry, col)
    T = [ring(.665, .055, .045, pants), ring(.685, .118, .088, pants), ring(.76, .150, .112, pants), ring(.815, .145, .108, belt),
         ring(.848, .144, .108, shirt), ring(.90, .143, .108, shirt), ring(1.00, .156, .116, shirt), ring(1.10, .168, .114, shirt),
         ring(1.17, .163, .102, shirt), ring(1.215, .125, .084, shirt), ring(1.24, .076, .066, skin), ring(1.262, .055, .055, skin), ring(1.335, .053, .053, skin)]
    P.append(weigh(loft(T, 14, shirt), torso_w))
    grow = lambda g, z0, z1, col, a, extra=None: [((0, r[0][1], r[0][2]), r[1] + g, r[2] + g, col, a if not callable(a) else a(r[0][2])) for r in T if z0 <= r[0][2] <= z1]
    if c.get("jacket"):
        j = c["jacket"]
        # open-fronted shell: loft centred on the back so the gap faces -Y
        R = [((0, 0, .775), .168, .130, j, 158)] + [((0, 0, r[0][2]), r[1] + .010, r[2] + .012, j, 160 if r[0][2] < 1.05 else 152) for r in T if .84 < r[0][2] < 1.23] + [((0, .006, 1.252), .074, .070, j, 146)]
        P.append(weigh(loft(R, 14, j, solid=.012, centre=180), torso_w))
        for s in (-1, 1):  # lapels
            P.append(weigh(extrude([(0, 0), (.034, .055), (.030, .150), (-.004, .160)] if s > 0 else [(0, 0), (.004, .160), (-.030, .150), (-.034, .055)], .012,
                     (s * .038, -.128, 1.055), shade(j, -.14), rot=(-7, 0, 0), bevel=.003), rigid("spine")))
    if c.get("tie"):
        P.append(weigh(extrude([(-.012, .20), (.012, .20), (.022, .035), (0, .0), (-.022, .035)], .010, (0, -.119, .985), c["tie"], rot=(-4, 0, 0), bevel=.002), rigid("spine")))
    if c.get("apron"):
        a = c["apron"]
        R = [((0, 0, .50), .172, .152, a, 78), ((0, 0, .70), .168, .134, a, 78), ((0, 0, .80), .160, .123, a, 74), ((0, 0, .90), .156, .122, a, 62), ((0, 0, 1.00), .168, .129, a, 50), ((0, 0, 1.10), .180, .127, a, 38)]
        P.append(weigh(loft(R, 10, a, solid=.010), lambda co: {"hips": 1} if co.z < .8 else torso_w(co)))
        P.append(weigh(loft([((0, 0, .808), .160, .122), ((0, 0, .832), .160, .122)], 14, shade(a, -.12), cap=False), rigid("hips")))
        for s in (-1, 1):
            P.append(weigh(tube([(s * .088, -.120, 1.10), (s * .080, -.098, 1.19), (s * .062, -.030, 1.262)], .009, 5, shade(a, -.12)), rigid("spine")))
        P.append(weigh(box((.12, .014, .075), (0, -.137, .885), shade(a, -.07), bevel=.006, rot=(3, 0, 0)), rigid("spine")))
    if c.get("scarf"):
        sc = c["scarf"]
        P.append(weigh(blob([("s", (0, 0, 1.252), (.086, .080, .026)), ("s", (0, -.082, 1.236), (.024, .016, .022)),
             ("c", (0, -.088, 1.225), (-.030, -.108, 1.165), .013, .018), ("c", (0, -.088, 1.225), (.028, -.108, 1.172), .013, .018)], sc, 170, voxel=.007, smooth=2), rigid("spine")))
    elif not c.get("jacket"):
        P.append(weigh(loft([((0, 0, 1.222), .088, .078), ((0, 0, 1.262), .070, .066), ((0, 0, 1.258), .056, .056)], 12, shade(shirt, -.10), cap=False), rigid("spine")))
    if c.get("pack"):
        k = c["pack"]
        P.append(weigh(blob([("b", (0, .188, 1.02), (.235, .12, .32)), ("s", (0, .195, 1.165), (.112, .070, .05))], k, 200, voxel=.014, smooth=5), rigid("spine")))
        P.append(weigh(box((.18, .045, .13), (0, .262, .945), shade(k, -.16), bevel=.018, seg=1), rigid("spine")))
        P.append(weigh(box((.20, .02, .035), (0, .258, 1.095), shade(k, -.30), bevel=.006), rigid("spine")))
        gr = .026 if c.get("jacket") else .008
        for s in (-1, 1):
            R = [((0, 0, z), rx + gr, ry + gr, None, 7) for z, rx, ry in ((.92, .144, .110), (1.00, .156, .116), (1.10, .168, .114), (1.17, .163, .102), (1.212, .128, .086))]
            P.append(weigh(loft(R, 2, shade(k, -.34), solid=.010, centre=s * 36), torso_w))
        if c.get("roll"):
            P.append(weigh(lathe([(0, -.17), (.052, -.17), (.062, -.155), (.062, .155), (.052, .17), (0, .17)], 12, (0, .185, 1.262), c["roll"], rot=(0, 90, 0)), rigid("spine")))
            for x in (-.085, .085):
                P.append(weigh(lathe([(.0655, -.011), (.0655, .011)], 12, (x, .185, 1.262), shade(k, -.34), rot=(0, 90, 0)), rigid("spine")))
    if c.get("camera"):
        P.append(weigh(box((.085, .035, .058), (0, -.142, 1.0), "#33363B", bevel=.008), rigid("spine")))
        P.append(weigh(cyl(.022, .019, .026, (0, -.170, 1.0), "#1C1E22", 10, rot=(90, 0, 0), mat="Gloss"), rigid("spine")))
        for s in (-1, 1):
            P.append(weigh(tube([(s * .040, -.135, 1.02), (s * .070, -.112, 1.14), (s * .064, -.030, 1.258)], .006, 4, "#5A3A24"), rigid("spine")))
    if c.get("skirt"):
        P.append(weigh(loft([((0, 0, .47), .185, .165, pants), ((0, 0, .62), .168, .140, pants), ((0, 0, .78), .152, .114, pants), ((0, 0, .835), .149, .112, pants)], 14, pants, cap=False), rigid("hips")))
    # -- limbs
    for s, S in ((-1, "R"), (1, "L")):
        x = s * HX
        bare = c.get("skirt")
        lc = skin if bare else pants
        L = [((x, 0, HIP + .03), .040, .050, lc), ((x, 0, HIP - .02), .073, .080, lc), ((x, 0, .60), .073, .080, lc), ((x, 0, .47), .060, .066, lc), ((x, -.004, KNEE), .054, .060, lc),
             ((x, 0, .32), .053, .058, lc), ((x, 0, .20), .049 if bare else .053, .054 if bare else .058, lc), ((x, 0, .095), .040 if bare else .056, .042 if bare else .062, lc)]
        P.append(weigh(loft(L, 10, lc), lambda co, S=S: blend(co.z, KNEE - .05, KNEE + .05, "shin_" + S, "leg_" + S)))
        sh = c["shoes"]
        P.append(weigh(blob([("s", (x, -.075, .040), (.049, .078, .038)), ("s", (x, .018, .052), (.044, .055, .050)), ("c", (x, .012, .06), (x, .016, .115), .040, .040)], sh, 130, voxel=.011, smooth=3), rigid("shin_" + S)))
        sole = [(x + math.sin(a) * (.052 if math.cos(a) > -.2 else .046), -.034 - math.cos(a) * (.122 if math.cos(a) > 0 else .110)) for a in [math.tau * k / 12 for k in range(12)]]
        so = extrude(sole, .024, (0, 0, 0), shade(sh, .55) if name != "chef" else "#4A4038")
        so.data.transform(Matrix.Rotation(math.radians(90), 4, 'X') @ Matrix.Identity(4)); so.data.transform(Matrix.Scale(-1, 4, (0, 1, 0))); so.data.flip_normals()
        z0 = min(v.co.z for v in so.data.vertices); xform(so.data, (0, 0, -z0)); fix_normals(so.data)
        P.append(weigh(so, rigid("shin_" + S)))
        # arm
        slv = c.get("jacket") or shirt
        style = c.get("sleeves", "long")
        fore = skin if style in ("short", "rolled") else slv
        up = lambda z: s * (SX + .010 + (SHOULDER - z) * .10)
        A = [((up(1.225) - s * .030, 0, 1.232), .026, .034, slv), ((up(1.205) - s * .012, 0, 1.215), .050, .054, slv), ((up(SHOULDER), 0, 1.165), .056, .058, slv), ((up(1.08), 0, 1.08), .052, .053, slv),
             ((up(1.02), 0, 1.02), .050, .051, slv)]
        if style == "short":
            A += [((up(1.015), 0, 1.012), .052, .053, slv), ((up(1.01), 0, 1.010), .039, .040, skin)]
        A += [((up(ELBOW), .002, ELBOW), .042 if style != "short" else .038, .043 if style != "short" else .039, slv if style != "short" else skin)]
        if style == "rolled":
            A += [((up(.915), 0, .918), .047, .048, shade(slv, .12)), ((up(.90), 0, .890), .047, .048, shade(slv, .12)), ((up(.90), 0, .888), .036, .037, skin)]
        A += [((up(.84), 0, .84), .038 if style == "long" else .034, .040 if style == "long" else .035, fore)]
        if style == "long":
            A += [((up(.775), 0, .772), .040, .042, shirt if c.get("jacket") else shade(slv, -.1)), ((up(.76), 0, .756), .038, .040, shirt if c.get("jacket") else shade(slv, -.1)), ((up(.76), 0, .755), .026, .028, skin)]
        A += [((up(.745), 0, .742), .025, .028, skin)]
        P.append(weigh(loft(A, 10, slv), lambda co, S=S: blend(co.z, ELBOW - .045, ELBOW + .045, "fore_" + S, "arm_" + S)))
        hx = up(.70)
        H = [("s", (hx, -.002, .705), (.022, .034, .040)), ("c", (hx - s * .006, -.030, .715), (hx - s * .016, -.048, .682), .012, .010)]
        for k in range(4):
            fy = -.024 + k * .0165
            H.append(("c", (hx, fy, .682), (hx - s * .008, fy - .003, .640 + .006 * abs(k - 1.3)), .0100, .0085))
        P.append(weigh(blob(H, skin, 150, voxel=.0062, smooth=2), rigid("fore_" + S)))
        if S == "R" and c.get("briefcase"):
            b = c["briefcase"]
            P.append(weigh(box((.075, .33, .235), (hx, 0, .505), b, bevel=.018), rigid("fore_R")))
            P.append(weigh(box((.079, .334, .016), (hx, 0, .545), shade(b, -.3), bevel=.004), rigid("fore_R")))
            P.append(weigh(tube([(hx, -.055, .622), (hx, -.050, .655), (hx, .050, .655), (hx, .055, .622)], .009, 5, shade(b, -.3)), rigid("fore_R")))
            P.append(weigh(box((.086, .035, .03), (hx, 0, .545), "#E2B44C", bevel=.004, mat="Metal"), rigid("fore_R")))
    # -- head (centre z = 1.47)
    hz = 1.475
    hw = rigid("head")
    P.append(weigh(blob([("s", (0, .004, hz + .012), (.158, .158, .166)), ("s", (0, -.018, hz - .075), (.118, .118, .100)), ("s", (0, -.030, hz - .125), (.066, .070, .050)),
        ("s", (.078, -.085, hz - .052), (.056, .052, .046)), ("s", (-.078, -.085, hz - .052), (.056, .052, .046)),
        ("s", (0, -.166, hz - .024), (.029, .032, .026)), ("s", (.160, .012, hz - .012), (.020, .031, .041)), ("s", (-.160, .012, hz - .012), (.020, .031, .041))], skin, 620, voxel=.0095, smooth=4), hw))
    for s in (-1, 1):
        P.append(weigh(ball(.021, (s * .060, -.145, hz + .026), "#17130F", (1, .55, 1.32), rot=(0, 0, s * 20), segs=10, rings=6, mat="Gloss"), hw))
        P.append(weigh(ball(.0065, (s * .060 + .007, -.1575, hz + .037), "#FFFFFF", (1, .6, 1), segs=6, rings=4, mat="Gloss"), hw))
        P.append(weigh(tube([(s * .032, -.157, hz + .072), (s * .060, -.153, hz + .084), (s * .090, -.134, hz + .074)], .0085, 6, shade(c["hair"], -.1), taper=.75), hw))
    mz = hz - .078
    beard = c.get("beard")
    if beard == "full":
        P.append(weigh(blob([("s", (0, -.022, hz - .080), (.136, .130, .108)), ("s", (0, -.060, hz - .130), (.075, .080, .055)), ("s", (.140, -.010, hz - .015), (.022, .040, .060)), ("s", (-.140, -.010, hz - .015), (.022, .040, .060)),
             ("c", (-.045, -.150, hz - .058), (0, -.160, hz - .048), .013, .017), ("c", (.045, -.150, hz - .058), (0, -.160, hz - .048), .013, .017)], c["hair"], 420, voxel=.009, smooth=2,
             cut=[("s", (0, -.155, hz + .035), (.105, .070, .074)), ("b", (0, .17, hz - .05), (.40, .26, .40)), ("b", (0, 0, hz + .15), (.5, .5, .22))]), hw))
        P.append(weigh(tube([(-.026, -.1555, mz - .003), (0, -.161, mz - .010), (.026, -.1555, mz - .003)], .0075, 6, "#B5584A"), hw))
    elif beard == "moustache":
        P.append(weigh(blob([("c", (0, -.158, hz - .054), (s * .052, -.138, hz - .064), .017, .010) for s in (-1, 1)], c["hair"], 110, voxel=.006, smooth=2), hw))
        P.append(weigh(tube([(-.024, -.137, mz - .012), (0, -.143, mz - .020), (.024, -.137, mz - .012)], .0062, 6, "#8C3B30"), hw))
    else:
        P.append(weigh(tube([(-.036, -.137, mz), (-.018, -.1435, mz - .011), (0, -.146, mz - .015), (.018, -.1435, mz - .011), (.036, -.137, mz)], .0062, 6, "#8C3B30"), hw))
    # -- hair
    h = c["hair"]; st = c["hairstyle"]; hat = c.get("hat")
    face = [("s", (0, -.150, hz - .045), (.128, .115, .135)), ("b", (0, -.10, hz - .16), (.50, .24, .22))]
    if st in ("short", "curly"):
        H = [("s", (0, .016, hz + .026), (.172, .172, .172)), ("s", (0, .060, hz - .05), (.140, .118, .110))]
        if not hat:
            H += [("s", (-.045, -.105, hz + .125), (.095, .065, .050), (18, -14, 0)), ("s", (.050, -.095, hz + .135), (.090, .066, .046), (18, 12, 0)), ("s", (0, .0, hz + .165), (.110, .110, .048))]
        if st == "curly":
            rng = np.random.default_rng(5)
            for k in range(34):
                d = rng.normal(size=3); d /= np.linalg.norm(d)
                if d[2] < -.25 or (d[1] < -.55 and d[2] < .45): continue
                H.append(("s", (d[0] * .165, .016 + d[1] * .165, hz + .035 + d[2] * .170), .042))
        cut = face + [("b", (0, 0, hz - .20), (.5, .5, .16)), ("s", (.178, -.018, hz - .020), (.030, .052, .055)), ("s", (-.178, -.018, hz - .020), (.030, .052, .055))]
        if hat: cut.append(("b", (0, 0, hz + .24), (.6, .6, .26)))
        P.append(weigh(blob(H, h, 460 if st == "curly" else 360, voxel=.0105, smooth=2 if st == "curly" else 5, cut=cut), hw))
    else:
        long = st == "long"
        H = [("s", (0, .018, hz + .026), (.178, .174, .174)), ("s", (0, .060, hz - .06), (.158, .120, .130)),
             ("c", (.140, .010, hz + .02), (.150, .010, hz - (.21 if long else .115)), .050, .034), ("c", (-.140, .010, hz + .02), (-.150, .010, hz - (.21 if long else .115)), .050, .034),
             ("c", (0, .110, hz), (0, .095, hz - (.24 if long else .13)), .085, .060), ("c", (.085, .085, hz), (.090, .080, hz - (.23 if long else .13)), .075, .050), ("c", (-.085, .085, hz), (-.090, .080, hz - (.23 if long else .13)), .075, .050),
             ("s", (-.060, -.115, hz + .110), (.090, .055, .045), (20, -28, 0)), ("s", (.075, -.105, hz + .115), (.070, .055, .045), (20, 30, 0))]
        P.append(weigh(blob(H, h, 560, voxel=.0105, smooth=5, cut=[("s", (0, -.150, hz - .040), (.112, .120, .130)), ("b", (0, -.13, hz - .19), (.21, .20, .24))]), hw))
    if hat == "chef":
        P.append(weigh(lathe([(.166, .088), (.170, .092), (.172, .150), (.168, .156)], 16, (0, .008, hz), "#EFE8DB", cols=["#EFE8DB"] * 3), hw))
        P.append(weigh(blob([("s", (0, .008, hz + .215), (.185, .185, .072))] + [("s", (math.sin(a) * .125, .008 - math.cos(a) * .125, hz + .215), (.075, .075, .066)) for a in [math.tau * k / 7 for k in range(7)]] + [("s", (0, .008, hz + .165), (.150, .150, .035))], "#F6F0E4", 340, voxel=.013, smooth=3), hw))
    elif hat == "straw":
        st_c = "#E8C882"
        P.append(weigh(lathe([(.150, .078), (.285, .066), (.292, .074), (.285, .082), (.168, .098), (.166, .135), (.158, .190), (.120, .212), (0, .216)], 18, (0, .010, hz), st_c, rot=(4, 0, 0),
                     cols=[shade(st_c, -.25), st_c, st_c, st_c, "#8C3B30", st_c, st_c, st_c]), hw))
    ob = join("Body", P)
    fix_missing(ob)
    gi = ob.vertex_groups["head"].index  # slightly larger head: friendlier, reads better at distance
    for v in ob.data.vertices:
        if any(g.group == gi for g in v.groups):
            v.co = Vector((0, 0, HEAD)) + (v.co - Vector((0, 0, HEAD))) * 1.13
    bake_ao([ob], dist=.16, strength=.45)
    # -- armature: every bone points straight up so its rest rotation is identity in Godot
    arm = bpy.data.armatures.new("Rig"); ao = bpy.data.objects.new("Rig", arm); bpy.context.collection.objects.link(ao)
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    def bone(n, head, parent=None):
        b = arm.edit_bones.new(n); b.head = head; b.tail = (head[0], head[1], head[2] + .1); b.roll = 0
        if parent: b.parent = arm.edit_bones[parent]
    bone("hips", (0, 0, HIP)); bone("spine", (0, 0, .86), "hips"); bone("head", (0, 0, HEAD), "spine")
    for s, S in ((-1, "R"), (1, "L")):
        bone("arm_" + S, (s * SX, 0, SHOULDER), "spine"); bone("fore_" + S, (s * (SX + .034), 0, ELBOW), "arm_" + S)
        bone("leg_" + S, (s * HX, 0, HIP), "hips"); bone("shin_" + S, (s * HX, 0, KNEE), "leg_" + S)
    bpy.ops.object.mode_set(mode="OBJECT")
    ob.parent = ao
    m = ob.modifiers.new("arm", "ARMATURE"); m.object = ao
    save(name, skins=True)

def fix_missing(ob):
    for v in ob.data.vertices:
        if not v.groups:
            (ob.vertex_groups.get("spine") or ob.vertex_groups.new(name="spine")).add([v.index], 1.0, "REPLACE")

if __name__ == "__main__":
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(CAST)
    for n in want:
        build(n, CAST[n])
