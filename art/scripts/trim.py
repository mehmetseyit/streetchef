"""Shoes, collars, lapels, buttons, zips and necklaces, laid directly on the figure and its clothes."""
import math, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import body as B, wardrobe as WD
from tailor import sstep, lerp
SLOT = WD.SLOT

class Sheet:
    """Collects simple surfaces with their colours."""
    def __init__(self): self.X = []; self.T = []; self.S = []; self.K = []; self.L = []
    def add(self, X, T, slot, shade=1.0, lit=(1, 1, 1)):
        b = len(self.X); self.X += [np.asarray(x, float) for x in X]; self.T += [[i + b for i in t] for t in T]; self.S += [SLOT[slot] if slot else 0] * len(T); self.K += [shade] * len(T); self.L += [lit] * len(T); return b
    def grid(self, rows, slot, shade=1.0, lit=(1, 1, 1), loop=False, flip=False):
        """rows of equally many points; loop joins the last column to the first."""
        n = len(rows[0]); T = []
        for i in range(len(rows) - 1):
            for j in range(n if loop else n - 1):
                a, b, c, d = i * n + j, i * n + (j + 1) % n, (i + 1) * n + j, (i + 1) * n + (j + 1) % n; T += [[a, b, d], [a, d, c]]
        P = np.array([x for r in rows for x in r]); Q = P[np.array(T)]; N = np.cross(Q[:, 1] - Q[:, 0], Q[:, 2] - Q[:, 0]); out = Q.mean(1) - (P.mean(0) if loop and not flip else np.array([0, .01, 0])); out[:, 2] *= 1 if loop and not flip else 0
        if flip != "tube" and (N * out).sum() < 0 or flip == "tube": T = [t[::-1] for t in T] # always face outwards
        return self.add([x for r in rows for x in r], T, slot, shade, lit)
    def tube(self, P, r, slot, shade=1.0, lit=(1, 1, 1), n=5, loop=False):
        P = np.array(P, float); k = len(P); rows = []
        for i in range(k):
            t = (P[(i + 1) % k] - P[i - 1]) if loop else P[min(i + 1, k - 1)] - P[max(i - 1, 0)]; t /= max(np.linalg.norm(t), 1e-9); u = np.cross(t, [0, 0, 1] if abs(t[2]) < .9 else [1, 0, 0]); u /= np.linalg.norm(u); v = np.cross(t, u); rows.append([P[i] + (u * math.cos(a) + v * math.sin(a)) * (r if np.isscalar(r) else r[i]) for a in np.arange(n) * math.tau / n])
        if loop: rows.append(rows[0])
        self.grid(rows, slot, shade, lit, loop=True, flip="tube")
    def disc(self, c, d, r, h, slot, shade=1.0, lit=(1, 1, 1), n=8):
        """A button: low cylinder at c, facing d."""
        d = np.asarray(d, float); d /= np.linalg.norm(d); u = np.cross(d, [0, 0, 1] if abs(d[2]) < .9 else [1, 0, 0]); u /= np.linalg.norm(u); v = np.cross(d, u); a = np.arange(n) * math.tau / n; ring = lambda q, z: [np.asarray(c) + (u * math.cos(t) + v * math.sin(t)) * q + d * z for t in a]
        b = self.grid([ring(r, -.002), ring(r, h), ring(r * .7, h * 1.15)], slot, shade, lit, loop=True); self.add([np.asarray(c) + d * h * 1.15, *ring(r * .7, h * 1.15)], [[0, i + 1, (i + 1) % n + 1] for i in range(n)], slot, shade, lit)
    def emit(self, name, f, sex, ok, skin=None, covers=(), layer=1, angle=50, k=6, soft=.03, on=None):
        X = np.array(self.X); WD.emit(name, f, sex, on.tied(X, WD.nearest(f, X, ok, k, soft)) if on else WD.nearest(f, X, ok, k, soft), X, np.array(self.T), np.array(self.S), np.array(self.K), literal=np.array(self.L), skin=skin, covers=covers, layer=layer, angle=angle)

class Surface:
    """Rays against the trunk, or against a garment lying on it."""
    def __init__(self, f, *parts):
        self.f = f; keep = ~f.is_arm[:f.n]; T = f.T[keep[f.T].any(1)]; self.skin = BVHTree.FromPolygons(f.P[:f.n].tolist(), T.tolist())
        X, I, n = [], [], 0
        for p in parts: X.append(p["rest"]); I.append(p["index"] + n); n += len(p["rest"])
        self.cloth = BVHTree.FromPolygons(np.concatenate(X).tolist(), np.concatenate(I).tolist()) if parts else None
        self.r0 = .35; self.tris = np.concatenate(I) if parts else None; self.ref = np.concatenate([p["ref"] for p in parts]) if parts else None; self.refw = np.concatenate([p["refw"] for p in parts]) if parts else None; self.pts = np.concatenate(X) if parts else None
    def tied(self, X, rows):
        """Hangs points on the very same body points as the cloth under them, so they move as one."""
        if not self.cloth: return rows
        for i, x in enumerate(X):
            q, _, t, d = self.cloth.find_nearest(Vector(x), .05)
            if q is None: continue
            tri = self.tris[t]; w = 1 / (np.linalg.norm(self.pts[tri] - np.array(q), axis=1) + .002); w /= w.sum(); r = {}
            for v, k in zip(tri, w):
                for a, b in zip(self.ref[v], self.refw[v]):
                    if b > 0: r[int(a)] = r.get(int(a), 0) + b * k
            rows[i] = r
        return rows
    def axis(self, z): return self.f.polar(np.array([[0, 0, z]]))[1][0] if z < self.f.neck else lerp(self.f.polar(np.array([[0, 0, self.f.neck]]))[1][0], self.f.J["head"][1], min(1, (z - self.f.neck) / max(self.f.J["head"][2] - self.f.neck, .01)))
    def at(self, a, z, out=0.0, cloth=True):
        """The outermost point at height z in direction a (0 = front), moved out. None if nothing is there."""
        ay = self.axis(z); d = Vector((math.sin(a), -math.cos(a), 0)); o = Vector((0, ay, z)) + d * self.r0; best = None
        for tree in ([self.cloth] if cloth == "only" else [self.cloth, self.skin] if cloth else [self.skin]):
            if tree is None: continue
            h = tree.ray_cast(o, -d, self.r0)
            if h[0] is not None and (best is None or h[3] < best): best = h[3]
        return None if best is None or not cloth == "only" and best > self.r0 - .01 else np.array(o - d * (best - out))
    def front(self, x, z, out=0.0, back=False, only=True):
        s = 1 if back else -1; h = self.cloth.ray_cast(Vector((x, s * .5, z)), Vector((0, -s, 0)), .5) if self.cloth else (None,)
        if h[0] is None and not only: h = self.skin.ray_cast(Vector((x, s * .5, z)), Vector((0, -s, 0)), .5)
        return None if h[0] is None else np.array([x, h[0][1] + s * out, z])

def collar(sh, sf, f, slot, stand=.030, open_=.16, drop=.045, back=.034, wide=0.0, shade=1.08, out=.006, tip=.012, base=None):
    """A folded collar round the neck: it stands up, turns over and ends in two points."""
    A = np.linspace(open_, math.tau - open_, 25); z0 = f.neck - .004 if base is None else base; rows = [[], [], [], [], []]
    for a in A:
        u = min(a, math.tau - a); fr = 1 - sstep(u, .25, 1.7); zb = z0 - .016 * fr + .012 * sstep(u, 1.6, 3.0); top = zb + stand * (.75 + .25 * sstep(u, .6, 2.6))
        q = sf.at(a, zb, out + wide, False); t = sf.at(a, top, out + .002 + wide * .8, False); low = zb - lerp(back * .3, drop, fr) + (tip if u < open_ + .02 else 0) * 0
        l = sf.at(a, low, .012 + wide * .4); m = (t + l) / 2; d = m - np.array([0, sf.axis(m[2]), m[2]]); d /= np.linalg.norm(d); rows[0].append(q); rows[1].append(t); rows[2].append(t + d * .007 + [0, 0, -.002]); mid = sf.at(a, (top + low) / 2, .012 + wide * .5); rows[3].append(np.where(np.linalg.norm(mid[:2]) > np.linalg.norm(m[:2]), mid, m)); rows[4].append(l)
    for e, s in ((0, 1), (-1, -1)): rows[4][e] = rows[4][e] + np.array([s * .006, -.004, -tip]); rows[3][e] = rows[3][e] + np.array([s * .003, -.003, -tip * .3])
    sh.grid(rows[:3], slot, shade - .10); sh.grid(rows[2:], slot, shade)

def placket(sh, sf, z0, z1, slot, shade, w=.013, out=.0022, lit=(1, 1, 1), n=14, x0=0.0):
    rows = []
    for z in np.linspace(z0, z1, n):
        r = [sf.front(x0 + x, z, out if abs(x) < w else -.002) for x in (-w - .001, -w + .001, 0, w - .001, w + .001)]
        if all(q is not None for q in r): rows.append(r)
    if len(rows) > 1: sh.grid(rows, slot, shade, lit)
    return [r[2] for r in rows]

def edges(sf, z):
    """How far the open front of a jacket reaches inwards, per side."""
    out = []
    for s in (1, -1):
        for x in np.linspace(.0, .13, 53):
            if sf.front(s * x, z) is not None: out.append(s * x); break
        else: out.append(None)
    return out

def lapels(sh, sf, f, slot, z0, width=.058, shade=.90, notch=.30, thick=.007):
    top = f.neck - .012; Z = np.linspace(z0, top, 9)
    for k, s in enumerate((1, -1)):
        rows = []
        for z in Z:
            u = (z - z0) / (top - z0); x = edges(sf, z)[k]
            if x is None: continue
            w = width * (u / .62 if u < .62 else (.62 if u < .72 else .80 - (u - .72) * .6)); r = []
            for j, v in enumerate((-.10, .0, .35, .7, 1.0, 1.02)):
                q = sf.front(x + s * w * max(v, 0), z, thick if 0 < j < 5 else -.002 if j == 5 else .001) 
                if q is None: q = np.array([x + s * w * max(v, 0), rows[-1][j][1] if rows else sf.front(x + s * .002, z)[1], z])
                if j == 0: q = q + [-s * .003, .004, 0]
                r.append(q)
            rows.append(r)
        if len(rows) > 1: sh.grid(rows, slot, shade, flip=s < 0)

def zip_(sh, sf, z0, z1, slot, shade=1.0, w=.0045):
    a = edges(sf, (z0 + z1) / 2)
    if a[0] is not None and abs(a[0]) < .006: placket(sh, sf, z0, z1, slot, shade, w, .002, n=18)
    else:
        for k, s in enumerate((1, -1)):
            rows = []
            for z in np.linspace(z0, z1, 18):
                x = edges(sf, z)[k]
                if x is None: continue
                q = sf.front(x + s * .001, z, .003); rows.append([q + [-s * .002, .003, 0], q, sf.front(x + s * w * 2, z, .003) if sf.front(x + s * w * 2, z, .003) is not None else q])
            if len(rows) > 1: sh.grid(rows, slot, shade)

def band(sh, sf, z0, z1, slot, shade=1.0, lit=(1, 1, 1), out=.003, n=48):
    A = np.linspace(0, math.tau, n + 1); rows = [[sf.at(a, z, o, "only") for a in A] for z, o in ((z0 - .0006, -.001), (z0, out), (z1, out), (z1 + .0006, -.001))]
    for j in range(n):
        q = [[r[j], r[j + 1]] for r in rows]
        if all(p is not None for r in q for p in r) and np.linalg.norm(q[1][0] - q[1][1]) < .05: sh.grid(q, slot, shade, lit)

def buttons(sh, sf, Z, slot, shade=.6, r=.0052, x=0.0, lit=(1, 1, 1)):
    for z in Z:
        q = sf.front(x, z, .0024)
        if q is not None: sh.disc(q, (0, -1, .05), r, .0022, slot, shade, lit, 6)

def necklace(sf, f, dip, z=.0, n=28, out=.004, back=.012):
    P = []
    for t in np.arange(n) * math.tau / n:
        c = (1 + math.cos(t)) / 2; P.append(sf.at(t, f.neck + back + z - (dip + back) * c ** 1.6, out))
    return [p for p in P if p is not None]

def details(f, sex):
    """Everything sewn onto the garments."""
    trunk = ~f.is_arm & (np.r_[f.head[:f.n], np.ones(len(f.P) - f.n)] < .6); w = sex == "f"; h = f.hip; ch = f.chest; ne = f.neck; WT = (.95, .95, .93)
    def on(target, make, layer=None):
        p = WD.PARTS[(target, sex)]; sh = Sheet(); sf = Surface(f, p); make(sh, sf); sh.emit("tmp", f, sex, trunk, layer=p["layer"], on=sf); WD.PARTS[(target, sex)] = WD.merge(p, WD.PARTS.pop(("tmp", sex)))
    def shirt(slot="TOP", full=True, stand=.030, drop=.045, n=6):
        def make(sh, sf):
            collar(sh, sf, f, slot, stand, drop=drop); lo = h - .02 if full else ne - .17; placket(sh, sf, lo, ne - .052, slot, 1.05); buttons(sh, sf, np.linspace(lo + .04, ne - .062, n), slot, .55)
        return make
    on("top_shirt", shirt()); on("top_blouse", shirt(stand=.024, drop=.052, n=5)); on("top_polo", shirt(full=False, stand=.022, drop=.040, n=3))
    def jacket(z0, width, but=(), two=False, stand=.034, notch=.3):
        def make(sh, sf):
            lapels(sh, sf, f, "OUTER", z0, width); collar(sh, sf, f, "OUTER", stand, .62, .040, .050, .012, .90, .010, 0)
            for z in but:
                for k, x in enumerate(edges(sf, z)):
                    if x is not None and (k == 0 or two): buttons(sh, sf, [z], "OUTER", .45, .009, x + (.014 if x > 0 or k == 0 else -.014) * (3 if two else 1))
        return make
    mid = lerp(h, ch, .42); on("outer_blazer", jacket(mid, .060, (mid - .012, mid - .085))); on("outer_coat", jacket(mid - .02, .070, (mid - .03, mid - .13, mid - .23))); on("outer_trench", jacket(mid - .01, .076, (mid - .03, mid - .13, mid + .08), True)); on("outer_biker", lambda sh, sf: (lapels(sh, sf, f, "OUTER", mid + .03, .080, 1.12), collar(sh, sf, f, "OUTER", .030, .62, .034, .040, .012, 1.10, .010, 0), zip_(sh, sf, h + .06, mid + .06, "METAL")))
    on("outer_denim", lambda sh, sf: (collar(sh, sf, f, "OUTER", .030, .55, .045, .045, .012, .90, .010, .008), buttons(sh, sf, [ch - .02], "METAL", 1.0, .006, .085), buttons(sh, sf, [ch - .02], "METAL", 1.0, .006, -.085)))
    on("outer_bomber", lambda sh, sf: zip_(sh, sf, h + .03, ne - .02, "METAL", .9)); on("outer_puffer", lambda sh, sf: zip_(sh, sf, h + .02, ne + .02, "ACCENT"))
    on("outer_hivis", lambda sh, sf: ([band(sh, sf, z, z + .036, None, 1.0, (.86, .88, .86), .005) for z in (lerp(h, ch, .22), lerp(h, ch, .62))], zip_(sh, sf, h + .0, ch + .05, None, .5)))
    on("top_hoodie", lambda sh, sf: (sh.grid([[sf.front(x * lerp(1.0, .72, sstep(z, lerp(h, ch, .28), lerp(h, ch, .48))), z, .007 if abs(x) < .094 and z > h + .012 else 0) if sf.front(x, z) is not None else np.array([x, 0, z]) for x in np.linspace(-.095, .095, 9)] for z in np.linspace(h + .010, lerp(h, ch, .48), 7)], "TOP", .90), hood(sh, sf, f), [sh.tube([sf.at(s * .22, ne - .012 - k * .024, .010) for k in range(5)], .0028, "ACCENT") for s in (-1, 1)]))
    # round the neck
    def neck(name, make, layer=3):
        sh = Sheet(); make(sh); sh.emit(name, f, sex, trunk, layer=layer, on=None if name in ("neck_chain", "neck_beads", "neck_choker") else sf)
    sf = Surface(f, WD.PARTS[("top_tee", sex)]); bare = Surface(f)
    neck("neck_chain", lambda sh: (sh.tube(necklace(bare, f, .045), .0017, "METAL", n=4, loop=True), sh.disc(bare.at(0, ne - .052, .005), (0, -1, .2), .0065, .003, "METAL")))
    neck("neck_goldchain", lambda sh: sh.tube(necklace(sf, f, .085, 0, 36, .006), .0038, "METAL", n=5, loop=True))
    neck("neck_beads", lambda sh: [sh.disc(p + [0, 0, 0], p - np.array([0, bare.axis(p[2]), p[2] - .001]), .0052, .0052, "ACCENT", n=6) for p in necklace(bare, f, .030, 0, 40, .002)])
    neck("neck_choker", lambda sh: sh.grid([[bare.at(a, ne + .034 + z - .010 * math.cos(a), o) for a in np.linspace(0, math.tau, 25)] for z, o in ((-.006, .0005), (-.0055, .003), (.0055, .003), (.006, .0005))], "ACCENT", .6))
    def tie(sh):
        q = Surface(f, WD.PARTS[("top_shirt", sex)]); Z = np.linspace(ne - .045, h + .055, 14); L = lambda z: lerp(.011, .026, sstep(-z, -(ne - .06), -(h + .10))) * (1 - .98 * sstep(-z, -(h + .085), -(h + .055))); sh.grid([[q.front(x * L(z), z, .006 if abs(x) < .9 else .002, only=False) for x in (-1, -.85, 0, .85, 1)] for z in Z], "ACCENT")
        k = q.front(0, ne - .032, .004, only=False); sh.grid([[k + [x * a, -.010 + abs(x) * .008, z] for x in (-1, -.6, 0, .6, 1)] for z, a in ((-.018, .009), (.0, .016), (.012, .017), (.020, .012))], "ACCENT", .85)
    neck("neck_tie", tie, 1.2)
    def bow(sh):
        k = bare.at(0, ne - .012, .020)
        for s in (-1, 1): sh.grid([[k + [s * x, y, z * t] for t in (-1, 0, 1)] for x, y, z in ((.004, -.004, .007), (.022, -.007, .017), (.044, .000, .022), (.046, .004, .020))], "ACCENT", flip=s < 0)
        sh.disc(k + [0, -.004, 0], (0, -1, 0), .008, .006, "ACCENT", .8)
    neck("neck_bowtie", bow)
    def scarf(sh, slot, r, ends):
        q = sf; n = 26; rows = []
        for i, b in enumerate(np.linspace(0, math.tau, 9)):
            row = []
            for t in np.arange(n) * math.tau / n:
                c = (1 + math.cos(t)) / 2; z = ne + .030 - .034 * c; p = bare.at(t, z, r * .9); d = p - [0, bare.axis(z), z]; d /= np.linalg.norm(d); k = 1 + .14 * math.sin(t * 5 + i * 1.3); row.append(p + d * math.cos(b) * r * k + np.array([0, 0, 1]) * math.sin(b) * r * 1.35 * k)
            rows.append(row)
        sh.grid(rows, slot, 1.0, loop=True)
        for s, l in ends: # hanging tails
            Z = np.linspace(ne - .02, ne - .02 - l, 8); sh.grid([[q.front(s * (.012 + .018 * i / 7) + x, z, .012 + .004 * math.cos(x * 260 + i), only=False) for x in np.linspace(-.024, .024, 6)] for i, z in enumerate(Z)], slot, .94, flip=True)
        k = q.front(0, ne - .018, .012, only=False); sh.disc(k, (0, -1, .3), r * .85, r * .9, slot, .9)
    neck("neck_scarf", lambda sh: scarf(sh, "ACCENT", .021, ((-1, .27), (1, .20)))); neck("neck_kerchief", lambda sh: scarf(sh, "ACCENT", .012, ((-1, .07), (1, .06))))
    def cord(sh, dip, r, slot, lit=(1, 1, 1), out=.008): # round the neck, then straight down to a point on the chest
        A = np.linspace(.95, math.tau - .95, 11); P = [sf.at(a, ne + .014 * (1 - math.cos(a)), out) for a in A]; low = ne - dip
        for a, b, rev in ((P[-1], 1, 0), (P[0], 1, 1)):
            row = [sf.front(a[0] * (1 - u), lerp(a[2], low, u), out, only=False) for u in np.linspace(0, 1, 9)[1:]]; row = [q for q in row if q is not None]; P = (row[::-1] + P if rev else P + row)
        sh.tube(P, r, slot, 1.0, lit, 5); return P[0]
    def lanyard(sh): p = cord(sh, .21, .0030, "ACCENT"); sh.grid([[sf.front(x, p[2] - .004 - z, .010) for x in (-.027, .027)] for z in (0, .076)], None, 1.0, WT); sh.grid([[sf.front(x, p[2] - .014 - z, .0112) for x in (-.018, .018)] for z in (0, .030)], "ACCENT")
    neck("neck_lanyard", lanyard); neck("neck_stethoscope", lambda sh: (sh.tube([sf.at(t, z, .010) for t, z in ((-.62, ne - .16), (-.60, ne - .10), (-.75, ne - .03), (-1.3, ne + .030), (math.pi, ne + .045), (1.3, ne + .030), (.75, ne - .03), (.60, ne - .10), (.58, ne - .19))], .0055, None, 1.0, (.16, .19, .25)), sh.disc(sf.at(.58, ne - .20, .008), (0.2, -1, 0), .019, .009, "METAL", n=10)))

def hood(sh, sf, f):
    A = np.linspace(.42, math.tau - .42, 23); rows = []
    for r, z in ((.004, -.020), (.022, .004), (.036, .030), (.026, .050), (.010, .040), (.004, .012)):
        row = []
        for a in A: u = sstep(min(a, math.tau - a), .5, 2.7); p = sf.at(a, f.neck - .002 + z * lerp(.6, 1.0, u) - .008 * (1 - u), r * lerp(.55, 1.55, u)); row.append(p + [0, .010 * u, 0])
        rows.append(row)
    sh.grid(rows, "TOP", .94)
    P = []; J = f.neck # the hood itself, hanging down the back
    for i, z in enumerate(np.linspace(J + .030, J - .150, 7)): P.append([sf.at(math.pi + x, z, (.012 + .038 * math.sin(math.pi * (i + .6) / 7.2)) * (1 - (abs(x) / .95) ** 3)) for x in np.linspace(-.85, .85, 9) * (1 - (i / 6.6) ** 3)])
    sh.grid(P, "TOP", .96)

# --- shoes ------------------------------------------------------------------------------------
def hull(P):
    P = sorted(map(tuple, P)); 
    def half(Q):
        o = []
        for p in Q:
            while len(o) > 1 and (o[-1][0] - o[-2][0]) * (p[1] - o[-2][1]) - (o[-1][1] - o[-2][1]) * (p[0] - o[-2][0]) <= 0: o.pop()
            o.append(p)
        return o[:-1]
    return np.array(half(P) + half(P[::-1]))
def outline(P, c, n, grow):
    H = hull(P); R = []
    for a in np.arange(n) * math.tau / n:
        d = np.array([math.sin(a), -math.cos(a)]); best = 0
        for i in range(len(H)):
            p, q = H[i] - c, H[(i + 1) % len(H)] - c; e = q - p; k = d[0] * e[1] - d[1] * e[0]
            if abs(k) < 1e-12: continue
            t = (p[0] * e[1] - p[1] * e[0]) / k; u = (p[0] * d[1] - p[1] * d[0]) / k
            if t > 0 and -1e-6 <= u <= 1 + 1e-6: best = max(best, t)
        R.append(best + grow)
    R = np.array(R); return (np.roll(R, 1) + 2 * R + np.roll(R, -1)) / 4
HEEL = {"shoes_heel": .44, "shoes_stiletto": .56, "shoes_block": .38}      # how far the foot is tipped
def shoes(f, sex):
    w = sex == "f"; BB = B.BONE; W = f.c["weights"]; D = lambda *l: tuple(l)
    #        name        height sole  sole colour          clearance opening
    KINDS = {"sneaker": (.060, .024, (None, (.95, .95, .93)), .007), "runner": (.060, .030, ("ACCENT", 1), .007), "hitop": (.125, .024, (None, (.95, .95, .93)), .008), "skate": (.058, .020, (None, (.90, .86, .78)), .009), "boot": (.170, .032, ("SHOES", .5), .010), "combat": (.215, .040, ("SHOES", .45), .011), "ankle": (.115, .022, ("SHOES", .5), .007),
             "knee": (.375, .020, ("SHOES", .5), .008), "loafer": (.052, .014, ("SHOES", .55), .005), "oxford": (.058, .016, ("SHOES", .45), .005), "ballet": (.036, .006, ("SHOES", .6), .004), "heel": (.037, .008, ("SHOES", .6), .004), "stiletto": (.034, .007, ("SHOES", .6), .004), "block": (.040, .012, ("SHOES", .6), .004), "sandal": (0, .014, ("SHOES", .8), .004), "flipflop": (0, .012, ("SHOES", .8), .004)}
    for name, (high, sole, sole_col, clear) in KINDS.items():
        sh = Sheet(); skin = []; cover = set(); n = 22
        for s in "LR":
            foot = np.flatnonzero(W[:, [BB["foot_" + s], BB["toes_" + s], BB["shin_" + s]]].sum(1) > .5); P = f.P[foot]; ank = f.J["foot_" + s]; tip = f.J["tip_" + s]; floor = P[:, 2].min(); low = P[P[:, 2] < ank[2] * 1.05]
            d = tip - ank; d[2] = 0; d /= np.linalg.norm(d); mid = (low[:, :2].min(0) + low[:, :2].max(0)) / 2; heel = low[np.argmin(low @ d)]; toe0 = low[np.argmax(low @ d)]
            def ring(z, grow, full=False):
                if z < ank[2] * .95 or full: Q = low[low[:, 2] >= min(z, ank[2] * .80)] if not full else low; u = 0 if full else sstep(z, .02, ank[2] * .95)
                else: Q = P[np.abs(P[:, 2] - z) < .022]; u = 1
                Q = Q[:, :2]; c = lerp(mid, Q.mean(0), .5 if not full else 0); r = outline(Q, c, n, grow); a = np.arange(n) * math.tau / n; return [np.array([c[0] + math.sin(t) * q, c[1] - math.cos(t) * q, z]) for t, q in zip(a, r)]
            start = len(sh.X); lift = floor - sole + .004; dark = dict(slot=sole_col[0], shade=sole_col[1] if sole_col[0] else 1.0, lit=sole_col[1] if not sole_col[0] else (1, 1, 1)); g = clear + .003
            base = ring(floor + .012, g, True); at_z = lambda R, z, k=1.0: [np.array([*(np.mean(R, 0)[:2] + (p[:2] - np.mean(R, 0)[:2]) * k), z]) for p in R]
            if name == "sandal" or name == "flipflop": base = ring(floor + .012, .003, True)
            pr = sh.grid([at_z(base, lift, .97), at_z(base, lift + .003), at_z(base, floor + .006)], loop=True, **dark); sh.add([np.mean(at_z(base, lift), 0), *at_z(base, lift, .97)], [[0, (i + 1) % n + 1, i + 1] for i in range(n)], dark["slot"], dark["shade"] * .8, dark["lit"])
            if high:
                Z = [floor + .006, floor + .018, *[floor + lerp(.018, high, u) for u in ((.35, .7, 1) if high < .08 else (.2, .4, .6, .8, 1) if high < .2 else np.linspace(.09, 1, 9))]]; rows = []
                for i, z in enumerate(Z): rows.append(ring(z, clear + (.0015 if i < 2 else 0) - (.0 if i < len(Z) - 1 else .001)))
                sh.grid(rows, "SHOES", loop=True); inner = [p + (np.r_[np.mean(rows[-1], 0)[:2] - p[:2], 0]) * .10 + [0, 0, -.004] for p in rows[-1]]; sh.grid([rows[-1], inner], "SHOES", .55, loop=True)
                ins = lambda k: ring(floor + k, clear + .0025)
                if name in ("sneaker", "runner", "hitop", "skate", "boot", "combat", "oxford"): # laces over the instep
                    for k in np.linspace(.58, .95, 3) if high < .08 else np.linspace(.35, .92, 3 if high < .13 else 5): r = ring(floor + max(high * k, .034), clear + .001); a = [r[-2] * .55 + r[-1] * .45, r[0] + [0, 0, .002], r[2] * .55 + r[1] * .45]; sh.tube(a, .0024, *(("SHOES", .45) if name in ("boot", "oxford", "combat") else (None, 1.0, (.96, .96, .94))), n=4)
                if name in ("sneaker", "hitop"): r1, r2 = ins(.007), ins(.020); idx = [-4, -3, -2, -1, 0, 1, 2, 3, 4]; sh.grid([[r1[i] for i in idx], [r2[i] for i in idx]], None, 1.0, (.95, .95, .93)) # rubber toe
                if name in ("sneaker", "runner", "skate"): r1, r2 = ins(.024), ins(.036); [sh.grid([[r1[i] for i in idx], [r2[i + 1] for i in idx]], "ACCENT") for idx in ((5, 6, 7), (-8, -7, -6))]
                if name == "loafer": r1, r2 = ins(.034), ins(.046); idx = [-3, -2, -1, 0, 1, 2, 3]; sh.grid([[r1[i] for i in idx], [r2[i] for i in idx]], "SHOES", .7)
                if name in ("sneaker", "runner", "hitop", "skate", "oxford", "loafer"): # socks
                    rows = [ring(floor + z, .0032) for z in np.linspace(max(high - .014, .045), .152, 5)]; sh.grid(rows, None, 1.0, (.90, .90, .88) if name not in ("oxford", "loafer") else (.13, .13, .17), loop=True)
                far = (P - f.J["toes_" + s]) @ d; cover |= set(foot[(P[:, 2] < floor + high - .008) | (far > (-.004 if high > .05 else .012)) | ((P[:, 2] < .122) if name in ("sneaker", "runner", "hitop", "skate", "oxford", "loafer") else (P[:, 2] < 0))].tolist())
            else: # straps round the foot
                def strap(c0, wd, dirn, up=.0): # an arch over the foot at c0
                    e = np.array([-d[1], d[0], 0]); t = (P - c0) @ d; Q = P[(np.abs(t) < .012) & (P[:, 2] < ank[2] * 1.3)]; b = Q @ e; bc = (b.min() + b.max()) / 2; rows = []
                    for o in (-wd / 2, wd / 2):
                        row = []
                        for a in np.linspace(-1.75, 1.75, 11): v = np.array([math.sin(a), math.cos(a)]); r = max(((Q @ e - bc) * v[0] + (Q[:, 2] - floor - .012) * v[1]).max(), 0) + .0035; row.append(c0 * [1, 1, 0] + d * (o + dirn * math.cos(a)) + e * (bc - c0 @ e + v[0] * r) + [0, 0, max(floor + .012 + v[1] * r, floor + .002)])
                        rows.append(row)
                    sh.grid(rows, "SHOES")
                ball_ = f.J["toes_" + s]
                if name == "sandal": strap(ball_ + d * .010, .020, 0); strap(ball_ - d * .035, .012, .0); r1, r2 = ring(ank[2] + .004, .0035), ring(ank[2] + .018, .0035); sh.grid([r1, r2], "SHOES", loop=True)
                else: strap(ball_ + d * .012, .014, .020)
            if "shoes_" + name in HEEL: # the heel stands upright once the foot is tipped
                p = HEEL["shoes_" + name]; hc = heel * [1, 1, 0] + d * (.024 if name != "block" else .028) + [0, 0, lift + .006]; ball_ = f.J["toes_" + s]; L = (ball_ - hc) @ d; hgt = L * math.sin(p) + .004; down = d * math.sin(p) + np.array([0, 0, -math.cos(p)])
                r0, r1 = {"heel": (.021, .008), "stiletto": (.019, .0045), "block": (.025, .021)}[name]; sh.tube([hc + down * hgt * u for u in (0, .25, .6, 1.0)], [r0, lerp(r0, r1, .55), lerp(r0, r1, .85), r1], "SHOES", .92, n=8); sh.disc(hc + down * hgt, down, r1, .001, "SHOES", .4)
            X = np.array(sh.X[start:]); q = np.zeros((len(X), len(BB))); al = (X - f.J["toes_" + s]) @ d; t = sstep(al, -.012, .012) * (X[:, 2] < ank[2] * .9); up = sstep(X[:, 2], ank[2] * .80, ank[2] * 1.45); q[:, BB["toes_" + s]] = t * (1 - up); q[:, BB["foot_" + s]] = (1 - t) * (1 - up); q[:, BB["shin_" + s]] = up; skin.append(q)
        fw = W[:, [BB[b + s] for b in ("foot_", "toes_", "shin_") for s in "LR"]].sum(1) > .5; sh.emit("shoes_" + name, f, sex, np.r_[fw, np.zeros(len(f.P) - f.n, bool)], np.concatenate(skin), sorted(int(i) for i in cover), .45 if high > .1 and name != "knee" else .7, 55, 6, .02)

def glasses(f, sex):
    """Frames that sit on the nose and reach the ears."""
    J = f.J; e = (J["eye_L"] + J["eye_R"]) / 2; hd = f.P[:f.n][f.head[:f.n] > .5]; nose = hd[np.abs(hd[:, 0]) < .006]; br = nose[np.argmin(np.abs(nose[:, 2] - e[2] - .002))]; ex = abs(J["eye_L"][0]); side = hd[np.abs(hd[:, 2] - e[2]) < .012]; wide = np.abs(side[:, 0]).max(); ear = J["head"][1] + .012; ok = np.r_[(f.head[:f.n] > .5) & (f.P[:f.n, 2] > e[2] - .05), np.zeros(len(f.P) - f.n, bool)]
    def heart(a): x = math.sin(a) ** 3; return x * 1.05, (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a)) / 15 + .1
    sq = lambda p, w, h, tilt=0.0, low=0.0: (lambda a: (math.copysign(abs(math.sin(a)) ** p, math.sin(a)) * w * (1 - low * (1 - math.cos(a)) / 2), math.copysign(abs(math.cos(a)) ** p, math.cos(a)) * h + tilt * math.sin(a)))
    KINDS = {"round": (sq(1, 1, 1), .0205, .0011, "METAL", None), "square": (sq(.55, 1.12, .82), .0205, .0019, "ACCENT", None), "aviator": (sq(.80, 1.12, 1.0, .06, .22), .0225, .0009, "METAL", (.10, .13, .12)), "cat": (sq(.70, 1.12, .78, .22), .0205, .0021, "ACCENT", None), "shades": (sq(.60, 1.15, .84, .04), .0225, .0022, None, (.03, .03, .035)), "heart": (heart, .0215, .0018, "ACCENT", (.45, .08, .14))}
    for name, (shape, r, th, slot, lens) in KINDS.items():
        sh = Sheet(); y0 = br[1] - .0065; lit = (.06, .05, .05)
        for s in (1, -1):
            c = np.array([s * (ex + .0015), y0, e[2] - .003]); wrap = lambda x: .55 * max(0, abs(x) - .022) + .0 # follows the curve of the face
            P = [c + [s * q[0] * r, wrap(ex + q[0] * r), q[1] * r] for q in map(shape, np.arange(18) * math.tau / 18)]
            sh.tube(P, th, slot, .8 if slot == "ACCENT" else 1.0, lit, 4, loop=True)
            if lens: sh.add([c + [0, wrap(ex), 0], *P], [[0, i + 1, (i + 1) % 18 + 1][::s] for i in range(18)], None, 1.0, lens)
            out = max(P, key=lambda p: p[0] * s); hinge = out + [0, .001, .004]; sh.tube([hinge, [s * (wide + .004), hinge[1] + .012, hinge[2]], [s * (wide + .003), ear - .01, e[2] + .002], [s * (wide + .001), ear + .010, e[2] - .012]], th * 1.1, slot, .8 if slot == "ACCENT" else 1.0, lit, 4)
        a = ex - r * .82; sh.tube([[-a, y0 + .001, e[2] + .003], [0, y0 - .002, e[2] + .006], [a, y0 + .001, e[2] + .003]], th * 1.1, slot, .8 if slot == "ACCENT" else 1.0, lit, 4)
        skin = np.zeros((len(sh.X), len(B.BONE))); skin[:, B.BONE["head"]] = 1; sh.emit("glasses_" + name, f, sex, ok, skin, layer=2, angle=60)
