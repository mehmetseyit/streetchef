"""Turns motion capture into short loops for our people. Plain Python with numpy:

  PEOPLE_CACHE=... python3 -I motions.py FOLDER_WITH_100STYLE FOLDER_WITH_CMU
  PEOPLE_CACHE=... python3 -I motions.py acts FOLDER_WITH_CMU      (only the single actions, dances and the strut, added to the rest)

Writes art/source/motions.json + .bin, which tools/pack_people.gd puts into the game. Sources and licences: art/source/CREDITS.md."""
import os; os.environ["OPENBLAS_NUM_THREADS"] = "1"
import sys, json, re, math, pickle, csv
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "source", "motions")
SIDES = ("L", "R")
BONES = ["hips", "spine", "chest", "neck", "head"] + [b + "_" + s for s in SIDES for b in ("shoulder", "arm", "fore", "hand", "thigh", "shin", "foot", "toes")]
PARENT = {"spine": "hips", "chest": "spine", "neck": "chest", "head": "neck", **{b + "_" + s: (p if p in ("chest", "hips") else p + "_" + s) for s in SIDES for b, p in (("shoulder", "chest"), ("arm", "shoulder"), ("fore", "arm"), ("hand", "fore"), ("thigh", "hips"), ("shin", "thigh"), ("foot", "shin"), ("toes", "foot"))}}
N100 = {"hips": "Hips", "spine": "Chest2", "chest": "Chest4", "neck": "Neck", "head": "Head", **{b + "_" + s: w + n for s, w in (("L", "Left"), ("R", "Right")) for b, n in (("shoulder", "Collar"), ("arm", "Shoulder"), ("fore", "Elbow"), ("hand", "Wrist"), ("thigh", "Hip"), ("shin", "Knee"), ("foot", "Ankle"), ("toes", "Toe"))}}
NCMU = {"hips": "Hips", "spine": "Spine", "chest": "Spine1", "neck": "Neck1", "head": "Head", **{b + "_" + s: w + n for s, w in (("L", "Left"), ("R", "Right")) for b, n in (("shoulder", "Shoulder"), ("arm", "Arm"), ("fore", "ForeArm"), ("hand", "Hand"), ("thigh", "UpLeg"), ("shin", "Leg"), ("foot", "Foot"), ("toes", "ToeBase"))}}

# --- quaternions (x, y, z, w), arrays of them ------------------------------------------------
def mul(a, b): ax, ay, az, aw = np.moveaxis(a, -1, 0); bx, by, bz, bw = np.moveaxis(b, -1, 0); return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], -1)
def inv(a): return a * np.array([-1, -1, -1, 1.0])
def rot(q, v): t = 2 * np.cross(q[..., :3], v); return v + q[..., 3:] * t + np.cross(q[..., :3], t)
def axis(k, deg): h = np.radians(deg) / 2; q = np.zeros((len(h), 4)); q[:, k] = np.sin(h); q[:, 3] = np.cos(h); return q
def yaw(a): return np.stack([np.zeros_like(a), np.sin(a / 2), np.zeros_like(a), np.cos(a / 2)], -1)
def between(a, b): a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); q = np.r_[np.cross(a, b), 1 + a @ b]; return q / np.linalg.norm(q)
def slerp(a, b, t):
    d = (a * b).sum(-1, keepdims=True); b = np.where(d < 0, -b, b); q = a * (1 - t) + b * t; return q / np.linalg.norm(q, axis=-1, keepdims=True)
def same_side(q): # no sign jumps from frame to frame
    for i in range(1, len(q)): s = np.sign((q[i] * q[i - 1]).sum(-1, keepdims=True)); q[i] *= np.where(s == 0, 1, s)
    return q
def smooth(x, k): w = np.hanning(k + 2)[1:-1]; w /= w.sum(); p = np.pad(x, [(k // 2, k // 2)] + [(0, 0)] * (x.ndim - 1), mode="edge"); return np.apply_along_axis(lambda c: np.convolve(c, w, "valid"), 0, p)[:len(x)]

def bvh(path):
    text = open(path, errors="ignore").read().replace("\r", ""); head, data = text.split("MOTION"); names, offs, par, chans, stack, cur, end = [], [], [], [], [], -1, False
    for l in head.splitlines():
        w = l.split()
        if not w: continue
        if w[0] in ("ROOT", "JOINT"): names.append(w[1]); par.append(cur); offs.append(None); chans.append([]); cur = len(names) - 1; stack.append(cur)
        elif w[0] == "End": end = True; stack.append(None)
        elif w[0] == "}":
            if stack: stack.pop()
            end = False; cur = stack[-1] if stack else -1
        elif w[0] == "OFFSET" and not end: offs[cur] = np.array([float(v) for v in w[1:4]])
        elif w[0] == "CHANNELS": chans[cur] = w[2:]
    lines = data.strip().splitlines(); dt = float(lines[1].split(":")[1]); D = np.array(" ".join(lines[2:]).split(), float).reshape(int(lines[0].split(":")[1]), -1); G, P, k = {}, {}, 0; F = len(D)
    for i, n in enumerate(names):
        q = np.tile([0, 0, 0, 1.0], (F, 1)); t = np.tile(offs[i], (F, 1))
        for c in chans[i]:
            v = D[:, k]; k += 1
            if c.endswith("position"): t[:, "XYZ".index(c[0])] = v
            else: q = mul(q, axis("XYZ".index(c[0]), v))
        if par[i] < 0: G[n], P[n] = q, t
        else: p = names[par[i]]; G[n] = mul(G[p], q); P[n] = P[p] + rot(G[p], t)
    return G, P, {n: offs[i] for i, n in enumerate(names)}, dt

class Clip:
    """A recording on our skeleton: turn of every bone, and the hips in leg lengths."""
    def __init__(self, path, names, fps):
        G, P, off, dt = bvh(path); step = max(1, round(1 / dt / fps)); self.fps = 1 / dt / step; g = {b: G[names[b]][::step] for b in BONES}; p = {b: P[names[b]][::step] for b in BONES}
        cmu = names is NCMU; leg = np.linalg.norm(off[names["shin_L"]]) + np.linalg.norm(off[names["foot_L"]])
        self.rest = {}
        for s in SIDES:
            for b, c in (("arm", "fore"), ("fore", "hand"), ("hand", None), ("thigh", "shin"), ("shin", "foot")):
                ours = (J[c + "_" + s] - J[b + "_" + s]) if c else (J["finger_" + s] - J["hand_" + s]); theirs = off[names[c + "_" + s]] if c else np.array([1.0 if s == "L" else -1.0, 0, 0]); self.rest[b + "_" + s] = between(ours, theirs)
            o = J["toes_" + s] - J["foot_" + s]; t = off[names["toes_" + s]]; self.rest["foot_" + s] = self.rest["toes_" + s] = yaw(np.array([math.atan2(t[0], t[2]) - math.atan2(o[0], o[2])]))[0]
        self.g = {b: mul(g[b], np.broadcast_to(self.rest[b], g[b].shape)) if b in self.rest else g[b] for b in BONES}
        if not cmu: # this skeleton stands with neck and head upright at rest, ours leans them forward as people do
            for b, d in (("neck", -20), ("head", -18)): self.g[b] = mul(self.g[b], np.broadcast_to(axis(0, np.array([d]))[0], self.g[b].shape))
        self.hip = p["hips"] / leg; floor = np.percentile(np.minimum(p["foot_L"][:, 1], p["foot_R"][:, 1]), 5) / leg; self.hip[:, 1] -= floor # height above the standing ankle
        mid = (p["thigh_L"] + p["thigh_R"]) / 2 / leg - p["hips"] / leg; self.hip += mid; self.foot = {s: p["foot_" + s] / leg for s in SIDES}
        fwd = rot(g["hips"], np.array([0, 0, 1.0])); self.face = np.unwrap(np.arctan2(fwd[:, 0], fwd[:, 2])); self.n = len(fwd)
    def cut(self, a, b, heading):
        """Frames a..b turned so that heading looks along +Z."""
        h = np.broadcast_to(heading, (self.n,))[a:b]; y = yaw(-h); G = {b_: mul(y, self.g[b_][a:b]) for b_ in BONES}; Q = np.stack([G[b_] if b_ == "hips" else mul(inv(G[PARENT[b_]]), G[b_]) for b_ in BONES], 1); step = np.diff(self.hip[a:b], axis=0, prepend=self.hip[a:a + 1]) * [1, 0, 1]; hip = np.cumsum(rot(y, step), 0) + self.hip[a:b] * [0, 1, 0]; return same_side(Q), hip

def straighten(Q, bone, deg): Q[:, BONES.index(bone)] = mul(axis(0, np.array([deg])), Q[:, BONES.index(bone)]); return Q
STRAIGHTEN = {"walk_old": (("spine", -17), ("chest", -13), ("neck", 9), ("head", 4)), "idle_old": (("spine", -14), ("chest", -11), ("neck", 8)), "walk_depressed": (("chest", -5),)} # the actors overdid it
def feature(Q): return Q[:, [BONES.index(b) for b in ("hips", "spine", "chest", "head", "arm_L", "arm_R", "fore_L", "fore_R", "thigh_L", "thigh_R", "shin_L", "shin_R")]]
def far(a, b): return 1 - np.abs((a * b).sum(-1)).mean(-1)
def close(Q, hip):
    """Makes the end meet the start: the difference is spread over the whole loop. The last frame equals the first."""
    n = len(Q) - 1; t = (np.arange(n + 1) / n)[:, None, None]; fix = mul(Q[0], inv(Q[-1])); fix = np.where(fix[..., 3:] < 0, -fix, fix); e = slerp(np.broadcast_to([0, 0, 0, 1.0], fix.shape)[None], fix[None], t); return same_side(mul(e, Q)), hip + (hip[0] - hip[-1]) * t[:, 0]

def walk(path, names, a, b, strides=3):
    c = Clip(path, names, 30); k = c.fps / 60 if names is N100 else c.fps * 1.0; a, b = int(a * c.fps / 60), min(int(b * c.fps / 60), c.n - 2); v = np.gradient(smooth(c.hip[:, [0, 2]], 45), axis=0) * c.fps; head = smooth(np.unwrap(np.arctan2(v[:, 0], v[:, 1])), 31); sp = np.linalg.norm(v, axis=1)
    d = np.stack([np.sin(head), np.cos(head)], 1); x = ((c.foot["L"] - c.hip)[:, [0, 2]] * d).sum(1); x = smooth(x, 7); peak = [i for i in range(a + 1, b) if x[i] >= x[i - 1] and x[i] > x[i + 1] and x[i] > .12]; best = None
    turn = np.abs(np.gradient(head))
    for i, s in enumerate(peak[:-strides]):
        e = peak[i + strides]
        if not .5 < (e - s) / strides / c.fps < 2.4 or turn[s:e].max() > .06 or sp[s:e].min() < .12: continue
        Q, hip = c.cut(s, e + 1, head); score = far(feature(Q[:1]), feature(Q[-1:]))[0] + far(feature(Q[1:2]), feature(Q[:1]))[0] * 0 + np.std(sp[s:e]) * .05 + turn[s:e].mean() * 1.5
        if best is None or score < best[0]: best = (score, Q, hip, (e - s) / c.fps)
    if best is None: return None
    score, Q, hip, T = best; speed = hip[-1, 2] / T; hip = hip - np.outer(np.arange(len(hip)) / (len(hip) - 1), hip[-1] * [1, 0, 1]); hip[:, [0, 2]] -= hip[:, [0, 2]].mean(0); Q, hip = close(Q, hip); return Q, hip, T, speed, score

def stand(path, names, a, b, long, fps=15, loop=True, still=True):
    c = Clip(path, names, fps); f0 = 60 if names is N100 else 120; a = int(a * c.fps / f0); b = min(int(b * c.fps / f0) if b else c.n - 2, c.n - 1); L = int(long * c.fps)
    if loop and b - a > L + 8:
        best = None; F = feature(np.stack([c.g[x] for x in BONES], 1))
        for s in range(a, b - L, 3):
            for e in range(s + int(L * .75), min(s + L, b), 2):
                score = far(F[s], F[e]) + np.linalg.norm(c.hip[s] - c.hip[e]) * .4 + np.linalg.norm(np.ptp(c.hip[s:e, ::2], axis=0)) * .25 + np.ptp(c.face[s:e]) * .02
                if best is None or score < best[0]: best = (score, s, e)
        _, a, b = best
    elif b - a > L: b = a + L
    face = np.median(c.face[a:b]); Q, hip = c.cut(a, b + 1, face); hip[:, [0, 2]] -= np.median(hip[:, [0, 2]], 0)
    if loop: Q, hip = close(Q, hip)
    return Q, hip, (len(Q) - 1) / c.fps, 0.0, float(np.abs(hip[:, [0, 2]]).max())

# Single actions: recording, first and last second, and the second of the throw or kick itself (None: no such moment)
ACTS = {"throw": ("111_33", 5.65, 7.9, 6.70), "kick": ("74_05", .75, 2.6, 1.42), "duck": ("77_09", 1.25, 3.4, None), "bow": ("113_02", .5, 3.9, None), "upset": ("79_74", 1.9, 6.4, None),
        "get_up": ("140_08", 2.5, 7.1, None), "drum": ("80_13", 1.0, 7.6, None)}
LOOPS = ("drum", "upset")
# Group dances: beats per minute, and the parts that follow each other: recording, second of the first beat, beats, other way round?
DANCES = {"dance_street": (131.0, [("85_03", 5.52, 12, 0), ("85_03", 5.52, 10.4, 1)]), "dance_bolly": (85.5, [("94_10", 2.46, 20, 0)]), "dance_pop": (121.0, [("94_01", 12.04, 24, 0)]),
          "dance_swing": (198.0, [("94_04", 3.33, 40, 0)])}
STRUT = ("131_03", 1.1, 9.2)        # from the cart to the dance floor; here the hips carry the way he goes
WALK_COOL = ("91_12", 0, 40)
WANDER = .75                        # leg lengths a dancer may stray from their place
def mirror(Q, hip):
    """The same movement with left and right swapped."""
    other = [BONES.index(b[:-1] + ("R" if b.endswith("_L") else "L")) if b[-2:] in ("_L", "_R") else i for i, b in enumerate(BONES)]; return Q[:, other] * [1, -1, -1, 1], hip * [-1, 1, 1]
def dance(cmu, bpm, parts, fade=.36, fps=30):
    """Parts of recordings cut on the beat and blended into each other."""
    beat = 60 / bpm; T = sum(p[2] for p in parts) * beat; n = int(round(T * fps)); Q = hip = None; begin = 0
    for file, first, beats, turned in parts:
        c = Clip(os.path.join(cmu, file + ".bvh"), NCMU, 120); a, b = int(first * c.fps), int((first + beats * beat) * c.fps); q, h = c.cut(0, c.n, np.median(c.face[a:b]))
        if turned: q, h = mirror(q, h)
        at = np.clip(((np.arange(n) / fps - begin + first) * c.fps).round().astype(int), 0, c.n - 1); q, h = q[at], h[at]; step = np.diff(h, axis=0, prepend=h[:1]) * [1, 0, 1] + h * [0, 1, 0]
        if Q is None: Q, hip = q, step
        else: w = np.clip((np.arange(n) / fps - begin) / fade + .5, 0, 1); w = w * w * (3 - 2 * w); Q = slerp(Q, q, w[:, None, None]); hip = hip + (step - hip) * w[:, None]
        begin += beats * beat
    hip[:, [0, 2]] = np.cumsum(hip[:, [0, 2]], 0); way = hip[:, [0, 2]]; way = way - (way.max(0) + way.min(0)) / 2; slow = smooth(way, 2 * fps + 1); hip[:, [0, 2]] = way - slow + WANDER * np.tanh(slow / WANDER)
    return same_side(Q), hip, (n - 1) / fps, 0.0, beat
def strut(path, a, b):
    c = Clip(path, NCMU, 30); s, e = int(a * c.fps), min(int(b * c.fps), c.n - 2); way = c.hip[e] - c.hip[s]; Q, hip = c.cut(s, e + 1, math.atan2(way[0], way[2])); hip[:, [0, 2]] -= hip[0, [0, 2]]; return Q, hip, (len(Q) - 1) / c.fps, 0.0, float(hip[-1, 2])
def act(path, a, b, moment, loop):
    c = Clip(path, NCMU, 30); s, e = int(a * c.fps), min(int(b * c.fps), c.n - 2); Q, hip = c.cut(s, e + 1, np.median(c.face[s:e]))
    hip[:, [0, 2]] -= hip[int((moment - a) * c.fps) if moment else 0, [0, 2]]
    if loop: Q, hip = close(Q, hip)
    return Q, hip, (len(Q) - 1) / c.fps, 0.0, (moment - a) if moment else 0.0

if __name__ == "__main__":
    style, cmu = sys.argv[1:3]; only_acts = style == "acts"; K = pickle.load(open(os.path.join(os.environ["PEOPLE_CACHE"], "cage.pkl"), "rb")); J = {k: K["base"][i][[0, 2, 1]] * [1, 1, -1] for k, i in K["joints"].items()}
    cuts = {} if only_acts else {r["STYLE_NAME"]: r for r in csv.DictReader(open(os.path.join(style, "Frame_Cuts.csv")))}; jobs = []
    for f in [] if only_acts else sorted(os.listdir(style)):
        m = re.fullmatch(r"([A-Za-z]+)_(FW|ID)\.bvh", f)
        if m: r = cuts[m[1]]; jobs.append((("walk_" if m[2] == "FW" else "idle_") + re.sub(r"(?<!^)(?=[A-Z])", "_", m[1]).lower(), os.path.join(style, f), "walk" if m[2] == "FW" else "idle", int(r[m[2] + "_START"]), int(r[m[2] + "_STOP"])))
    CMU = {"talk_a": ("18_08", 14, 1), "talk_b": ("19_08", 14, 1), "argue_a": ("18_10", 7, 1), "argue_b": ("19_10", 7, 1), "argue_c": ("80_48", 10, 1), "teach": ("80_14", 12, 1), "laugh_a": ("13_14", 7, 1), "laugh_b": ("13_16", 7, 1), "laugh_c": ("14_18", 7, 1), "laugh_d": ("80_44", 7, 1), "wait_a": ("40_10", 11, 1), "wait_b": ("40_11", 11, 1), "wait_c": ("141_20", 12, 1), "wave_a": ("141_16", 5, 0), "wave_b": ("143_25", 5, 0), "shrug": ("141_21", 4, 0),
           "eat_a": ("79_15", 10, 1), "eat_b": ("80_24", 10, 1), "happy_a": ("80_43", 6, 1), "happy_b": ("79_69", 6, 1), "film": ("79_78", 9, 1), "flex": ("79_94", 8, 1), "dance_twist": ("141_12", 8, 1), "dance_macarena": ("143_35", 12, 1), "dance_charleston": ("93_03", 7, 1), "phone_a": ("79_80", 10, 1), "stretch": ("141_13", 7, 0), "sad": ("79_71", 8, 1)}
    if not only_acts: jobs += [(n, os.path.join(cmu, f + ".bvh"), "loop" if l else "once", 0, s) for n, (f, s, l) in CMU.items()]
    jobs += [(n, os.path.join(cmu, ACTS[n][0] + ".bvh"), "act", ACTS[n][1], ACTS[n][2]) for n in ACTS]
    jobs += [(n, cmu, "dance", 0, 0) for n in DANCES] + [("strut", os.path.join(cmu, STRUT[0] + ".bvh"), "strut", *STRUT[1:]), ("walk_cool", os.path.join(cmu, WALK_COOL[0] + ".bvh"), "cool", *WALK_COOL[1:])]; ours = [j[0] for j in jobs if j[2] in ("act", "dance", "strut", "cool")] + ["chicken"]
    from multiprocessing import get_context
    def run(j):
        n, p, kind, a, b = j
        try: return n, kind, dance(p, *DANCES[n]) if kind == "dance" else strut(p, a, b) if kind == "strut" else walk(p, NCMU, a * 60, b * 60, 2) if kind == "cool" else act(p, a, b, ACTS[n][3], n in LOOPS) if kind == "act" else (walk(p, N100, a, b) if kind == "walk" else stand(p, N100, a, b, 10) if kind == "idle" else stand(p, NCMU, 0, 0, b, 15, kind == "loop"))
        except Exception as e: return n, kind, repr(e)
    index, blob = {}, bytearray()
    if only_acts: # the others stay as they are; whatever was here of these actions is replaced
        old = json.load(open(OUT + ".json")); data = open(OUT + ".bin", "rb").read(); old.pop("_bones")
        for n in old:
            if n in ours: continue
            index[n] = dict(old[n])
            for k in ("turns", "hips"): at, size = old[n][k][1:]; index[n][k] = ["f", len(blob), size]; blob.extend(data[at:at + size * 4])
    with get_context("fork").Pool(6) as pool:
        for n, kind, r in pool.imap(run, jobs):
            if r is None or isinstance(r, str): print("[motions] FAILED", n, r); continue
            Q, hip, T, speed, note = r
            for b, d in STRAIGHTEN.get(n, ()): straighten(Q, b, d)
            def put(a): a = np.ascontiguousarray(a, np.float32); e = ["f", len(blob), int(a.size)]; blob.extend(a.tobytes()); return e
            index[n] = {"turns": put(Q), "hips": put(hip), "frames": len(Q), "length": T, "speed": speed, "loop": n in LOOPS if kind == "act" else not kind in ("once", "dance", "strut"), **({"moment": note} if kind == "act" else {"beat": note} if kind == "dance" else {"travel": note} if kind == "strut" else {})}; print("[motions] %-22s %5.2fs speed %.2f  hips %.2f..%.2f  sway %.2f  note %.3f" % (n, T, speed, hip[:, 1].min(), hip[:, 1].max(), np.abs(hip[:, [0, 2]]).max(), note))
    index["_bones"] = {"names": BONES}; open(OUT + ".bin", "wb").write(blob); json.dump(index, open(OUT + ".json", "w")); print("[motions] %d clips, %.1f MB" % (len(index) - 1, len(blob) / 1e6))
