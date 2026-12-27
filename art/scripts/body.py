"""The human body behind every person, made from the MakeHuman base mesh and shape targets (CC0).

cage() reduces the body to a light mesh and measures how every point of it moves for each way a body
can vary (SHAPES). Clothes, hair and accessories are tied to points of this cage, so everything follows
the figure. Joints are extra points at the end of the cage and move along, too.
Units are metres, Blender axes: Z up, facing -Y.
"""
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
D = np.load(os.path.join(ROOT, "art", "source", "makehuman.npz"))
V0, FACES, GROUP, GROUPS = D["verts"], D["faces"], D["group"], [str(g) for g in D["groups"]]
_ti, _td, _ts = D["t_index"], D["t_delta"], D["t_start"]
TARGETS = {str(n): i for i, n in enumerate(D["t_names"])}
def faces_of(name): return FACES[GROUP == GROUPS.index(name)]
def joint(name): return np.unique(faces_of("joint-" + name))

# --- shapes ---------------------------------------------------------------------------------
def add(P, name, w):
    i = TARGETS[name]; a, b = _ts[i], _ts[i + 1]
    P[_ti[a:b]] += _td[a:b] * (w * 1e-3)
def split(x, names): # 0..1 becomes the weights of minimum, average and maximum; beyond 1 it goes on
    if x <= .5: return {names[0]: 1 - 2 * x, names[1]: 2 * x}
    return {names[1]: 2 - 2 * x, names[2]: 2 * x - 1}
def human(female=.5, age="young", weight=.5, muscle=.5, race="caucasian", cup=.5, firm=.75, ideal=0.0, extra=()):
    P = V0.astype(np.float64).copy()
    for sex, sw in (("female", female), ("male", 1 - female)):
        if not sw: continue
        add(P, "macrodetails/%s-%s-%s" % (race, sex, age), sw)
        for m, mw in split(muscle, ("minmuscle", "averagemuscle", "maxmuscle")).items():
            for w, ww in split(weight, ("minweight", "averageweight", "maxweight")).items():
                add(P, "macrodetails/universal-%s-%s-%s-%s" % (sex, age, m, w), sw * mw * ww)
        if ideal: add(P, "macrodetails/proportions/%s-young-averagemuscle-averageweight-idealproportions" % sex, sw * ideal)
    if age == "young":
        for c, cw in split(cup, ("mincup", "averagecup", "maxcup")).items():
            for f, fw in split(firm, ("minfirmness", "averagefirmness", "maxfirmness")).items():
                for w, ww in split(weight, ("minweight", "averageweight", "maxweight")).items():
                    n = "breast/female-young-averagemuscle-%s-%s-%s" % (w, c, f)
                    if n in TARGETS: add(P, n, female * cw * fw * ww)
    for k, w in extra:
        for n in ([k] if k in TARGETS else [k.replace("~", s) for s in "lr"]): add(P, n, w)
    P[:, 1] -= P[joint("ground"), 1].mean(); soften(P)
    return np.c_[P[:, 0], -P[:, 2], P[:, 1]] / 10

def soften(P):
    """People here always wear clothes: a smooth chest lets cloth lie well."""
    global _soft
    if _soft is None:
        B_ = faces_of("body"); q = B_[B_[:, 3] >= 0]; E = np.concatenate([q[:, [0, 1]], q[:, [1, 2]], q[:, [2, 3]], q[:, [3, 0]]]); E = np.unique(np.sort(E, 1), axis=0); W = np.zeros(len(V0))
        for b in ("breast.L", "breast.R"):
            tip = V0[8451 if b.endswith("L") else np.argmin(np.linalg.norm(V0 - V0[8451] * [-1, 1, 1], axis=1))]; W = np.maximum(W, np.clip(1.6 - np.linalg.norm(V0 - tip, axis=1) / .42, 0, 1))
        _soft = (E, W, np.bincount(E.ravel(), minlength=len(V0)))
    E, W, n = _soft
    for _ in range(36):
        S = np.zeros_like(P); np.add.at(S, E[:, 0], P[E[:, 1]]); np.add.at(S, E[:, 1], P[E[:, 0]]); i = n > 0; P[i] += (S[i] / n[i, None] - P[i]) * (W[i] * .8)[:, None]
    return P
_soft = None

F = dict(female=1.0); M = dict(female=0.0)
def faces_only(*targets): return ("neutral", dict(extra=targets))
## name: (compared with, body). The game adds these up: base + weight * (body - compared with)
SHAPES = {
 "female": ("neutral", F), "male": ("neutral", M),
 "f_heavy": ("female", dict(F, weight=1.0, muscle=.4)), "f_thin": ("female", dict(F, weight=0.0)), "f_muscle": ("female", dict(F, muscle=1.0)), "f_soft": ("female", dict(F, muscle=0.0)),
 "f_bust": ("female", dict(F, cup=1.0)), "f_flat": ("female", dict(F, cup=0.0)), "f_ideal": ("female", dict(F, ideal=1.0)), "f_hourglass": ("female", dict(F, extra=[("bodyshapes/bodyshapes-elvs-fem-neat-hourglass", 1.0)])),
 "f_pear": ("female", dict(F, extra=[("bodyshapes/bodyshapes-elvs-fem-triangle", 1.0)])), "f_old": ("female", dict(F, age="old")),
 "m_heavy": ("male", dict(M, weight=1.0, muscle=.4)), "m_thin": ("male", dict(M, weight=0.0)), "m_muscle": ("male", dict(M, muscle=1.0)), "m_soft": ("male", dict(M, muscle=0.0)),
 "m_ideal": ("male", dict(M, ideal=1.0)), "m_vshape": ("male", dict(M, extra=[("torso/torso-vshape-incr", 1.0)])), "m_belly": ("male", dict(M, extra=[("bodyshapes/bodyshapes-elvs-man-apple", 1.0)])), "m_old": ("male", dict(M, age="old")),
 "seat": ("neutral", dict(extra=[("buttocks/buttocks-volume-incr", 1.0)])), "child": ("neutral", dict(age="child")),
 "african_f": ("female", dict(F, race="african")), "african_m": ("male", dict(M, race="african")), "asian_f": ("female", dict(F, race="asian")), "asian_m": ("male", dict(M, race="asian")),
 "nose_wide": faces_only(("nose/nose-nostrils-width-incr", .6), ("nose/nose-scale-horiz-incr", .8), ("nose/nose-point-width-incr", .6)), "nose_long": faces_only(("nose/nose-scale-vert-incr", .8), ("nose/nose-scale-depth-incr", .6)),
 "nose_up": faces_only(("nose/nose-point-up", .8), ("nose/nose-curve-concave", .6)), "nose_hump": faces_only(("nose/nose-hump-incr", .9), ("nose/nose-greek-incr", .4)),
 "lips_full": faces_only(("mouth/mouth-upperlip-volume-incr", .8), ("mouth/mouth-lowerlip-volume-incr", .8), ("mouth/mouth-upperlip-height-incr", .6), ("mouth/mouth-lowerlip-height-incr", .5), ("mouth/mouth-cupidsbow-incr", .4)),
 "mouth_wide": faces_only(("mouth/mouth-scale-horiz-incr", .8)), "eyes_big": faces_only(("eyes/~-eye-scale-incr", .8), ("eyes/~-eye-height2-incr", .5)), "eyes_slant": faces_only(("eyes/~-eye-corner1-up", .8)),
 "jaw_wide": faces_only(("chin/chin-width-incr", .6), ("chin/chin-bones-incr", .8)), "chin_long": faces_only(("chin/chin-height-incr", .7), ("chin/chin-prominent-incr", .5)),
 "cheekbones": faces_only(("cheek/~-cheek-bones-incr", .9), ("cheek/~-cheek-volume-decr", .5)), "face_fat": faces_only(("head/head-fat-incr", 1.0), ("neck/neck-double-incr", .4)),
 "face_round": faces_only(("head/head-round", .9)), "face_oval": faces_only(("head/head-oval", .9)), "face_square": faces_only(("head/head-square", .9)), "brow_low": faces_only(("eyebrows/eyebrows-trans-down", .8), ("eyebrows/eyebrows-angle-down", .5)),
}
NAMES = list(SHAPES)

# --- skeleton -------------------------------------------------------------------------------
## name: (parent, joint cube of the base mesh, MakeHuman bones whose skin it moves). The face follows shape targets.
BONES = {
 "hips": (None, "pelvis", "root pelvis.L pelvis.R"), "spine": ("hips", "spine-3", "spine05 spine04"), "chest": ("spine", "spine-2", "spine03 spine02 spine01 breast.L breast.R"),
 "neck": ("chest", "neck", "neck01 neck02 neck03"), "head": ("neck", "head", "head levator05.L levator05.R levator06.L levator06.R oculi01.L oculi01.R orbicularis03.L orbicularis03.R orbicularis04.L orbicularis04.R oris01 oris03.L oris03.R risorius03.L risorius03.R special04 special05.L special05.R eye.L eye.R"),
 "jaw": ("head", "jaw", "jaw oris05 oris07.L oris07.R tongue00 tongue01 tongue02 tongue03 tongue04 tongue05.L tongue05.R tongue06.L tongue06.R tongue07.L tongue07.R"),
}
for S, s in (("L", "l"), ("R", "r")):
    for b in ("eye", "lid", "brow", "smile"): BONES["%s_%s" % (b, S)] = ("head", s + "-eye", "")
for S, s in (("L", "l"), ("R", "r")):
    j = lambda t: " ".join("%s.%s" % (x, S) for x in t.split())
    BONES.update({"shoulder_" + S: ("chest", s + "-clavicle", j("clavicle shoulder01")), "arm_" + S: ("shoulder_" + S, s + "-shoulder", j("upperarm01 upperarm02")), "fore_" + S: ("arm_" + S, s + "-elbow", j("lowerarm01 lowerarm02")),
      "hand_" + S: ("fore_" + S, s + "-hand", j("wrist metacarpal1 metacarpal2 metacarpal3 metacarpal4")), "thumb_" + S: ("hand_" + S, s + "-finger-1-1", j("finger1-1")), "thumb2_" + S: ("thumb_" + S, s + "-finger-1-2", j("finger1-2 finger1-3")),
      "index_" + S: ("hand_" + S, s + "-finger-2-1", j("finger2-1")), "index2_" + S: ("index_" + S, s + "-finger-2-2", j("finger2-2 finger2-3")), "middle_" + S: ("hand_" + S, s + "-finger-3-1", j("finger3-1")), "middle2_" + S: ("middle_" + S, s + "-finger-3-2", j("finger3-2 finger3-3")),
      "ring_" + S: ("hand_" + S, s + "-finger-4-1", j("finger4-1 finger5-1")), "ring2_" + S: ("ring_" + S, s + "-finger-4-2", j("finger4-2 finger4-3 finger5-2 finger5-3"))})
for S, s in (("L", "l"), ("R", "r")):
    j = lambda t: " ".join("%s.%s" % (x, S) for x in t.split())
    toes = " ".join("toe%d-%d.%s" % (a, b, S) for a in range(1, 6) for b in range(1, 4) if not (a == 1 and b == 3))
    BONES.update({"thigh_" + S: ("hips", s + "-upper-leg", j("upperleg01 upperleg02")), "shin_" + S: ("thigh_" + S, s + "-knee", j("lowerleg01 lowerleg02")), "foot_" + S: ("shin_" + S, s + "-ankle", j("foot")), "toes_" + S: ("foot_" + S, s + "-foot-1", toes)})
BONE = {b: i for i, b in enumerate(BONES)}
## Extra points measured on every body: name -> vertices of the base mesh
MARKS = {"mouth": "mouth", "finger_L": "l-finger-3-4", "finger_R": "r-finger-3-4", "crown": "head-2", "tip_L": "l-foot-2", "tip_R": "r-foot-2"}

def delta_size(names):
    d = np.zeros(len(V0))
    for n in names:
        i = TARGETS[n]; a, b = _ts[i], _ts[i + 1]; v = np.linalg.norm(_td[a:b], axis=1) * 1e-3; np.maximum.at(d, _ti[a:b], v)
    return d

def weights_hi():
    W = np.zeros((len(V0), len(BONES))); have = {str(b): i for i, b in enumerate(D["w_bones"])}
    for b, (_, _, mh) in BONES.items():
        for m in mh.split():
            i = have[m]; a, e = D["w_start"][i], D["w_start"][i + 1]; np.add.at(W[:, BONE[b]], D["w_index"][a:e], D["w_value"][a:e])
    W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    # Lids, brows and the corners of the mouth: as much as the matching expression moves the skin
    for S, s in (("L", "left"), ("R", "right")):
        side = V0[:, 0] > 0 if S == "L" else V0[:, 0] < 0
        for b, d in (("lid", delta_size(["expression/units/caucasian/eye-%s-closure" % s])), ("brow", delta_size(["expression/units/caucasian/eyebrows-%s-up" % s])), ("smile", delta_size(["expression/units/caucasian/mouth-corner-puller"]) * side)):
            if b == "lid": # only the upper lid, down to its rim
                eye = V0[joint(s[0] + "-eye")].mean(0); d = d * (V0[:, 1] > eye[1] - .035)
            f = np.clip(d / d.max(), 0, 1); W *= (1 - f)[:, None]; W[:, BONE[b + "_" + S]] += f
    for S, s in (("L", "l"), ("R", "r")):
        i = np.unique(faces_of("helper-%s-eye" % s)); W[i] = 0; W[i, BONE["eye_" + S]] = 1
        for k in (1, 2): i = np.unique(faces_of("helper-%s-eyelashes-%d" % (s, k))); W[i] = 0; W[i, BONE["lid_" + S if V0[i, 1].mean() > V0[joint(s + "-eye")].mean(0)[1] else "head"]] = 1
    i = np.unique(faces_of("helper-upper-teeth")); W[i] = 0; W[i, BONE["head"]] = 1
    return W

# --- the light body -------------------------------------------------------------------------
def tris(F): F = np.asarray(F); q = F[F[:, 3] >= 0]; return np.concatenate([F[:, :3], q[:, [0, 2, 3]]])
def cage(tris_wanted=8400):
    """Returns a dict: base points, triangles, regions, shape changes, weights, joints."""
    N = human(); W = weights_hi(); B = faces_of("body")
    used = np.unique(B); used = used[used >= 0]; back = -np.ones(len(V0), int); back[used] = np.arange(len(used))
    me = bpy.data.meshes.new("cage"); me.from_pydata(N[used].tolist(), [], [[int(back[i]) for i in f if i >= 0] for f in B])
    ob = bpy.data.objects.new("cage", me); bpy.context.collection.objects.link(ob)
    # Where detail matters: face and hands a lot, body less, back of the head and toes least
    head = W[used][:, [BONE[b] for b in BONES if b in ("head", "jaw") or b[:3] in ("lid", "bro", "smi")]].sum(1); P = N[used]
    eye = N[joint("l-eye")].mean(0); hand = W[used][:, [i for b, i in BONE.items() if b.split("_")[0].rstrip("2") in ("hand", "thumb", "index", "middle", "ring")]].sum(1)
    toe = W[used][:, [BONE["toes_L"], BONE["toes_R"]]].sum(1)
    ear = head * np.clip((np.abs(P[:, 0]) - .066) / .008, 0, 1) * (np.abs(P[:, 2] - eye[2] + .015) < .05); face = head * np.clip((.045 - (P[:, 1] - eye[1])) / .03, 0, 1) * np.clip((eye[2] + .055 - P[:, 2]) / .02, 0, 1)
    near_eye = np.exp(-(np.linalg.norm((np.abs(P[:, [0]]) - eye[0]), axis=1) ** 2 + (P[:, 2] - eye[2]) ** 2) / .018 ** 2) * face; m = N[joint("mouth")].mean(0)
    near_mouth = np.exp(-((P[:, 0] / 1.3) ** 2 + (P[:, 2] - m[2]) ** 2) / .020 ** 2) * face
    drop = np.clip(.80 - .62 * np.maximum(face, ear * .8) - .16 * np.maximum(near_eye, near_mouth) - .10 * hand + .2 * toe, .01, 1)
    g = ob.vertex_groups.new(name="drop")
    for i, w in enumerate(drop): g.add([i], float(w), "REPLACE")
    mod = ob.modifiers.new("d", "DECIMATE"); mod.ratio = tris_wanted / (2 * len(B)); mod.vertex_group = "drop"; mod.vertex_group_factor = 8.0; mod.use_symmetry = True; mod.symmetry_axis = "X"; mod.use_collapse_triangulate = True
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data; Q = np.array([v.co for v in ev.vertices]); T = np.array([list(p.vertices) for p in ev.polygons])
    # Every light point lies on a triangle of the full body and moves with it
    HT = tris(B); bvh = BVHTree.FromPolygons(N.tolist(), HT.tolist()); idx = np.zeros((len(Q), 3), int); bar = np.zeros((len(Q), 3))
    for k, q in enumerate(Q):
        loc, _, i, _ = bvh.find_nearest(Vector(q)); a, b, c = N[HT[i]]; v0, v1, v2 = b - a, c - a, np.array(loc) - a
        d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1; dn = max(d00 * d11 - d01 * d01, 1e-18); y = (d11 * d20 - d01 * d21) / dn; z = (d00 * d21 - d01 * d20) / dn; idx[k] = HT[i]; bar[k] = 1 - y - z, y, z
    take = lambda A: (A[idx] * bar[:, :, None]).sum(1)
    # Eyes, lashes and teeth keep all their points; then the joints
    parts = {"skin": T}; hi = []; n = len(Q)
    for name, groups in (("eyes", ("helper-l-eye", "helper-r-eye")), ("lashes", ("helper-l-eyelashes-1", "helper-l-eyelashes-2", "helper-r-eyelashes-1", "helper-r-eyelashes-2")), ("teeth", ("helper-upper-teeth",))):
        f = tris(np.concatenate([faces_of(g_) for g_ in groups])); u = np.unique(f); bk = -np.ones(len(V0), int); bk[u] = np.arange(len(u)) + n + len(hi); parts[name] = bk[f]; hi += u.tolist()
    marks = [joint(v[1]) for v in BONES.values()] + [joint(v) for v in MARKS.values()]
    lips = np.maximum(*(delta_size(["mouth/mouth-%slip-volume-incr" % q]) / delta_size(["mouth/mouth-%slip-volume-incr" % q]).max() for q in ("upper", "lower"))); marks.append(np.flatnonzero(lips > .6))
    everything = lambda A: np.concatenate([take(A), A[hi], np.array([A[m_].mean(0) for m_ in marks])])
    bodies = {"neutral": N}; deltas = []
    for name, (ref, kw) in SHAPES.items():
        P = human(**kw); bodies[name] = P; deltas.append(everything(P) - everything(bodies[ref]))
    bpy.data.objects.remove(ob)
    # Reducing leaves small creases on the chest: smooth it once more, for every shape alike
    base, deltas = everything(N), np.array(deltas); E = np.concatenate([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]); many = np.maximum(np.bincount(E.ravel(), minlength=n), 1)[:, None]; mask = take(_soft[1][:, None])[:, 0]; mask = np.clip(mask * 1.2, 0, 1)[:, None] * .6
    for A in (base, *deltas):
        for _ in range(14): S = np.zeros((n, 3)); np.add.at(S, E[:, 0], A[E[:, 1]]); np.add.at(S, E[:, 1], A[E[:, 0]]); A[:n] += (S / many - A[:n]) * mask
    # Even transitions between the bones of trunk, arms and legs, so waistbands and hems stay straight in every pose
    w = everything(W)[:n + len(hi)]; soft = 1 - np.clip(w[:n, [i for b, i in BONE.items() if b.split("_")[0].rstrip("2") in ("head", "jaw", "lid", "brow", "smile", "eye", "thumb", "index", "middle", "ring")]].sum(1, keepdims=True) * 8, 0, 1)
    for _ in range(10): S = np.zeros((n, w.shape[1])); np.add.at(S, E[:, 0], w[E[:, 1]]); np.add.at(S, E[:, 1], w[E[:, 0]]); w[:n] += (S / many - w[:n]) * soft * .6
    return {"base": base, "parts": parts, "count": n + len(hi), "deltas": deltas, "weights": w, "hi": N, "hi_tris": HT, "hi_weights": W, "hi_lips": lips,
            "joints": {b: n + len(hi) + i for i, b in enumerate(list(BONES) + list(MARKS) + ["lips"])}}

def body_of(c, **weights):
    """The cage for a given mix of shapes."""
    return c["base"] + sum(w * c["deltas"][NAMES.index(k)] for k, w in weights.items())
