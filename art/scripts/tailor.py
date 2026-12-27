"""Cuts clothes out of the body surface. A Shell starts as a patch of the cage, is cut along lines
(hems, necklines, armholes), pushed outwards, draped and given a hem. Every point remembers which cage
points it hangs on, so the garment follows any figure."""
import math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import body as B

TH, ZN = 64, 72
def lerp(a, b, t): return a + (b - a) * t
def sstep(x, a, b): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def vertex_normals(P, T):
    n = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); N = np.zeros_like(P)
    for k in range(3): np.add.at(N, T[:, k], n)
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)

class Figure:
    """The body that a set of clothes is cut for."""
    def __init__(self, c, **shape):
        self.c = c; self.P = B.body_of(c, **shape); self.T = c["parts"]["skin"]; self.J = {k: self.P[i] for k, i in c["joints"].items()}
        n = c["count"]; self.n = n; self.N = vertex_normals(self.P, self.T); W = c["weights"]; J = self.J; P = self.P
        w = lambda *names: W[:, [B.BONE[x] for x in names]].sum(1)
        fingers = lambda S: [b for b in B.BONES if b.endswith(S) and b.split("_")[0].rstrip("2") in ("hand", "thumb", "index", "middle", "ring")]
        self.arm = np.full(len(P), -.02); self.wrist = np.full(len(P), -.5); self.arm_len = {}
        for S in "LR":
            s, e, h = J["shoulder_" + S], J["arm_" + S], J["fore_" + S]; h2 = J["hand_" + S]; d = (h - e) / np.linalg.norm(h - e); d2 = (h2 - h) / np.linalg.norm(h2 - h)
            aw = w("arm_" + S, "fore_" + S, *fingers(S)); t = (P[:n] - e) @ d; far = (P[:n] - h) @ d2
            L1 = np.linalg.norm(h - e); L2 = np.linalg.norm(h2 - h); self.arm_len[S] = (L1, L2)
            along = np.where(far > 0, 1 + far / L2, t / L1); on = aw > .12
            self.arm[:n] = np.where(on, along, np.where(self.arm[:n] > -.02, self.arm[:n], np.minimum(self.arm[:n], np.where(np.sign(P[:n, 0]) == np.sign(e[0]), np.minimum(t / L1, -.02), self.arm[:n]))))
        E = np.concatenate([self.T[:, [0, 1]], self.T[:, [1, 2]], self.T[:, [2, 0]]]); many = np.maximum(np.bincount(E.ravel(), minlength=n), 1) # an even line where sleeves begin
        for _ in range(7): S_ = np.bincount(E[:, 0], self.arm[E[:, 1]], n) + np.bincount(E[:, 1], self.arm[E[:, 0]], n); m = np.abs(self.arm[:n]) < .35; self.arm[:n] = np.where(m, self.arm[:n] * .4 + S_ / many * .6, self.arm[:n])
        self.is_arm = self.arm > 0; self.head = np.zeros(len(P)); self.head[:n] = w("head", "jaw", *[b for b in B.BONES if b[:3] in ("lid", "bro", "smi", "eye")])
        z = lambda j: J[j][2]
        self.crotch = z("thigh_L") - .075; self.hip = z("thigh_L"); self.knee = z("shin_L"); self.ankle = z("foot_L"); self.neck = z("neck"); self.chest = z("chest"); self.shoulder = z("arm_L")
        # Radius of the trunk (without arms) seen from its middle line, by height and direction; 0 = front, pi/2 = left
        ok = ~self.is_arm[self.T].any(1) & (self.head[self.T].max(1) < .5); bvh = BVHTree.FromPolygons(P[:n].tolist(), self.T[ok].tolist())
        self.z0, self.z1 = self.crotch - .02, self.neck + .05; self.R = np.zeros((ZN, TH)); trunk = np.unique(self.T[ok]); self.axis = np.zeros(ZN)
        for i in range(ZN):
            q = lerp(self.z0, self.z1, i / (ZN - 1)); near = trunk[np.abs(P[trunk, 2] - q) < .03]; self.axis[i] = (P[near, 1].min() + P[near, 1].max()) / 2
            for j in range(TH):
                a = math.tau * j / TH; hit = bvh.ray_cast(Vector((0, self.axis[i], q)) + Vector((math.sin(a), -math.cos(a), 0)) * .6, Vector((-math.sin(a), math.cos(a), 0)), .6); self.R[i, j] = .6 - hit[3] if hit[0] else np.nan
        for i in range(ZN):
            r = self.R[i]; bad = np.isnan(r); self.R[i, bad] = np.interp(np.flatnonzero(bad), np.flatnonzero(~bad), r[~bad], period=TH) if (~bad).any() else .06
        waist = [i for i in range(ZN) if self.hip + .04 < lerp(self.z0, self.z1, i / (ZN - 1)) < self.chest + .05]; self.waist = lerp(self.z0, self.z1, min(waist, key=lambda i: self.R[i, TH // 4]) / (ZN - 1)) if waist else self.hip + .12
    def polar(self, X):
        f = np.clip((X[:, 2] - self.z0) / (self.z1 - self.z0) * (ZN - 1), 0, ZN - 1.001); i = f.astype(int); ax = lerp(self.axis[i], self.axis[i + 1], f - i)
        return f, ax, np.arctan2(X[:, 0], -(X[:, 1] - ax)) % math.tau, np.hypot(X[:, 0], X[:, 1] - ax)
    def look(self, table, f, a):
        i = f.astype(int); g = a / math.tau * TH; j = g.astype(int) % TH; u, v = f - i, g - g.astype(int); k = (j + 1) % TH; i2 = np.minimum(i + 1, ZN - 1)
        return lerp(lerp(table[i, j], table[i, k], v), lerp(table[i2, j], table[i2, k], v), u)
    def draped(self, slope, hollow=1.0):
        """The trunk with cloth hanging from its widest places; slope = how fast it may fall back in (m per m)."""
        G = self.R.copy(); dz = (self.z1 - self.z0) / (ZN - 1)
        for i in range(ZN - 2, -1, -1): G[i] = np.maximum(G[i], G[i + 1] - slope * dz)
        a = np.arange(TH) * math.tau / TH
        if hollow: # cloth spans hollows, such as between the breasts or along the spine
            for i in range(ZN):
                x, y = np.sin(a) * G[i], np.cos(a) * G[i]
                sup = np.array([(x * math.sin(b) + y * math.cos(b)).max() for b in a]); d = np.cos(a[:, None] - a[None, :]); hull = np.where(d > .05, sup[None, :] / np.maximum(d, .05), 9).min(1); G[i] = lerp(G[i], np.maximum(G[i], hull), hollow)
        for _ in range(2): G[1:-1] = np.maximum(self.R[1:-1], (G[:-2] + 2 * G[1:-1] + G[2:]) / 4)
        return G

class Shell:
    def __init__(self, fig, keep=None, polys=None):
        self.f = fig; T = fig.T; self.W = [{i: 1.0} for i in range(fig.n)]
        self.polys = [list(t) for t in (T if keep is None else T[keep(T)])]; self.tag = [0] * len(self.polys)
    def field(self, v):
        return np.array([sum(w * v[i] for i, w in r.items()) for r in self.W])
    def cut(self, v, both=0):
        """Keeps what lies where the field is negative; both=tag keeps the rest too, marked with the tag."""
        v = self.field(np.asarray(v, float)); v = np.where(np.abs(v) < 1e-7, 1e-7, v); new = {}; polys, tags = [], []
        def mid(a, b):
            k = (min(a, b), max(a, b))
            if k not in new:
                t = v[a] / (v[a] - v[b]); r = {}
                for i, w in self.W[a].items(): r[i] = r.get(i, 0) + w * (1 - t)
                for i, w in self.W[b].items(): r[i] = r.get(i, 0) + w * t
                new[k] = len(self.W); self.W.append(r)
            return new[k]
        for p, tg in zip(self.polys, self.tag):
            for side, t2 in ((-1, tg), (1, both)):
                if side == 1 and not both: continue
                q = []
                for a, b in zip(p, p[1:] + p[:1]):
                    if v[a] * side > 0: q.append(a)
                    if (v[a] > 0) != (v[b] > 0): q.append(mid(a, b))
                if len(q) >= 3: polys.append(q); tags.append(t2)
        self.polys, self.tag = polys, tags; return self
    def pack(self):
        used = sorted({i for p in self.polys for i in p}); m = {o: k for k, o in enumerate(used)}; self.W = [self.W[i] for i in used]; self.polys = [[m[i] for i in p] for p in self.polys]
        self.T = np.array([[p[0], p[i], p[i + 1]] for p in self.polys for i in range(1, len(p) - 1)]); self.Ttag = np.array([t for p, t in zip(self.polys, self.tag) for _ in range(len(p) - 2)])
        P = self.f.P; self.X0 = np.array([sum(w * P[i] for i, w in r.items()) for r in self.W]); N = self.f.N; self.N0 = np.array([sum(w * N[i] for i, w in r.items()) for r in self.W]); self.N0 /= np.maximum(np.linalg.norm(self.N0, axis=1, keepdims=True), 1e-9)
        E = {}
        for t in self.T:
            for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])): E[(a, b)] = E.get((a, b), 0) + 1
        self.rim = [(a, b) for a, b in E if (b, a) not in E]; self.edge = np.zeros(len(self.W), bool)
        for a, b in self.rim: self.edge[[a, b]] = True
        n = len(self.W); self.nb = [[] for _ in range(n)]
        for a, b in E: self.nb[a].append(b); self.nb[b].append(a)
        self.nb = [sorted(set(x)) for x in self.nb]; self.X = self.X0.copy(); self.arm = self.field(self.f.arm); return self
    def grow(self, off, relax=2, least=.6):
        self.off = float(np.min(off))
        """Pushes the cloth off the skin and lets it settle smoothly without touching the body again."""
        off = np.broadcast_to(np.asarray(off, float), (len(self.W),)); self.X = self.X0 + self.N0 * off[:, None]; k = max(map(len, self.nb)); I = np.array([x + [i] * (k - len(x)) for i, x in enumerate(self.nb)])
        for _ in range(relax):
            M = self.X[I].mean(1); M[self.edge] = self.X[self.edge]; X = (self.X + M) / 2; d = ((X - self.X0) * self.N0).sum(1); self.X = X + self.N0 * np.maximum(0, off * least - d)[:, None]
        return self
    def drape(self, slope, off, hollow=1.0, table=None, only=None):
        G = self.f.draped(slope, hollow) if table is None else table; f, ax, a, r = self.f.polar(self.X); g = self.f.look(G, f, a) + off
        k = (1 - sstep(self.arm, -.25, .05)) * (1 if only is None else only); r2 = np.maximum(r, g); s = lerp(1, r2 / np.maximum(r, 1e-6), k); self.X[:, 0] *= s; self.X[:, 1] = ax + (self.X[:, 1] - ax) * s; return self
    def tube(self, S, joints, radius, squash=1.0):
        """Widens a sleeve or trouser leg to at least radius(t); t runs 0..1..2 along the joints."""
        J = self.f.J; a, b, c = (J[j + "_" + S] for j in joints); sgn = 1 if S == "L" else -1
        side = self.X0[:, 0] * sgn > -.002
        if joints[0] == "arm": side &= self.arm > -.02
        X = self.X; d1, d2 = b - a, c - b; L1, L2 = np.linalg.norm(d1), np.linalg.norm(d2); u = np.clip((X - a) @ d1 / L1 ** 2, 0, 1); v = np.clip((X - b) @ d2 / L2 ** 2, 0, 1.3); t = np.where(v > 0, 1 + v, u)
        A = a + d1 * u[:, None] + d2 * v[:, None]; D = X - A; r = np.linalg.norm(D, axis=1); want = np.array([radius(q) for q in t]); k = np.maximum(1, want / np.maximum(r, 1e-6))
        self.X = np.where(side[:, None], A + D * k[:, None], X); return self
    def thick(self, d=.006, inward=.004):
        """Folds the rim inwards, so edges look like cloth and not like paper."""
        n = len(self.W); m = {}
        for i in np.flatnonzero(self.edge): m[i] = len(self.W); self.W.append(self.W[i])
        ids = list(m); Y = self.X[ids] - self.N0[ids] * d; toward = np.array([self.X[self.nb[i]].mean(0) for i in ids]) - self.X[ids]; toward /= np.maximum(np.linalg.norm(toward, axis=1, keepdims=True), 1e-9)
        self.X = np.concatenate([self.X, Y + toward * inward]); tag = {}
        for t, g in zip(self.T, self.Ttag):
            for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])): tag[(a, b)] = g
        T = []; G = []
        for a, b in self.rim: T += [[b, a, m[a]], [b, m[a], m[b]]]; G += [tag[(a, b)]] * 2
        self.T = np.concatenate([self.T, np.array(T).reshape(-1, 3)]); self.Ttag = np.concatenate([self.Ttag, np.array(G, int)]); return self
    def covers(self):
        """Cage points that are safely hidden: inside the patch and not next to its rim."""
        out = set()
        for i, r in enumerate(self.W[:len(self.nb)]):
            if len(r) == 1 and not self.edge[i] and not any(self.edge[j] for j in self.nb[i]): out.add(next(iter(r)))
        return out
