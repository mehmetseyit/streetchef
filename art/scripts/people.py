"""Everybody in the street. Builds the body, faces, clothes, hair and accessories and hands them to Godot.

  blender ... -P people.py -- cage       the reduced body, first: the steps below share it -> /tmp cache
  blender ... -P people.py -- f|m        clothes, hair and accessories for one figure   -> /tmp cache
  blender ... -P people.py -- body       cage, shapes, skin, eyes, face paint, food      -> /tmp cache
  tools/pack_people.gd                   packs the cache into assets/people/people.res
"""
import sys, os, math, json, time, pickle; sys.path.insert(0, os.path.dirname(__file__))
import bpy; bpy.ops.wm.read_factory_settings(use_empty=True)
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import body as B

CACHE = os.environ.get("PEOPLE_CACHE", "/tmp/street_people"); os.makedirs(CACHE, exist_ok=True)
AXIS_Y, EYE_Z, LOW, HIGH, WIDE = None, None, .150, .110, 1.9    # the face is painted on a cylinder round the head
def load_cage(): return pickle.load(open(os.path.join(CACHE, "cage.pkl"), "rb"))   # reducing twice may number the points differently
class Out:
    """Arrays in one file, described by a JSON index."""
    def __init__(self, name): self.f = open(os.path.join(CACHE, name + ".bin"), "wb"); self.index = {}; self.name = name
    def put(self, key, **arrays):
        e = {}
        for k, a in arrays.items():
            if isinstance(a, np.ndarray): a = np.ascontiguousarray(a, np.float32 if a.dtype.kind == "f" else np.int32); e[k] = ["f" if a.dtype.kind == "f" else "i", self.f.tell(), int(a.size)]; self.f.write(a.tobytes())
            else: e[k] = a
        self.index[key] = e
    def close(self): self.f.close(); json.dump(self.index, open(os.path.join(CACHE, self.name + ".json"), "w"))
godot = lambda X: np.c_[X[:, 0], X[:, 2], -X[:, 1]]   # Z up, facing -Y  ->  Y up, facing +Z

RAYS = np.array([[math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z] for k in range(14) for z, a in [((k + .5) / 14, k * 2.399963)]])
def occlusion(X, N, bvh, reach, power=1.0, near=.0):
    out = np.ones(len(X))
    for i, (x, n) in enumerate(zip(X, N)):
        t = np.cross(n, [0, 0, 1] if abs(n[2]) < .9 else [1, 0, 0]); t /= max(np.linalg.norm(t), 1e-9); D = RAYS[:, :1] * t + RAYS[:, 1:2] * np.cross(n, t) + RAYS[:, 2:] * n; o = Vector(x + n * .0012); h = 0
        for d in D:
            r = bvh.ray_cast(o, Vector(d), reach)
            if r[0] and r[3] > near: h += 1 - r[3] / reach
        out[i] = 1 - h / len(D) * power
    return out

def clothes(sex):
    import gear as G, wardrobe as WD, hair as HR, trim as TR; from tailor import Figure; t = time.time(); only = [x for x in os.environ.get("ONLY", "").split(",") if x]
    c = load_cage(); f = Figure(c, **(WD.WOMAN if sex == "f" else WD.MAN))
    for fn in (WD.tops, WD.sleeves, WD.legs, WD.skirts, WD.outers): fn(f, sex)
    for fn in (G.fronts, G.gear) + ((G.hats,) if sex == "f" else ()): fn() # hats, glasses and hair fit every skull
    WD.accessories(f, sex, {n: o for n, o in G.PARTS.items() if n not in ("neck_tie", "neck_bowtie", "neck_scarf", "neck_kerchief", "neck_beads", "neck_chain", "neck_stethoscope", "neck_lanyard")}); TR.details(f, sex); TR.shoes(f, sex)
    if sex == "f": TR.glasses(f, sex)
    else: HR.beards(f)
    if sex == "f": HR.all_styles(f, sex); hijab(f, sex, WD, HR)
    body = f.P[:f.n]; out = Out("clothes_" + sex); tri = 0; ao = not os.environ.get("NO_AO")
    for (name, _), p in WD.PARTS.items():
        X, N, I = p["rest"], p["normal"], p["index"]; shade = p["shade"]
        if ao:
            hidden = np.isin(f.T, p["covers"]).all(1); T = np.concatenate([f.T[~hidden], I + f.n]); bvh = BVHTree.FromPolygons(np.concatenate([body, X]).tolist(), T.tolist()); shade = shade * occlusion(X, N, bvh, .11, .75 if name.startswith("hair") else .60 if name[:3] in ("top", "sle") else .9, .009)
        tri += len(I); out.put(name, ref=p["ref"].ravel(), refw=p["refw"].ravel(), off=godot(p["off"]).ravel(), normal=godot(N).ravel(), slot=p["slot"], shade=shade, color=p["color"].ravel() if (p["slot"] == 0).any() else np.zeros(0), bones=p["bones"].ravel(), weights=p["weights"].ravel(), index=I[:, [0, 2, 1]].ravel(), covers=np.array(p["covers"], int), layer=float(p["layer"]))
    out.put("figure", heel=TR.HEEL, normals=godot(f.N[:f.n]).ravel())
    out.close(); print("[%s] parts=%d tris=%d sec=%.0f" % (sex, len(WD.PARTS), tri, time.time() - t)); big = sorted(((len(p["index"]), n[0]) for n, p in WD.PARTS.items()), reverse=True)[:8]; print("[largest]", big)

def hijab(f, sex, WD, HR):
    if sex != "f": return
    H = HR.Head(f); m, nn = 36, 16; X = []
    for i in range(nn + 1):
        for j in range(m):
            az = math.tau * j / m; a = abs((az + math.pi) % math.tau - math.pi); edge = float(np.interp(a, [0, .62, .80, .95, 1.4, math.pi], [.62, .50, .10, -.75, -1.05, -1.0])); el = WD.lerp(edge, math.pi / 2, i / nn); p, q = H.at(az, el); o = p - H.c; o /= np.linalg.norm(o); X.append(p + o * (.011 + .010 * WD.sstep(np.array(i / nn), 0, .3) - (.007 if i == 0 else 0)))
    T = [t for i in range(nn) for j in range(m) for a, b, c, d in [(i * m + j, i * m + (j + 1) % m, (i + 1) * m + j, (i + 1) * m + (j + 1) % m)] for t in ([a, b, d], [a, d, c])]; base = len(X); rings = 7 # the scarf round neck and shoulders
    for i in range(rings):
        u = i / (rings - 1); z = WD.lerp(f.neck + .105, f.neck - .055, u)
        for j in range(m):
            az = math.tau * j / m; d = np.array([math.sin(az), -math.cos(az), 0]); r = WD.lerp(.074, .150 - .035 * abs(math.cos(az)), u ** 1.2) + .006 * math.sin(j * 2.1 + i * 1.7); x = np.array([0, H.c[1] + .008 - .012 * (1 - u), z - .020 * u * max(0, -d[1])]) + d * r; x, _, _ = H.out(x, .012); X.append(x)
    T += [t for i in range(rings - 1) for j in range(m) for a, b, c, d in [(base + i * m + j, base + i * m + (j + 1) % m, base + (i + 1) * m + j, base + (i + 1) * m + (j + 1) % m)] for t in ([a, c, d], [a, d, b])]
    X = np.array(X); hd = np.r_[f.head[:f.n] > .4, np.zeros(len(f.P) - f.n, bool)]; W = np.zeros((len(X), len(B.BONE))); low = 1 - WD.sstep(X[:, 2], f.neck + .01, f.neck + .12); W[:, B.BONE["head"]] = 1 - low; W[:, B.BONE["chest"]] = low * .7; W[:, B.BONE["neck"]] = low * .3
    WD.emit("hair_hijab", f, sex, WD.nearest(f, X, hd | (np.arange(len(f.P)) < f.n) & (f.P[:, 2] > f.neck - .05), 5, .03), X, np.array(T), WD.SLOT["HAT"], 1.0, skin=W, covers=set(), layer=3, angle=75)

def body():
    t = time.time(); c = load_cage(); N = c["base"]; J = c["joints"]; n = c["count"]; T = c["parts"]["skin"]; hi, HT = c["hi"], c["hi_tris"]; from tailor import vertex_normals, sstep; HN = vertex_normals(hi, HT)
    eye = (N[J["eye_L"]] + N[J["eye_R"]]) / 2; W = c["hi_weights"]; headb = [B.BONE[b] for b in B.BONES if b in ("head", "jaw") or b[:3] in ("lid", "bro", "smi")]; hw = W[:, headb].sum(1); up = hi[(hw > .5) & (hi[:, 2] > eye[2])]; ay = (up[:, 1].min() + up[:, 1].max()) / 2
    chart = lambda X: np.c_[.5 + np.arctan2(X[:, 0], -(X[:, 1] - ay)) / (2 * WIDE), 1 - (X[:, 2] - (eye[2] - LOW)) / (LOW + HIGH)]
    # --- paint: look at the head from all round and note what each pixel hits
    keep = hw[HT].min(1) > .2; HT2 = HT[keep]; bvh = BVHTree.FromPolygons(hi.tolist(), HT2.tolist()); R, S = 400, 1024; pos = np.zeros((R, R, 3)); lips = np.zeros((R, R)); aoimg = np.ones((R, R)); uh = np.unique(HT2); hao = np.ones(len(hi)); hao[uh] = occlusion(hi[uh], HN[uh], bvh, .05, 1.15)
    for i in range(R):
        z = eye[2] - LOW + (1 - (i + .5) / R) * (LOW + HIGH)
        for j in range(R):
            a = ((j + .5) / R - .5) * 2 * WIDE; d = Vector((math.sin(a), -math.cos(a), 0)); h = bvh.ray_cast(Vector((0, ay, z)) + d * .25, -d, .25)
            if h[0] is None: continue
            q = HT2[h[2]]; A, B_, C = hi[q]; x = np.array(h[0]); v0, v1, v2 = B_ - A, C - A, x - A; d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1; dn = max(d00 * d11 - d01 * d01, 1e-18); y = (d11 * d20 - d01 * d21) / dn; w = (d00 * d21 - d01 * d20) / dn; b = np.array([1 - y - w, y, w]); pos[i, j] = x; lips[i, j] = b @ c["hi_lips"][q]; aoimg[i, j] = b @ hao[q]
    def grow(A): # bilinear to full size
        g = (np.arange(S) + .5) / S * R - .5; i = np.clip(np.floor(g).astype(int), 0, R - 2); f = np.clip(g - i, 0, 1); A = A[i] * (1 - f).reshape(-1, *[1] * (A.ndim - 1)) + A[i + 1] * f.reshape(-1, *[1] * (A.ndim - 1)); return A[:, i] * (1 - f).reshape(1, -1, *[1] * (A.ndim - 2)) + A[:, i + 1] * f.reshape(1, -1, *[1] * (A.ndim - 2))
    P, lips, aoimg = grow(pos), grow(lips), grow(aoimg); x, y, z = np.abs(P[..., 0]), P[..., 1], P[..., 2]; ex, ez = abs(N[J["eye_L"]][0]), eye[2]; mz = N[J["mouth"]][2]; rng = np.random.default_rng(3); noise = rng.random((S, S))
    def stroke(points, X=x, Z=z): # distance to a curve and position along it
        best = np.full(X.shape, 9.0); at = np.zeros(X.shape); pts = np.array(points); k = len(pts) - 1
        for i in range(k): a, b = pts[i], pts[i + 1]; d = b - a; u = np.clip(((X - a[0]) * d[0] + (Z - a[1]) * d[1]) / (d @ d), 0, 1); e = np.hypot(X - a[0] - u * d[0], Z - a[1] - u * d[1]); m = e < best; best = np.where(m, e, best); at = np.where(m, (i + u) / k, at)
        return best, at
    d, u = stroke([(ex - .0155, ez + .0165), (ex - .006, ez + .0205), (ex + .006, ez + .0240), (ex + .014, ez + .0235), (ex + .0225, ez + .0175)]); hairs = .78 + .44 * np.repeat(rng.random((S, S // 3 + 1)), 3, axis=1)[:, :S]; brow = np.clip(1 - d / (.0078 * (1 - .50 * u) * (.55 + .45 * sstep(u, 0, .12))), 0, 1) * hairs
    ec = np.array([ex, N[J["eye_L"]][1], ez]); from mathutils.kdtree import KDTree; near = np.argwhere((np.abs(x - ex) < .030) & (np.abs(z - ez) < .020)); hole = (aoimg < .40) & (np.abs(x - ex) < .020) & (np.abs(z - ez) < .010); rim = np.argwhere(hole) # the opening between the lids
    kd = KDTree(len(rim)); [kd.insert((x[i, j], 0, z[i, j]), k) for k, (i, j) in enumerate(rim)]; kd.balance(); liner = np.zeros((S, S))
    for i, j in near: q, _, e = kd.find((x[i, j], 0, z[i, j])); liner[i, j] = math.exp(-(e / (.0022 if z[i, j] > q[2] - .0003 else .0011)) ** 2) * (1 if z[i, j] > q[2] - .0003 else .6)
    shadow = np.exp(-((x - ex - .002) / .019) ** 2 - ((z - ez - .010) / .0085) ** 2); blush = np.exp(-((x - .043) / .017) ** 2 - ((z - ez + .036) / .013) ** 2)
    jaw = sstep(mz + .016 - z + np.clip(x - .030, 0, .1) * 1.05, -.004, .008) * (1 - np.exp(-(x / .012) ** 2 - ((z - mz + .013) / .006) ** 2) * .5); burn = np.exp(-((np.arctan2(x, -(y - ay)) - 1.18) / .14) ** 2) * sstep(z, mz, mz + .03) * (1 - sstep(z, ez - .012, ez + .012)); beard = np.clip(jaw + burn, 0, 1) * (1 - np.clip(lips * 3, 0, 1)) * (.62 + .60 * noise) * sstep(z, mz - .078, mz - .050) * (1 - sstep(np.arctan2(x, -(y - ay)), 1.24, 1.38))
    line = lambda pts, w: np.exp(-(stroke(pts)[0] / w) ** 2)
    age = np.clip(line([(.0165, ez - .043), (.024, mz + .010), (.030, mz - .010)], .0016) + .7 * line([(ex - .012, ez - .012), (ex + .002, ez - .0165), (ex + .016, ez - .013)], .0016) + .6 * sum(line([(ex + .025, ez + .002), (ex + .036, ez + .002 + k * .009)], .0011) for k in (-1, 0, 1)) + .55 * sum(line([(0, ez + .045 + k * .010), (.022, ez + .047 + k * .010), (.036, ez + .043 + k * .010)], .0012) for k in range(3)), 0, 1)
    def save(name, *ch):
        im = bpy.data.images.new(name, S, S, alpha=True); a = np.stack(ch, -1)[::-1].astype(np.float32); im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"; im.pixels.foreach_set(np.clip(a, 0, 1).ravel()); im.filepath_raw = os.path.join(B.ROOT, "assets", "people", name + ".png"); im.file_format = "PNG"; im.save()
    os.makedirs(os.path.join(B.ROOT, "assets", "people"), exist_ok=True); lm = lips.max(); save("face_a", sstep(lips / lm, .20, .42), brow, liner, np.clip(aoimg, 0, 1)); save("face_b", blush, shadow, beard, age)
    # --- skin, eyes, lashes, teeth
    out = Out("body"); uv = chart(N[:n]); hd = c["weights"][:, headb].sum(1) > .35; face = hd & (uv[:, 0] > .02) & (uv[:, 0] < .98) & (uv[:, 1] > .01) & (uv[:, 1] < .99); uv = np.where(face[:, None], uv, -1.0)
    cn = vertex_normals(N[:n], T); d_ = N[:n] - N[J["mouth"]]; inside = hd & (np.abs(d_[:, 2]) < .030) & (np.abs(d_[:, 0]) < .034) & (N[:n, 1] > N[J["mouth"]][1] + .001) & (N[:n, 1] < N[J["mouth"]][1] + .07); far = np.array([bvh.ray_cast(Vector((0, ay, p[2])) + Vector((p[0], p[1] - ay, 0)).normalized() * .25, -Vector((p[0], p[1] - ay, 0)).normalized(), .25)[3] or 0 for p in N[:n]]); buried = np.hypot(N[:n, 0], N[:n, 1] - ay) < .25 - far - .0035; inside &= buried
    order = c["weights"]; b4 = np.argsort(-order, axis=1)[:, :4]; w4 = np.take_along_axis(order, b4, 1); w4 /= np.maximum(w4.sum(1, keepdims=True), 1e-9)
    E = c["parts"]["eyes"]; ids = np.unique(E); euv = np.full((n, 2), 9.0)
    for s in "LR": e = N[J["eye_" + s]]; m = ids[np.sign(N[ids, 0]) == np.sign(e[0])]; r = np.linalg.norm(N[m] - e, axis=1).max(); q = (N[m] - e) / r; euv[m] = np.where((q[:, 1] < 0)[:, None], np.c_[q[:, 0], q[:, 2]], 9.0)
    L = c["parts"]["lashes"]; upper = np.array([N[t, 2].mean() > ez for t in L]); L = L[upper]; ids = np.unique(L); pull = np.zeros((n, 3))
    for s in "LR": e = N[J["eye_" + s]]; m = ids[np.sign(N[ids, 0]) == np.sign(e[0])]; q = N[m] - e; r = np.linalg.norm(q, axis=1); k = r.min() + (r - r.min()) * .48; pull[m] = q * (k / r)[:, None] - q
    out.put("cage", base=godot(N).ravel(), deltas=godot(c["deltas"].reshape(-1, 3)).ravel(), points=len(N), count=n, uv=uv.ravel(), eye_uv=euv.ravel(), inside=np.flatnonzero(inside), bones=b4.ravel(), weights=w4.ravel(), skin=T[:, [0, 2, 1]].ravel(), eyes=E[:, [0, 2, 1]].ravel(), lashes=L[:, [0, 2, 1]].ravel(), pull=godot(pull).ravel(), teeth=c["parts"]["teeth"][:, [0, 2, 1]].ravel(), head=np.flatnonzero(hd),
      shapes=B.NAMES, bone_names=list(B.BONES), parents=[B.BONE.get(v[0], -1) if v[0] else -1 for v in B.BONES.values()], joints=J)
    # How far the face moves: closing lids, raising brows, smiling (metres, at full strength)
    mv = {}
    for S_, s in (("L", "left"), ("R", "right")):
        for b, tg in (("lid", "eye-%s-closure" % s), ("brow", "eyebrows-%s-up" % s), ("smile", "mouth-corner-puller")):
            D = np.zeros((len(B.V0), 3)); B.add(D, "expression/units/caucasian/" + tg, 1.0); D = np.c_[D[:, 0], -D[:, 2], D[:, 1]] / 10; ww = W[:, B.BONE[b + "_" + S_]]; mv[b + "_" + S_] = godot((D * (ww ** 2)[:, None]).sum(0)[None] / (ww ** 3).sum())[0].tolist()
    out.put("face", moves=mv); import gear as G; G.food(); from wardrobe import read
    for name, ob in G.PARTS.items():
        X, F, slot, shade, lit, _ = read(ob); me = ob.data; I = []; Y, Nn, Cc = [], [], []; cn_ = me.corner_normals
        for tr, li in zip(me.loop_triangles, lit):
            for k, (v, l) in enumerate(zip(tr.vertices, tr.loops)): Y.append(X[v]); Nn.append(np.array(cn_[l].vector)); Cc.append(li)
        Y, Nn, Cc = map(np.array, (Y, Nn, Cc)); key = np.rint(np.c_[Y * 1e4, Nn * 40, Cc * 255]).astype(int); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); F = inv.reshape(-1, 3); Y, Nn, Cc = Y[first], Nn[first], Cc[first]; bv = BVHTree.FromPolygons(Y.tolist(), F.tolist()); sh = occlusion(Y, Nn, bv, .05, .8); out.put(name, points=godot(Y).ravel(), normal=godot(Nn).ravel(), color=(Cc * sh[:, None]).ravel(), index=F[:, [0, 2, 1]].ravel())
    out.close(); print("[body] points=%d skin=%d face=%d inside=%d rim=%d lips=%.2f sec=%.0f moves=%s" % (len(N), len(T), face.sum(), inside.sum(), len(rim), lm, time.time() - t, {k: np.round(np.array(v) * 1000, 1).tolist() for k, v in mv.items()}))

for a in sys.argv[sys.argv.index("--") + 1:]: pickle.dump(B.cage(), open(os.path.join(CACHE, "cage.pkl"), "wb")) if a == "cage" else body() if a == "body" else clothes(a)
