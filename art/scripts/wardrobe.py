"""Every piece of clothing, cut for a woman's and a man's figure with the tools in tailor.py."""
import math
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree
import body as B
import gear as G
from tailor import Figure, Shell, lerp, sstep, vertex_normals

SLOT = G.SLOT
PARTS = {}        ## (name, sex) -> dict, see emit()
WOMAN = dict(female=1.0, f_ideal=.5, f_hourglass=.35, f_bust=.15)
MAN = dict(male=1.0, m_ideal=.5)

def top4(rows):
    I = np.zeros((len(rows), 4), int); W = np.zeros((len(rows), 4))
    for k, r in enumerate(rows):
        q = sorted(r.items(), key=lambda x: -x[1])[:4]; t = sum(w for _, w in q)
        for j, (i, w) in enumerate(q): I[k, j] = i; W[k, j] = w / t
    return I, W

def emit(name, fig, sex, W, X, T, slot, shade, skin=None, covers=(), layer=1, angle=55, literal=None):
    """Stores a piece: per point the 4 cage points it hangs on, the offset from them, normal, colour slot and shade.
    slot, shade: per triangle. skin: optional bone weights per point; otherwise those of the cage."""
    I, w = top4(W); T = np.asarray(T); slot = np.broadcast_to(slot, (len(T),)); shade = np.broadcast_to(np.asarray(shade, float), (len(T),))
    n = np.cross(X[T[:, 1]] - X[T[:, 0]], X[T[:, 2]] - X[T[:, 0]]); size = np.linalg.norm(n, axis=1); ok = size > 1e-10; T, n, slot, shade, size = T[ok], n[ok], slot[ok], shade[ok], size[ok]; u = n / size[:, None]
    if literal is not None: literal = np.asarray(literal)[ok]
    at = [[] for _ in X]
    for k, t in enumerate(T):
        for i in t: at[i].append(k)
    lim = math.cos(math.radians(angle)); new = {}; idx = np.zeros_like(T); src = []; nor = []; sl = []; sh = []; li = []
    for k, t in enumerate(T):
        for c, i in enumerate(t):
            q = [j for j in at[i] if u[j] @ u[k] > lim]; m = n[q].sum(0); m /= max(np.linalg.norm(m), 1e-12); key = (i, slot[k], round(shade[k], 3), *np.rint(m * 6).astype(int), *((tuple(literal[k])) if literal is not None else ()))
            if key not in new: new[key] = len(src); src.append(i); nor.append(m); sl.append(slot[k]); sh.append(shade[k]); li.append(literal[k] if literal is not None else (1, 1, 1))
            idx[k, c] = new[key]
    if len(covers): # no lone uncovered points in the middle of a garment
        c = np.zeros(fig.n, bool); c[[i for i in covers if i < fig.n]] = True; E = np.concatenate([fig.T[:, [0, 1]], fig.T[:, [1, 2]], fig.T[:, [2, 0]]]); g = np.arange(fig.n); open_ = ~c[E].any(1)
        for _ in range(60): m = np.minimum(g[E[open_, 0]], g[E[open_, 1]]); np.minimum.at(g, E[open_, 0], m); np.minimum.at(g, E[open_, 1], m)
        size = np.bincount(g, minlength=fig.n); covers = np.flatnonzero(c | (size[g] <= 5)).tolist()
    src = np.array(src); P = fig.P; off = X - (P[I] * w[:, :, None]).sum(1)
    if skin is None: skin = (fig.c["weights"][np.minimum(I, fig.n - 1)] * w[:, :, None]).sum(1)
    b = np.argsort(-skin, axis=1)[:, :4]; bw = np.take_along_axis(skin, b, 1); bw /= np.maximum(bw.sum(1, keepdims=True), 1e-9)
    PARTS[(name, sex)] = dict(ref=I[src], refw=w[src], off=off[src], normal=np.array(nor), slot=np.array(sl), shade=np.array(sh), color=np.array(li, float), bones=b[src], weights=bw[src], index=idx, covers=sorted(covers), layer=layer, rest=X[src])

def rgb(h): h = h.lstrip("#"); return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))

# --- lines on the body ----------------------------------------------------------------------
class Lines:
    def __init__(self, f):
        self.f = f; P = f.P; self.x, self.y, self.z = np.abs(P[:, 0]), P[:, 1], P[:, 2]; n = f.J["neck"]; self.n = n; self.d = n[2]
        self.collar = self.z - (n[2] + .012 + .55 * (self.y - n[1])); sh = f.J['arm_L']; self.shoulder = np.hypot(self.x - abs(sh[0]) - .01, (self.z - sh[2]) * np.where(self.z < sh[2], .72, 1.2)); self.is_front = self.y < n[1] + .01
    def crew(self, low=0.0): return self.collar + low
    def vee(self, depth, wide=.30, low=.0):
        v = self.z - (self.d - depth + self.x / wide * .10); return np.where(self.is_front, np.maximum(self.collar + low, np.minimum(v, .2)), self.collar + low)
    def scoop(self, depth, wide=.085, back=.03):
        q = self.z - (self.d - depth + (self.x / wide) ** 2 * .055); b = self.z - (self.d + .01 - back + (self.x / wide) ** 2 * .05); return np.where(self.y < self.n[1] - .005, np.maximum(self.collar, q), np.maximum(self.collar, b))
    def below(self, z): return z - self.z
    def above(self, z): return self.z - z

def shell(f, *cuts, arms=None, head=True):
    s = Shell(f); w = f.head
    if arms == "none": s.cut(f.arm - .03)
    for c in cuts: s.cut(c) if not isinstance(c, tuple) else s.cut(c[0], c[1])
    return s
def finish_shell(name, f, sex, s, slots, layer, extra_cover=(), skin=None, thick=.006, above=None):
    """slots: tag -> (slot, shade)."""
    cover = s.covers() | set(extra_cover); cover = cover if above is None else {i for i in cover if f.P[i, 2] > above}; s.thick(min(thick, s.off * .75)); sl = np.array([SLOT[slots[t][0]] for t in s.Ttag]); sh = np.array([1 + slots[t][1] for t in s.Ttag]); emit(name, f, sex, s.W, s.X, s.T, sl, sh, covers=cover, layer=layer, skin=skin)

def seam(s, off, sleeve=False):
    """Garment and sleeve are cut along the same line; there both keep the same distance, so they meet edge to edge."""
    k = (1 - sstep(s.arm, .05, .30) if sleeve else sstep(s.arm, -.22, .0))[:, None]; s.X += (s.X0 + s.N0 * off - s.X) * k
SEAM = lambda w, kind: {"fit": .0055 if w else .0085, "sweater": .011, "jacket": .012, "puffy": .021}[kind]
def flare(f, s, much): # hangs clear of what is worn below
    ax = f.polar(s.X)[1]; o = s.X - np.c_[np.zeros(len(s.X)), ax, s.X[:, 2]]; o /= np.maximum(np.linalg.norm(o, axis=1, keepdims=True), 1e-9); s.X += o * (much * (1 - sstep(s.X[:, 2], f.hip + .03, f.hip + .13)) * (s.arm < 0))[:, None]

# --- tops -----------------------------------------------------------------------------------
def tops(f, sex):
    n = f.n; m = (f.P[:n, 2] > f.chest - .05) & (f.P[:n, 2] < f.shoulder) & ~f.is_arm[:n]; apex = f.P[:n][m][np.argmin(f.P[:n][m][:, 1]), 2]
    L = Lines(f); w = sex == "f"; hem = f.hip + (.035 if w else .01); wear = f.waist if w else f.hip + .075; fit = .0055 if w else .0085; hang = .27 if w else .16
    def make(name, neck, low=hem, tuck=False, off=fit, slope=hang, band=.016, slots=None, arms="none", hollow=1.0, relax=3, layer=1, hemband=0.0, armhole=0.0):
        s = Shell(f).cut(f.arm - .03).cut(neck).cut(L.below(low))
        if armhole: s.cut(armhole - L.shoulder)
        if band: s.cut(neck + band, 1)
        if hemband: s.cut(L.below(low + hemband), 2)
        s.pack().grow(off, relax); s.drape(slope, off * .9, hollow)
        if low <= hem: ax = f.polar(s.X)[1]; o = s.X - np.c_[np.zeros(len(s.X)), ax, s.X[:, 2]]; o /= np.maximum(np.linalg.norm(o, axis=1, keepdims=True), 1e-9); s.X += o * (.0075 * (1 - sstep(s.X[:, 2], f.hip + .02, f.hip + .11)) * (s.arm < 0))[:, None] # hangs over the waistband
        if not armhole: seam(s, SEAM(w, "sweater" if name in ("top_sweater", "top_hoodie") else "fit"))
        if tuck: line = f.waist - .010 if w else f.hip + .090; k = (1 - sstep(s.X0[:, 2], line, line + .028))[:, None]; s.X += (s.X0 + s.N0 * .0012 - s.X) * k # goes into the waistband
        finish_shell(name, f, sex, s, slots or {0: ("TOP", 0), 1: ("TOP", -.13), 2: ("TOP", -.13)}, layer, above=(f.waist if w else f.hip + .095) if tuck else None); return s
    make("top_tee", L.crew(.012)); make("top_long", L.crew(.006)); make("top_vneck", L.vee(.105 if w else .075, .28, .008))
    make("top_shirt", L.crew(.0), low=wear - .03, tuck=True, slope=.30 if w else .2, off=fit + .002); make("top_polo", L.crew(.002)); make("top_blouse", L.vee(.075, .22, .004), low=wear - .03, tuck=True, slope=.18, off=fit + .003)
    make("top_turtle", L.crew(-.055), band=.05, off=.005 if w else .007, slope=.55 if w else .3)
    make("top_tank", L.scoop(.105 if w else .085, .080), armhole=.075 if w else .070, off=.004 if w else .007, slope=.8 if w else .3)
    make("top_crop", L.scoop(.05), low=min(f.waist - .012, apex - .085), hemband=.016, off=.005, slope=.55)
    make("top_strapless", np.maximum(L.z - (f.shoulder - .072 + .012 * np.cos(L.x * 42)), -9), low=hem, off=.0035, slope=1.0, hollow=.35 if w else 0, armhole=.045)
    make("top_bra", L.scoop(.095, .075, .05), low=min(f.chest - (.055 if w else .03), apex - .080), hemband=.02, armhole=.085, off=.0035, slope=1.2, hollow=.55, band=.010)
    make("top_offshoulder", np.maximum(L.z - (f.shoulder + .012), -9), armhole=0, off=.005, slope=.5)
    make("top_sweater", L.crew(.0), low=hem - .02, off=.014 if w else .017, slope=.16, band=.022, hemband=.045, relax=6)
    s = make("top_hoodie", L.crew(-.004), low=hem - .02, off=.017 if w else .020, slope=.10, band=0, hemband=.045, relax=8)

def sleeves(f, sex):
    w = sex == "f"; ends = {"short": .62, "cap": .28, "rolled": 1.12, "long": 1.98, "jacket": 1.99, "sweater": 1.98, "puffy": 1.98, "bell": 1.75}
    r = np.linalg.norm(f.J["hand_L"] - f.J["arm_L"]) / .5
    wide = {"short": lambda t: (.052 if w else .066) * min(1, t * 3 + .5), "cap": lambda t: .02, "rolled": lambda t: .050 if t < 1 else .046, "long": lambda t: lerp(.046, .034, min(1, max(0, t - .3) / 1.6)) if w else lerp(.058, .040, min(1, max(0, t - .3) / 1.6)),
            "jacket": lambda t: (.058 if w else .066) * lerp(1, .70, min(1, t / 1.9)), "sweater": lambda t: (.056 if w else .064) * lerp(1, .74, min(1, t / 1.9)) * (1 if t < 1.8 else .72), "puffy": lambda t: (.078 if w else .088) * (1 - .10 * abs(math.sin(t * 9))) * (1 if t < 1.86 else .5), "bell": lambda t: .046 + max(0, t - .9) * .075}
    base = {"short": .0055 if w else .0085, "cap": .0055, "long": .0055 if w else .0085, "rolled": .0075, "jacket": .017, "sweater": .014, "puffy": .024, "bell": .0055}
    for n, end in ends.items():
        s = Shell(f).cut(.03 - f.arm).cut(f.arm - end); cuff = {"rolled": .16, "sweater": .16, "puffy": .10, "long": .12, "short": .05, "cap": .05}.get(n, 0)
        if cuff: s.cut(f.arm - end + cuff, 1)
        s.pack().grow(base[n] * (1 if not n == "rolled" else 1), 3)
        for S in "LR": s.tube(S, ("arm", "fore", "hand"), lambda t: wide[n](t) * min(1, .55 + t * 2.2) * r)
        seam(s, SEAM(w, n if n in ("jacket", "sweater", "puffy") else "fit"), True)
        finish_shell("sleeve_" + n, f, sex, s, {0: ("SLEEVE", 0), 1: ("SLEEVE", .10 if n == "rolled" else -.10)}, 1)

# --- trousers and skirts --------------------------------------------------------------------
def legs(f, sex):
    L = Lines(f); w = sex == "f"; top = f.waist - .015 if w else f.hip + .085; k = f.knee / .47
    def make(name, end, wide, off=.006, slot="BOTTOM", belt=.034, cuff=0.0, relax=3, slope=.5, thick=.006, layer=.5):
        drop = max(0, f.ankle + .012 - end); end += drop
        s = Shell(f).cut(np.where(f.is_arm, 1.0, -1.0)).cut(L.above(top)).cut(L.below(end))
        if belt: s.cut(L.above(top - belt), 1)
        if cuff: s.cut(L.below(end + cuff), 2)
        s.pack().grow(off, relax)
        if wide:
            for S in "LR": s.tube(S, ("thigh", "shin", "foot"), lambda t: wide(t) * k)
        if drop: s.X[:, 2] -= drop * sstep(s.X0[:, 2], f.knee - .06, end)
        s.drape(slope, off * .8, 1.0, only=sstep(s.X0[:, 2], f.crotch + .02, f.hip)); finish_shell(name, f, sex, s, {0: (slot, 0), 1: ("BELT" if belt else slot, 0), 2: (slot, -.13)}, layer, thick=thick)
    a = f.ankle; g = lambda *p: (lambda t: float(np.interp(t, [q[0] for q in p], [q[1] for q in p])))
    if w:
        make("legs_slim", a - .012, None, .0045); make("legs_straight", a - .060, g((0, 0), (.45, .070), (1, .066), (2, .072)), .006); make("legs_wide", a - .074, g((0, 0), (.4, .088), (1, .098), (2, .112)), .007); make("legs_flare", a - .074, g((0, 0), (.9, .0), (1.15, .062), (2, .108)), .0045)
        make("legs_joggers", a + .015, g((0, 0), (.4, .082), (1, .074), (1.7, .064), (1.9, .044), (2, .042)), .008, cuff=.05); make("legs_shorts", f.knee + .17, g((0, 0), (.3, .090), (1, .104)), .007); make("legs_hotpants", f.crotch - .012, None, .006)
        make("legs_highwaist", a + .01, g((0, 0), (.4, .076), (1, .070), (2, .060)), .005)
    else:
        make("legs_slim", a - .030, g((0, 0), (.4, .076), (1, .062), (2, .050)), .006); make("legs_straight", a - .060, g((0, 0), (.4, .086), (1, .078), (2, .078)), .008); make("legs_wide", a - .074, g((0, 0), (.4, .098), (1, .104), (2, .112)), .009); make("legs_flare", a - .074, g((0, 0), (.4, .078), (.95, .062), (2, .108)), .006)
        make("legs_joggers", a + .015, g((0, 0), (.4, .092), (1, .082), (1.7, .070), (1.9, .048), (2, .046)), .010, cuff=.05); make("legs_shorts", f.knee + .045, g((0, 0), (.3, .096), (1, .110)), .009); make("legs_hotpants", f.crotch - .04, None, .007); make("legs_highwaist", a + .005, g((0, 0), (.4, .088), (1, .080), (2, .064)), .007)
    make("legs_tights", a - .02, None, .0022, "LEGWEAR", belt=0, relax=0, thick=.002, layer=0); make("legs_leggings", a + .02, None, .0028, "LEGWEAR", belt=0, relax=0, thick=.002)

def nearest(f, X, ok, k=6, soft=.035):
    """Ties free-standing pieces to the closest cage points, softly."""
    ids = np.flatnonzero(ok[:f.n]); kd = KDTree(len(ids))
    for i in ids: kd.insert(f.P[i], int(i))
    kd.balance(); rows = []
    for x in X:
        q = kd.find_n(Vector(x), k); d0 = q[0][2]; rows.append({i: math.exp(-(d - d0) / soft) for _, i, d in q})
    return rows

def drape_skin(f, X):
    """Skirts and coat tails follow both legs, the front most of all, so knees do not poke through and laps stay covered."""
    W = np.zeros((len(X), len(B.BONE))); n = B.BONE; z = X[:, 2]; lap = 1 - sstep(X[:, 1], -.06, .06); t = (.66 + .30 * lap) * (1 - sstep(z, f.crotch - .13 + .11 * lap, f.hip + .01 + .03 * lap)); l = sstep(X[:, 0], -.11, .11); up = sstep(z, f.hip + .04, f.waist + .06)
    W[:, n["thigh_L"]] = t * l; W[:, n["thigh_R"]] = t * (1 - l); W[:, n["hips"]] = (1 - t) * (1 - up); W[:, n["spine"]] = (1 - t) * up; return W

def hung(name, f, sex, rings, slot="BOTTOM", shade=0.0, arc=None, layer=1.5, cover_to=None, pleats=0, band=True, thick=.006, slope=.45, n=36, skin=True):
    """Cloth in rings around the trunk. rings: (height, offset from the draped body, extra width, extra depth). arc: opening at the front in radians."""
    G_ = f.draped(slope); X = []; m = n + 1 if arc else n; a = np.array([(arc + (math.tau - 2 * arc) * j / n) if arc else math.tau * j / n for j in range(m)])
    low = f.z0 + .001
    for z, off, ex, ey in rings:
        q = np.full(m, max(z, low)); pts = np.c_[np.zeros(m), np.zeros(m), q]; fl, ax, _, _ = f.polar(pts); r = f.look(G_, fl, a % math.tau) + off
        if pleats: r = r + (np.arange(m) % 2 * 2 - 1) * pleats * min(1, (rings[0][0] - z) / .12)
        X.append(np.c_[np.sin(a) * (r + ex), ax - np.cos(a) * (r + ey), np.full(m, z)])
    X = np.concatenate(X); T, sh, sl = [], [], []
    for i in range(len(rings) - 1):
        for j in range(n):
            p, q = i * m + j, i * m + (j + 1) % m; r, s = p + m, q + m; T += [[p, r, q], [q, r, s]]; dark = shade + (-.14 if pleats and j % 2 else 0); sh += [dark] * 2; sl += [SLOT["BELT" if band and i == 0 else slot]] * 2
    c = len(X); inner = X.copy(); cx = np.concatenate([np.full(m, f.polar(X[i * m:i * m + 1])[1][0]) for i in range(len(rings))]); d = np.c_[X[:, 0], X[:, 1] - cx, 0 * cx]; inner -= d / np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9) * thick
    last = (len(rings) - 1) * m; back = [[t[0] + c, t[2] + c, t[1] + c] for t in T]; k = len(T)
    for j in range(n): p, q = last + j, last + (j + 1) % m; back += [[p, p + c, q], [q, p + c, q + c]]
    if arc:
        for i in range(len(rings) - 1):
            for e, fl in ((0, 0), (m - 1, 1)): p, q = i * m + e, (i + 1) * m + e; back += [[p, p + c, q], [q, p + c, q + c]] if fl else [[p, q, p + c], [q, q + c, p + c]]
    X = np.concatenate([X, inner]); T += back; sh += [shade - .25] * (len(T) - k); sl += [SLOT[slot]] * (len(T) - k)
    rows = nearest(f, X, ~f.is_arm & (np.r_[f.head[:f.n], np.ones(len(f.P) - f.n)] < .5)); cover = set()
    if cover_to is not None: cover = set(np.flatnonzero(~f.is_arm[:f.n] & (f.P[:f.n, 2] > cover_to) & (f.P[:f.n, 2] < rings[0][0] - .012)).tolist())
    if arc: cover = {i for i in cover if f.P[i, 1] > -.01}
    emit(name, f, sex, rows, X, np.array(T), np.array(sl), 1 + np.array(sh), skin=drape_skin(f, X) if skin else None, covers=cover, layer=layer, angle=25 if pleats else 60)

def skirts(f, sex):
    w = f.waist - .01; h = f.hip; c = f.crotch; k = f.knee; o = .008
    A = lambda hem, grow, steps=4: [(w, .012, 0, 0), (w - .03, .012, 0, 0), (h, o, 0, 0)] + [(lerp(h, hem, t), o, grow * t ** .8, grow * .8 * t ** .8) for t in [(i + 1) / steps for i in range(steps)]]
    hung("skirt_mini", f, sex, [(w, .012, 0, 0), (w - .03, .012, 0, 0), (h, .009, 0, 0), (c, .010, 0, 0), (c - .06, .012, 0, 0), (c - .11, .012, .002, .002)], cover_to=c - .070, slope=.25); hung("skirt_aline", f, sex, A(k + .06, .075), cover_to=c - .08); hung("skirt_midi", f, sex, A(k - .16, .085, 5), cover_to=k + .15); hung("skirt_long", f, sex, A(f.ankle + .03, .10, 6), cover_to=k)
    hung("skirt_pencil", f, sex, [(w, .012, 0, 0), (w - .03, .012, 0, 0), (h, .009, 0, 0), (c, .010, 0, 0), (c - .07, .009, 0, 0), (c - .14, .007, 0, 0), (k + .02, -.008, 0, -.002)], cover_to=c - .15, slope=.2)
    hung("skirt_pleated", f, sex, A(k + .13, .065), cover_to=c - .06, pleats=.0065, n=48)

# --- jackets --------------------------------------------------------------------------------
def outers(f, sex):
    L = Lines(f); w = sex == "f"; h = f.hip; o = .019 if w else .022
    gap = lambda top, low: np.where(L.is_front, np.interp(L.z, [h - .1, f.chest + .02, f.shoulder + .02, f.neck], [low, low * 1.1 + .004, top, top]) - L.x, -1.0)
    def open_(name, low, wide=(.058, .020), off=o, slope=.30 if w else .16, slots=None, band=0.0, edge=0.0, neck=.0, layer=2, trim=None):
        g = gap(*wide); s = Shell(f).cut(f.arm - .03).cut(L.crew(neck)).cut(L.below(low)).cut(g)
        if edge: s.cut(g + edge, 1)
        if band: s.cut(L.below(low + band), 2)
        s.pack().grow(off, 5); s.drape(slope, off * .9); flare(f, s, .022 if w else .010); layer_ = layer
        if name != "outer_waistcoat": seam(s, SEAM(w, "sweater" if name == "outer_cardigan" else "jacket"))
        finish_shell(name, f, sex, s, slots or {0: ("OUTER", 0), 1: ("OUTER", -.13), 2: ("OUTER", -.13)}, layer_, thick=.010)
    def closed(name, low, neck=-.022, off=.026, slope=.10, band=.05, collar=.05, puff=0.0, slots=None):
        s = Shell(f).cut(f.arm - .03).cut(L.crew(neck)).cut(L.below(low)); s.cut(L.crew(neck) + collar, 1)
        if band: s.cut(L.below(low + band), 2)
        s.pack().grow(off, 6); s.drape(slope, off * .9)
        if puff: d = s.X - np.c_[np.zeros(len(s.X)), f.polar(s.X)[1], s.X[:, 2]]; d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9); s.X += d * (puff * np.abs(np.sin((s.X[:, 2] - low) * math.pi / .075)) * (1 - sstep(s.arm, -.3, .02)))[:, None]
        if name != "outer_hivis": seam(s, SEAM(w, "puffy" if puff else "sweater"))
        finish_shell(name, f, sex, s, slots or {0: ("OUTER", 0), 1: ("OUTER", -.16), 2: ("OUTER", -.16)}, 2, thick=.010)
    open_("outer_blazer", h - .03 if w else h - .07); open_("outer_cardigan", h - .05, (.055, .035), edge=.014, off=o - .004); open_("outer_denim", h + .055 if w else h + .02, band=.035); open_("outer_biker", h + .07 if w else h + .035, (.075, .030), band=.03); open_("outer_waistcoat", h + .03, (.060, .004), off=.012 if w else .015)
    for n, hem, arc in (("coat", f.knee + .05, .20), ("trench", f.knee - .04, .13)):
        open_("outer_" + n, h - .004, (.062, .018)); up = PARTS.pop(("outer_" + n, sex)); hung("tail", f, sex, [(h - .001, o, 0, 0), (h - .06, o, .004, .004), (f.crotch - .06, o, .016, .02), (lerp(f.crotch, hem, .6), o, .03, .035), (hem, o, .045, .05)], "OUTER", 0, arc=arc, layer=2, band=False, thick=.010, slope=.3)
        PARTS[("outer_" + n, sex)] = merge(up, PARTS.pop(("tail", sex)))
    closed("outer_bomber", h + .02, off=.026, collar=.03); closed("outer_puffer", h + .01, neck=-.055, off=.026, puff=.022, band=0, collar=.055); s = closed("outer_hivis", h - .01, neck=.02, off=.018 if w else .021, band=0, collar=0, slope=.12)

def merge(*parts):
    out = dict(parts[0]); n = 0; idx = []
    for p in parts: idx.append(p["index"] + n); n += len(p["ref"])
    for k in ("ref", "refw", "off", "normal", "slot", "shade", "color", "bones", "weights", "rest"): out[k] = np.concatenate([p[k] for p in parts])
    out["index"] = np.concatenate(idx); out["covers"] = sorted(set().union(*[p["covers"] for p in parts])); return out

# --- accessories from gear.py ---------------------------------------------------------------
def read(ob):
    """Blender object -> points, triangles, slot, shade and literal colour per triangle, bone names per point."""
    me = ob.data; me.calc_loop_triangles(); T = np.array([list(t.vertices) for t in me.loop_triangles]); LT = np.array([t.loops[0] for t in me.loop_triangles]); X = np.array([v.co for v in me.vertices])
    ca = me.color_attributes["Col"]; col = np.empty(len(me.loops) * 4, np.float32); ca.data.foreach_get("color", col); col = col.reshape(-1, 4)[LT, :3]
    s = np.where(col <= .0031308, col * 12.92, 1.055 * np.maximum(col, 1e-6) ** (1 / 2.4) - .055); b = np.rint(s * 255).astype(int)
    coded = (b[:, 2] == 1) & (b[:, 0] >= 0x10) & (b[:, 0] < 0x10 + len(G.SLOTS)); slot = np.where(coded, b[:, 0] - 0x10, 0); shade = np.where(coded, 1 + (b[:, 1] - 128) / 100, 1); lit = np.where(coded[:, None], 1.0, s)
    names = [g.name for g in ob.vertex_groups]; own = [names[max(v.groups, key=lambda g: g.weight).group] if v.groups else "spine" for v in me.vertices]
    return X, T, slot, shade, lit, own

def one_bone(n, bone): W = np.zeros((n, len(B.BONE))); W[:, B.BONE[bone]] = 1; return W
def around(f, X, clear, table):
    """From the old mannequin's trunk to this one: same direction and height, same distance from the cloth."""
    z = np.interp(X[:, 2], [.10, .40, .665, .74, .848, 1.05, 1.185, 1.222, 1.262, 1.40, 1.6], [.10, f.knee, f.crotch, f.hip, f.waist + .02, f.chest + .10, f.shoulder + .015, f.neck - .005, f.neck + .035, f.neck + .16, f.neck + .36])
    old = np.array([G.at(min(max(q, .70), 1.27)) for q in X[:, 2]]); a = np.arctan2(X[:, 0], -X[:, 1]); r = np.hypot(X[:, 0], X[:, 1]); r0 = 1 / np.sqrt((np.sin(a) / old[:, 0]) ** 2 + (np.cos(a) / old[:, 1]) ** 2)
    Y = np.c_[X[:, :2], z]; fl, ax, _, _ = f.polar(Y); g = f.look(table, fl, a % math.tau); q = g + clear + (r - r0) * .92; return np.c_[np.sin(a) * q, ax - np.cos(a) * q, z]

def accessories(f, sex, obs):
    w = sex == "f"; J = f.J; tight = f.draped(.25 if w else .16); trunk = ~f.is_arm & (np.r_[f.head[:f.n], np.ones(len(f.P) - f.n)] < .6)
    eye = (J["eye_L"] + J["eye_R"]) / 2; hd = np.flatnonzero(f.head[:f.n] > .5); hp = f.P[hd]; top = hp[:, 2].max(); up = hp[hp[:, 2] > eye[2] + .02]; half = np.abs(up[:, 0]).max(); fy, by = up[:, 1].min(), up[:, 1].max(); skull = np.zeros(len(f.P), bool); skull[hd] = f.P[hd, 2] > eye[2] - .06
    def to_head(X, grow, lift=0.0):
        cy = (fy + by) / 2; z = X[:, 2] - (G.HZ + .026); s = (top - eye[2]) / (.178 - .026); return np.c_[X[:, 0] * half / .158 * grow, cy + X[:, 1] * (by - fy) / .325 * grow, eye[2] + z * s * (grow if lift else 1) + lift]
    for name, ob in obs.items():
        X, T, slot, shade, lit, own = read(ob); kind = name.split("_")[0]; layer = 2; cover = ()
        if kind in ("hat", "ear", "glasses"):
            if kind == "glasses": # on the bridge of the nose, along the temples
                nose = f.P[hd][np.abs(hp[:, 0]) < .006]; bridge = nose[np.argmin(np.abs(nose[:, 2] - eye[2] - .004))]; k = abs(eye[0] - J["eye_L"][0]) / .062; t = sstep(X[:, 1], -.15, -.02); s = np.where(np.abs(X[:, 0]) > .11, (half + .004) / .174, k); X = np.c_[X[:, 0] * lerp(k, (half + .003) / .176, sstep(np.abs(X[:, 0]), .10, .165)), bridge[1] - .009 + (X[:, 1] + .178) * lerp(.35, .60, t), eye[2] - .002 + (X[:, 2] - G.HZ - .024) * k * 1.02]
            elif kind == "ear":
                lobe = hp[np.argmax(np.abs(hp[:, 0]) - np.abs(hp[:, 2] - eye[2] + .035) * 1.5)]; c = np.where(X[:, 0] > 0, 1, -1)[:, None] * np.array([.180, 0, 0]) + np.array([0, .005, G.HZ - .042]); X = (X - c) * .62 + np.c_[np.sign(X[:, 0]) * (abs(lobe[0]) + .001), np.full(len(X), lobe[1] - .003), np.full(len(X), eye[2] - .052)]
            else:
                X = to_head(X, {"hair_bow": 1.02, "bunny": 1.05, "party": 1.0, "headband": 1.05, "headphones": 1.10, "flowers": 1.10}.get(name[4:], 1.12), .004 if name[4:] in ("headphones", "hair_bow", "bunny", "headband") else .010)
            rows = nearest(f, X, skull if not name in ("hat_headscarf", "hat_veil") else skull); skin = one_bone(len(X), "head")
        elif own[0].startswith("fore_") and kind == "bag": # hangs from the left hand
            old = np.array([G.SX + .010 + (G.SHOULDER - .70) * .10, 0, .655]); h = J["hand_L"] * .35 + J["finger_L"] * .65; X = (X - old) * .92 + h; rows = [{f.c["joints"]["hand_L"]: 1.0} for _ in X]; skin = one_bone(len(X), "hand_L")
        elif kind == "wrist":
            Y = []; r = [];
            for x, o in zip(X, own):
                s = o[-1]; sg = 1 if s == "L" else -1; c0 = np.array([sg * (G.SX + .010 + (G.SHOULDER - .765) * .10), 0, .765]); d = J["fore_" + s] - J["hand_" + s]; d /= np.linalg.norm(d); e1 = np.cross(d, [0, 1, 0]); e1 /= np.linalg.norm(e1); e2 = np.cross(d, e1); q = (x - c0) * (.56 if w else .70); Y.append(J["hand_" + s] + d * (.022 + q[2]) + e1 * -q[0] * sg * -1 + e2 * q[1]); r.append({f.c["joints"]["hand_" + s]: 1.0})
            X = np.array(Y); rows = r; skin = np.concatenate([one_bone(1, "fore_" + o[-1]) for o in own])
        elif name == "over_cargo":
            Y = []
            for x, o in zip(X, own): s = o[-1]; sg = 1 if s == "L" else -1; a, b_ = J["thigh_" + s], J["shin_" + s]; t = (.74 - x[2]) / .34; c = lerp(a, b_, t); Y.append(c + [(x[0] - sg * .08) * 1.28, x[1] * 1.1, 0])
            X = np.array(Y); rows = nearest(f, X, trunk); skin = None
        else:
            wide = name in ("over_straps_wide",) ; clear = {"over_bib": .004, "over_number": .004, "over_apron": .019, "over_straps": .008, "over_straps_wide": .026, "over_dutybelt": .008, "over_sash": .010}.get(name, .010)
            Y = around(f, X, clear, tight)
            if kind == "bag" or name in ("neck_camera",): # stiff things keep their shape
                c = (X.min(0) + X.max(0)) / 2; near = X[np.argmin(np.linalg.norm(X - c, axis=1))]; back = kind == "bag" and own[0] == "spine"; a0 = X[:, 1].min() if back else None
                ref = np.array([[0 if back else c[0], a0 if back else c[1], c[2]]]); Y = (X - ref) * [1.05, 1.0, 1.05] + around(f, ref, .012 if back else 0, tight)
            X = Y; rows = nearest(f, X, trunk); hips = own[0] == "hips"
            skin = one_bone(len(X), "hips") if hips and kind == "bag" else (one_bone(len(X), "chest") if kind == "bag" else (drape_skin(f, X) if name == "over_apron" else None)); layer = 3
        emit(name, f, sex, rows, X, T, slot, shade, literal=lit, skin=skin, covers=cover, layer=layer, angle=42)
