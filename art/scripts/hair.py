"""Hairstyles made of locks. Each lock starts on the scalp, follows the way the hair is combed, slides over
the skull and then falls. A style is a handful of numbers, so new ones are cheap to add."""
import math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import body as B
from tailor import lerp, sstep
import wardrobe as WD

from tailor import Shell

class Head:
    def __init__(self, f):
        self.f = f; J = f.J; self.eye = (J["eye_L"] + J["eye_R"]) / 2; T = f.T; ids = f.head[:f.n]; keep = (ids[T].min(1) > .3) | (f.P[T][:, :, 2].max(1) > f.shoulder - .12) & ~f.is_arm[T].any(1)
        self.bvh = BVHTree.FromPolygons(f.P[:f.n].tolist(), T[keep].tolist()); h = np.flatnonzero(ids > .5); p = f.P[h]; self.top = p[:, 2].max(); up = p[p[:, 2] > self.eye[2]]; self.c = np.array([0, (up[:, 1].min() + up[:, 1].max()) / 2 + .004, self.eye[2] + .028]); self.r = np.array([np.abs(up[:, 0]).max(), (up[:, 1].max() - up[:, 1].min()) / 2, self.top - self.c[2]])
    def at(self, az, el):
        """Scalp point; az 0 = forehead, pi = back, el = pi/2 on top."""
        d = np.array([math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)]); h = self.bvh.ray_cast(Vector(self.c + d * .4), Vector(-d)); return np.array(h[0]), np.array(h[1])
    def out(self, x, gap):
        """Keeps a point at least gap away from head, neck and shoulders."""
        l, n, _, d = self.bvh.find_nearest(Vector(x)); l, n = np.array(l), np.array(n); s = (x - l) @ n
        if s < gap: return x + n * (gap - s), n, True
        return x, n, d < gap * 1.6

def hairline(az):
    """Lowest elevation where hair grows: forehead, temples above the ears, nape."""
    a = abs((az + math.pi) % math.tau - math.pi); return float(np.interp(a, [0, .45, .85, 1.15, 1.45, 1.75, 2.1, 2.6, math.pi], [.62, .60, .42, .10, -.02, -.30, -.62, -.78, -.80]))

def roots(n, low=0.0, rng=None):
    out = []; k = 0; g = math.pi * (3 - math.sqrt(5))
    while len(out) < n and k < n * 6: # spiral over the whole ball, kept where hair grows
        z = 1 - 2 * (k + .5) / (n * 1.9); k += 1
        if z < -1: break
        el, az = math.asin(max(-1, min(1, z))), (k * g) % math.tau
        if el > hairline(az) + low: out.append((az, el))
    return out

def lock(points, normals, width, thick, taper=1.0, tip=.12):
    """A slightly roofed ribbon along the points, wide face outwards (the shader draws both sides)."""
    P = np.array(points); n = len(P); X = []; t = np.gradient(P, axis=0); t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    for i in range(n):
        u = i / (n - 1); nn = normals[i] - t[i] * (normals[i] @ t[i]); nn /= max(np.linalg.norm(nn), 1e-9); s = np.cross(t[i], nn); w = width * (tip + (1 - tip) * min(1, (1 - u ** 2.2 * taper) + .0)) * (min(1, .55 + u * 3)); h = thick * (tip + (1 - tip) * (1 - u ** 2 * taper))
        X += [P[i] + s * w, P[i] + nn * h, P[i] - s * w]
    T = []
    for i in range(n - 1):
        for a, b in ((0, 1), (1, 2)): p, q, r, s_ = i * 3 + a, i * 3 + b, (i + 1) * 3 + a, (i + 1) * 3 + b; T += [[p, r, q], [q, r, s_]]
    return np.array(X), T, np.repeat(np.linspace(0, 1, n), 3)

## count, length, segments, lift = body at the roots, part = side parting (-1..1, None = combed back), fringe = length of front locks,
## curl = (radius, turns per metre), flow = how the hair is combed, fall = pull of gravity, gather = where locks meet, width of a lock
BASE = dict(count=150, length=.10, seg=6, lift=.008, part=None, fringe=None, curl=(0, 0), fall=1.0, gather=None, width=.0135, thick=.0065, flow=(0, .55, -.25), jitter=.18, cap=.0045, stop=None, sides=1.0, wild=0.0, volume=.006, dome=0)
STYLES = {
 "short": dict(length=.050, part=.35, fringe=.055, flow=(0, -.35, .0), lift=.008, sides=.55, count=170, seg=4), "crew": dict(length=.028, flow=(0, -.5, .25), lift=.006, sides=.4, count=180, seg=3, width=.012, stop=None), "buzz": dict(count=0, cap=.0035),
 "sidepart": dict(length=.075, part=.55, fringe=.085, lift=.012, sides=.4, count=170, seg=5, flow=(0, .1, 0)), "slick": dict(length=.115, flow=(0, 1.0, .10), lift=.007, sides=.8, fall=.35, seg=6, jitter=.06), "quiff": dict(length=.075, flow=(0, .35, .95), lift=.014, sides=.35, fall=.25, seg=5, fringe=.085),
 "fade": dict(length=.045, flow=(0, .1, .5), lift=.010, sides=.0, count=130, seg=4, fall=.3), "textured": dict(length=.058, flow=(.2, -.45, .45), lift=.012, sides=.4, wild=.45, count=170, seg=4, fall=.4), "spiky": dict(length=.060, flow=(0, -.1, 1.0), lift=.008, sides=.5, wild=.25, fall=0, seg=3, count=130, width=.016),
 "curly": dict(length=.060, dome=.020, curl=(.010, 26), lift=.018, wild=.5, sides=.6, count=150, seg=5, width=.011, fall=.5, fringe=.06), "afro": dict(count=0, dome=.085), "afro_mid": dict(count=0, dome=.050), "afro_short": dict(count=0, dome=.022),
 "balding": dict(length=.035, flow=(0, .3, -.6), count=110, seg=4, stop="crown", cap=.0025), "mohawk": dict(length=.105, flow=(0, .15, 1.0), fall=0, count=70, seg=4, stop="strip", width=.017, cap=.0025, wild=.08), "shaggy": dict(length=.135, part=.2, fringe=.075, lift=.014, wild=.25, count=170, seg=7), "manbun": dict(length=.20, gather=(0, .72, .62), lift=.006, seg=7, jitter=.05, count=130),
 "long": dict(length=.36, part=.25, fringe=.30, lift=.014, seg=8, count=170, width=.016), "straight": dict(length=.42, part=.0, fringe=.38, lift=.010, seg=8, count=180, width=.016, jitter=.08), "wavy": dict(length=.37, part=.35, fringe=.30, lift=.020, curl=(.012, 7), seg=11, count=170, width=.017),
 "beachwaves": dict(length=.30, part=.15, fringe=.26, lift=.018, curl=(.013, 9), seg=11, count=160, width=.018, wild=.05), "curls_long": dict(length=.29, part=.3, fringe=.22, lift=.028, curl=(.014, 13), seg=13, count=160, width=.017, wild=.07), "bangs": dict(length=.34, part=None, flow=(0, .5, -.2), fringe=.075, bang=True, lift=.012, seg=8, count=180, width=.015),
 "bob": dict(length=.185, part=.4, fringe=.16, lift=.018, seg=7, count=170, width=.015, inward=.5), "lob": dict(length=.245, part=.1, fringe=.22, lift=.015, seg=8, count=170, width=.016), "pixie": dict(length=.065, part=.6, fringe=.085, lift=.013, sides=.6, count=180, seg=5), "bob_bangs": dict(length=.18, part=None, fringe=.070, bang=True, lift=.016, seg=7, count=180, width=.015, inward=.5),
 "ponytail": dict(length=.17, gather=(0, .86, .55), tail=.30, lift=.004, seg=6, jitter=.04, count=130), "highpony": dict(length=.16, gather=(0, .55, .95), tail=.36, lift=.004, seg=6, jitter=.04, count=130, tailcurl=(.012, 9)), "lowpony": dict(length=.19, gather=(0, 1.02, -.25), tail=.26, lift=.006, seg=6, part=.3, jitter=.04, count=130),
 "bun": dict(length=.16, gather=(0, .55, .92), bun=.042, lift=.005, seg=6, jitter=.05, count=130), "lowbun": dict(length=.18, gather=(0, 1.02, -.15), bun=.040, lift=.006, part=.35, seg=6, jitter=.05, count=130), "messybun": dict(length=.16, gather=(0, .48, .98), bun=.050, lift=.009, seg=6, jitter=.2, count=140, loose=8), "updo": dict(length=.17, gather=(0, .95, .35), bun=.048, lift=.012, part=.4, seg=6, count=140, loose=5, jitter=.08),
 "pigtails": dict(length=.13, gather=(1.12, .35, .25), tail=.18, lift=.004, part=.0, seg=5, count=130, jitter=.05), "braids": dict(length=.13, gather=(1.02, .62, -.20), braid=.26, lift=.004, part=.0, seg=5, count=130, jitter=.05), "braid": dict(length=.19, gather=(0, 1.02, -.30), braid=.30, lift=.007, part=.3, seg=6, count=130, jitter=.05),
 "spacebuns": dict(length=.12, gather=(.62, .30, .98), bun=.032, lift=.004, part=.0, seg=5, count=130, jitter=.05, loose=4), "halfup": dict(length=.34, part=None, flow=(0, .7, .1), fringe=.16, lift=.012, seg=8, count=170, width=.016, curl=(.010, 8), bun=.028, gather_top=(0, .72, .80)), "emo": dict(length=.16, part=.75, fringe=.135, lift=.010, seg=7, count=170, sweep=1.0), "dreads": dict(length=.26, part=.1, fringe=.2, lift=.016, seg=8, count=60, width=.0085, thick=.0085, tip=.8, cap=.007),
}

def make(head, sex, name, spec, hat=False):
    s = dict(BASE, **spec); f = head.f
    if hat: s.update(lift=min(s["lift"], .005), thick=min(s["thick"], .0035)) # pressed flat
    rng = np.random.default_rng(sum(map(ord, name))); X, T, K, R = [], [], [], []; H = head
    grow = lambda q: H.c + np.array(q) * H.r
    def put(x, t, k, base): # base: number of points so far
        T.extend([[a + base for a in tri] for tri in t]); X.extend(x); K.extend(k)
    # The cap: scalp skin lifted a little, so nothing shines through between the locks
    n = f.n; el_az = lambda p: (math.atan2(p[0], -(p[1] - H.c[1])), math.atan2(p[2] - H.c[2], math.hypot(p[0], p[1] - H.c[1]))); S = WD.Shell(f, keep=lambda t: f.head[t].min(1) > .5); hl = np.full(len(f.P), -1.0)
    for i in np.flatnonzero(f.head[:n] > .5): a, e = el_az(f.P[i]); hl[i] = hairline(a) + (.0 if s["count"] else .02) - e
    if s["stop"] == "crown": hl = np.maximum(hl, np.array([.62 - math.hypot((p[0]) / H.r[0], (p[1] - H.c[1] - .01) / H.r[1]) if p[2] > H.c[2] else -1 for p in f.P]))
    S.cut(hl).pack(); deep = sstep(-S.field(hl), .0, .45); S.grow(.0025 + (s["cap"] + s["volume"]) * (.3 if hat else 1) * deep, 2, .8); cap = S; put(S.X, S.T.tolist(), [.25] * len(S.X), 0); cover = S.covers()
    if s["dome"] and not hat: # curls so dense that they make one soft shape
        m, nn = 30, 15; Q = []; base = len(X); bumps = rng.normal(size=(150, 3)); bumps /= np.linalg.norm(bumps, axis=1, keepdims=True)
        for i in range(nn + 1):
            for j in range(m):
                az = math.tau * (j + .5 * (i % 2)) / m; a_ = abs((az + math.pi) % math.tau - math.pi); el = lerp(float(np.interp(a_, [0, .5, 1.1, 1.6, 2.2, math.pi], [.60, .54, .10, -.20, -.50, -.60])), math.pi / 2, (i / nn) ** .9); p, q = H.at(az, el); o = p - H.c; o /= np.linalg.norm(o); rise = math.sin(min(1, (i / nn) * 3.2) * math.pi / 2) ** .8; Q.append(p + (o * .8 + q * .2) * (.001 + s["dome"] * rise * (.86 + .16 * max(np.exp((bumps @ o - 1) * 90).sum(), 0)) + (.0 if i else -.004)))
        put(Q, [t for i in range(nn) for j in range(m) for a, b, c, d in [(i * m + j, i * m + (j + 1) % m, (i + 1) * m + j, (i + 1) * m + (j + 1) % m)] for t in ([a, b, d], [a, d, c])], [.45 + .5 * rng.random() for _ in Q], base)
    def strand(az, el, length, target=None, bang=False):
        p, nrm = H.at(az, el); x = p + nrm * s["lift"] * .4; pts, ns = [x], [nrm]; step = length / (s["seg"]); part = s["part"]; j = rng.normal(size=3) * s["jitter"]; side = 1 if p[0] > (part or 0) * H.r[0] * .55 else -1; ph = rng.uniform(0, 6.28); d = None; back = 1 if abs((az + math.pi) % math.tau - math.pi) > 1.15 else -1; lane, lane2 = rng.random(), rng.random()
        front = max(0, math.cos(az)) * sstep(el, .1, .7)
        ns_ = s["seg"]; steps = np.linspace(.75, 1.25, ns_) if target is None and length > .12 else np.ones(ns_); steps = steps / steps.sum() * length; gone = 0; touch = True
        for i in range(ns_):
            gone += steps[i]; u = gone / length; step = steps[i]
            if target is not None: aim = target - x; dist = np.linalg.norm(aim); step = max(dist / (s["seg"] - i), 1e-4); g = aim / max(dist, 1e-6)
            else:
                g = np.array(s["flow"], float)
                if bang: g = np.array([p[0] * 2.0 + (.8 * side if s.get("sweep") else 0), -1.0 + 1.4 * u, -.5 - .6 * u])
                elif part is not None: g = np.array([side * (1.25 - .5 * u), .28 - (.75 * front if s.get("sweep") else .18 * front), .10 - 1.0 * u])
                g = g + j + (nrm * (.9 if not np.any(s["flow"]) else 0)) + rng.normal(size=3) * s["wild"]
                g /= max(np.linalg.norm(g), 1e-6); lying = max(0.0, nrm[2]) ** .8 * (1.0 if touch else .15) if s["fall"] else 1.0 # combing counts on top of the head, further down hair just falls
                g = g * lerp(1.0, lying, min(1, s["fall"])) + np.array([0, 0, -1.0]) * s["fall"] * (.15 + 1.1 * (1 - lying)); g /= max(np.linalg.norm(g), 1e-6)
                if s.get("inward") and u > .7: g += np.array([-np.sign(x[0]) * .5, 0, 0]) * s["inward"]
            d = g if d is None else d * .25 + g * .75; d = d / max(np.linalg.norm(d), 1e-6); x = x + d * step
            k = 1 - sstep(x[2], f.neck + .020, H.eye[2] - .005) if target is None else 0.0
            if k > 0: # beside the neck hair gathers, then it lies on the chest or down the back, never on the shoulders
                wide = lerp(H.r[0] * 1.25, .050 + .040 * lane, k); x[0] = np.clip(x[0], -wide, wide); z = min(x[2], f.neck - .015); hit = H.bvh.ray_cast(Vector((x[0], .6 * back, z)), Vector((0, -back, 0)))
                if hit[0] is not None and (hit[0][1] + .014 * back - x[1]) * back > -.012: x[1] = lerp(x[1], hit[0][1] + (.014 + .012 * lane2) * back, k)
            if x[2] > f.neck + .06:
                gap = (.004 if hat and x[2] > H.eye[2] + .035 else s["lift"] * (1 - .25 * u) + .002); x, m, touch = H.out(x, gap)
            else: m = np.array([x[0] * 15, back, .15]); touch = True
            nrm = nrm * .4 + m * .6; nrm /= max(np.linalg.norm(nrm), 1e-9); q = x
            if s["curl"][0]: a = ph + u * length * s["curl"][1] * 6.28 * .5; e1 = np.cross(d, nrm); q = x + (e1 * math.sin(a) + nrm * (.6 + .6 * math.cos(a))) * s["curl"][0] * min(1, u * 1.6)
            pts.append(q); ns.append(nrm)
        return pts, ns
    ends = []; gat = s["gather"]; count = s["count"]
    for az, el in roots(max(1, round(count * (1.0 if s["length"] < .1 and gat is None else .62)))) if count else []:
        a = abs((az + math.pi) % math.tau - math.pi); high = sstep(el, .15, .75); p0, _ = H.at(az, el)
        if abs(p0[0]) > H.r[0] * 1.045: continue # that is an ear
        if s["stop"] == "strip" and abs(p0[0]) > .021 or s["stop"] == "crown" and hl[np.argmin(np.linalg.norm(f.P[:n] - p0, axis=1))] > -.05: continue
        length = s["length"] * lerp(s["sides"], 1.0, high) * (rng.uniform(.85, 1.1) if s["length"] < .13 else rng.uniform(.94, 1.05)); bang = bool(s.get("bang") or s.get("sweep")) and a < .75 and el > .45 and el < 1.15; tgt = None
        if s["fringe"] and a < .9 and el > .3: length = s["fringe"] * rng.uniform(.9, 1.05)
        if hat and el > .55 and gat is None: length *= .8
        if length < .004: continue
        if gat is not None: g = np.array(gat); g[0] *= 1 if p0[0] > 0 else -1; tgt = grow(g)
        pts, ns = strand(az, el, length, tgt, bang); w = s["width"] * rng.uniform(1.15, 1.6) * (.62 if length < .1 and gat is None else 1)
        if hat and np.array(pts)[:, 2].min() > H.eye[2] + .045: continue
        x, t, k = lock(pts, ns, w, s["thick"], 1.0 if gat is None else .3, s.get("tip", .42 if gat is None and s["length"] > .13 else .12)); put(x, t, (.10 + k * .75) + .28 * rng.random(), len(X))
    def wisps(center, num, l): # loose strands around face and neck
        for i in range(num): az = [.75, -.75, 1.35, -1.35, 2.7, -2.7, 1.0, -1.0][i % 8] + rng.uniform(-.1, .1); q = dict(s); s.update(flow=(0, -.1, -.5), fall=1.0, curl=(.006, 12), seg=6, width=.005, part=None); pts, ns = strand(az, hairline(az) + .06, l * rng.uniform(.7, 1.2)); s.update(q); x, t, k = lock(pts, ns, .0055, .003); put(x, t, k, len(X))
    if s.get("loose"): wisps(None, s["loose"], .11)
    mirror = [1, -1] if gat is not None and gat[0] else [1]; gt = s.get("gather_top") or gat
    for m in mirror if gt is not None else []:
        c = grow(np.array(gt) * [m, 1, 1]); o = c - H.c; o /= np.linalg.norm(o)
        if s.get("bun"):
            r = s["bun"]; c2 = c + o * r * .55; e1 = np.cross(o, [0, 0, 1.0]); e1 = e1 / np.linalg.norm(e1) if np.linalg.norm(e1) > .1 else np.array([1.0, 0, 0]); e2 = np.cross(o, e1)
            for i in range(16):
                a0 = i * 2.4; tilt = rng.uniform(-.5, .5); pts, ns = [], []
                for q in range(8): a = a0 + q / 7 * 2.6; v = e1 * math.cos(a) + e2 * math.sin(a); z = o * math.sin(a * 1.0 + tilt * 3) * .45; d_ = v + z; d_ /= np.linalg.norm(d_); pts.append(c2 + d_ * r * (.72 + .25 * rng.random() * (2 if name == "messybun" else .6))); ns.append(d_)
                x, t, k = lock(pts, ns, r * .42, r * .30, .5, .4); put(x, t, .2 + k * .6, len(X))
        if s.get("tail"):
            for i in range(20):
                a = i * 2.4; rr = .016 * math.sqrt((i + .5) / 20); e1 = np.cross(o, [0, 0, 1.0]); e1 /= max(np.linalg.norm(e1), .1); st = c + e1 * math.cos(a) * rr + np.array([0, 0, 1]) * math.sin(a) * rr; pts, ns = [st], [o]; d_ = o * 1.0 + np.array([0, 0, .15]); x = st; L = s["tail"] * rng.uniform(.8, 1.08); cu = s.get("tailcurl", (.006, 8))
                for q in range(9): d_ = d_ * .62 + np.array([m * .10 if gat[0] else 0, .05, -.62]); d_ /= np.linalg.norm(d_); x = x + d_ * L / 9; x, mm, _ = H.out(x, .012 + rr * .6); b = a + q * cu[1] * .09 * 6.28 * .5; pts.append(x + e1 * math.cos(a) * .013 * math.sin(min(1, q / 5) * 2.6) + (e1 * math.sin(b) + o * math.cos(b)) * cu[0] * q / 9); ns.append((e1 * math.cos(a) + o * (.6 + math.sin(a))) / 1.5)
                x_, t, k = lock(pts, ns, .0125, .007); put(x_, t, .2 + k * .75, len(X))
        if s.get("braid"):
            nb = 9; x = c.copy(); d_ = o + np.array([0, 0, -.2]); path = [x]
            for q in range(nb): d_ = d_ * .5 + np.array([0, .02, -.6]); d_ /= np.linalg.norm(d_); x = x + d_ * s["braid"] / nb; x, mm, _ = H.out(x, .016); path.append(x)
            for q in range(nb): # crossing strands
                for z in (-1, 1): p0, p1 = path[q], path[min(q + 1, nb)]; dd = p1 - p0; nn = path[q] - H.c; nn[2] = 0; nn /= np.linalg.norm(nn); e = np.cross(dd / np.linalg.norm(dd), nn); r_ = .014 * (1 - .45 * q / nb); pts = [p0 + e * z * r_ * 1.15 - dd * .15, p0 + e * z * r_ * .75 + dd * .35 + nn * r_ * .5, p0 - e * z * r_ * .25 + dd * .95 + nn * r_ * .35]; x_, t, k = lock(pts, [nn] * 3, r_ * .85, r_ * .7, .3, .5); put(x_, t, .3 + .3 * k, len(X))
    X = np.array(X); T = np.array(T); K = np.array(K); shade = np.minimum(.66 + .40 * K[T].mean(1), 1.0); hd = np.r_[f.head[:n] > .5, np.zeros(len(f.P) - n, bool)]
    # Everything hangs on the skull; long hair also follows the neck and shoulders a little
    rows = WD.nearest(f, X, hd & (f.P[:, 2] > H.eye[2] - .07), 6, .03); W = np.zeros((len(X), len(B.BONE))); low = 1 - sstep(X[:, 2], f.neck + .0, f.neck + .10); W[:, B.BONE["head"]] = 1 - low * .75; W[:, B.BONE["chest"]] = low * .55; W[:, B.BONE["neck"]] = low * .20
    WD.emit("hair_" + name + ("_hat" if hat else ""), f, sex, rows, X, T, WD.SLOT["HAIR"], np.round(shade, 1), skin=W, covers=cover, layer=2, angle=70)
def all_styles(f, sex, only=None):
    h = Head(f)
    for n, s in STYLES.items():
        if only and n not in only: continue
        make(h, sex, n, s)
        if n not in ("afro", "afro_mid", "mohawk", "spiky", "quiff", "bun", "highpony", "messybun", "spacebuns", "halfup", "updo", "manbun"): make(h, sex, n, s, hat=True)

def beards(f):
    """Beards for men: a soft shell over jaw and lip with short locks on it."""
    J = f.J; mz = J["lips"][2]; my = J["lips"][1] + .004; P = f.P; n = f.n; x, z = np.abs(P[:, 0]), P[:, 2]; hd = np.r_[f.head[:n], np.zeros(len(P) - n)] > .5; H = Head(f); front = P[:, 1] - J["head"][1]
    lip = np.sqrt((x / .027) ** 2 + ((z - mz + .001) / .0105) ** 2) - 1; side = np.arctan2(x, -(P[:, 1] - H.c[1])); top = mz + .013 + np.clip(x - .030, 0, .1) * .50 + sstep(side, 1.12, 1.34) * .034
    full = np.maximum.reduce([z - top, (mz - .062) - z, -lip * .012, (side - 1.36) * .06, np.where(hd, -1.0, .02)])
    tache = np.maximum.reduce([z - (mz + .0185), (mz + .0055 - np.clip(x - .018, 0, 1) * .55) - z, x - .031, np.where(hd, -1.0, .02)])
    goat = np.minimum(tache, np.maximum.reduce([z - (mz - .0095 + np.clip((x - .019) * 6, 0, .020)), x - .031, (mz - .056) - z, np.where(hd, -1.0, .02)]))
    for name, field, thick, length, count, down in (("full", full, .0060, .016, 150, 0), ("long", full, .0085, .075, 170, 1), ("goatee", goat, .0055, .014, 70, 0), ("moustache", tache, .0050, .013, 46, 0), ("handlebar", tache, .0055, .010, 40, 0)):
        S = Shell(f).cut(field).pack(); rim = -S.field(field); S.grow(.0008 + thick * sstep(rim, .0, .008), 1, .8); X = [*S.X]; T = [list(t) for t in S.T]; K = [.55] * len(S.X); rng = np.random.default_rng(5); A = np.linalg.norm(np.cross(S.X[S.T[:, 1]] - S.X[S.T[:, 0]], S.X[S.T[:, 2]] - S.X[S.T[:, 0]]), axis=1); pick = rng.choice(len(S.T), count, p=A / A.sum())
        for t in pick:
            w = rng.dirichlet((1, 1, 1)); a = w @ S.X[S.T[t]]; o = a - np.array([0, H.c[1] + .02, a[2]]); o /= np.linalg.norm(o); out = np.array([np.sign(a[0]) * (.30 if a[2] > mz else .12), -.05, -1.0]); d = out / np.linalg.norm(out); L = length * rng.uniform(.7, 1.2) * (1.0 if not down or (a[2] < mz - .01 and abs(a[0]) < .045) else .25); s = np.cross(d, o); s /= np.linalg.norm(s); wd = .0042 if not down else .007; b = len(X); g = [.6, .85, 1.0]
            for i, u in enumerate((0, .45, 1.0)): q = a + d * L * u + o * (.0022 * (1 - u) + .0006) + (np.array([-a[0] * .45 * u, 0, 0]) if down else 0); r = wd * (1 - u) ** .7 * (1 if u else .9); X += [q + s * r, q + o * r * .35, q - s * r]; K += [g[i]] * 3
            for i in range(2): c = b + i * 3; T += [[c, c + 1, c + 4], [c, c + 4, c + 3], [c + 1, c + 2, c + 5], [c + 1, c + 5, c + 4]]
        if name == "handlebar":
            for sg in (1, -1):
                b = len(X); pts = [np.array([sg * (.022 + .012 * u), my - .004 + .010 * u, mz + .008 - .010 * math.sin(u * 2.6) + .016 * u * u]) for u in np.linspace(0, 1, 6)]
                for i, q in enumerate(pts): r = .0042 * (1 - i / 5.2); X += [q + [0, -r, 0], q + [0, 0, r], q + [0, r, 0], q + [0, 0, -r]]; K += [.8] * 4
                for i in range(5):
                    for k in range(4): a_, b_ = b + i * 4 + k, b + i * 4 + (k + 1) % 4; T += [[a_, b_, b_ + 4], [a_, b_ + 4, a_ + 4]]
        X, T, K = np.array(X), np.array(T), np.array(K); jaw = f.c["weights"][:, B.BONE["jaw"]]; rows = WD.nearest(f, X, hd & (z < mz + .05), 5, .02); W = np.zeros((len(X), len(B.BONE))); W[:, B.BONE["jaw"]] = [sum(w * jaw[i] for i, w in r.items()) / sum(r.values()) for r in rows]; W[:, B.BONE["head"]] = 1 - W[:, B.BONE["jaw"]]
        WD.emit("beard_" + name, f, "m", rows, X, T, WD.SLOT["HAIR"], K[T].mean(1) * .95, skin=W, covers=set(), layer=2, angle=70)
