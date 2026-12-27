"""The food truck-cart. Origin = CozyCartVisuals node. Customers stand on the -Y side."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from kit import *
reset()
TEAL, TEAL_D, CREAM, CHROME, RUBBER = "#1F8A84", "#176661", "#F3E8D6", "#C3C9CD", "#2B2D30"
WX = (-1.78, .78); WR, NR = .285, .345
P = []
def notch(cx):  # wheel well cut into the silhouette (left -> right over the top)
    a = math.degrees(math.asin(.12 / NR))
    return arc(NR, 12, (cx, .28), 180 + a, -a)
body = [(-1.275, .16)] + notch(WX[1]) + [(1.30, .16), (1.30, 1.003), (-1.275, 1.003)]
P.append(extrude(body, 1.28, (0, 0, 0), TEAL, bevel=.022))
cab = [(-2.34, .16)] + notch(WX[0]) + [(-1.285, .16), (-1.285, .985), (-2.08, .985), (-2.15, .84), (-2.27, .80), (-2.345, .72), (-2.365, .60)]
P.append(extrude(cab, 1.28, (0, 0, 0), TEAL, bevel=.035, seg=2))
top = [(-2.11, .93), (-1.30, .93), (-1.30, 1.86), (-1.335, 1.93), (-1.42, 1.965), (-1.84, 1.965), (-1.915, 1.93), (-1.945, 1.86)]
P.append(extrude(top, 1.20, (0, 0, 0), CREAM, bevel=.045, seg=2))
P.append(box((.66, 1.10, .030), (-1.62, 0, 1.978), shade(CREAM, -.06), bevel=.012, skip="z"))
for s in (-1, 1):
    y = s * .60
    grow = [(-2.045, 1.085), (-1.385, 1.085), (-1.385, 1.765), (-1.895, 1.765)]
    win = [(-2.00, 1.12), (-1.42, 1.12), (-1.42, 1.73), (-1.875, 1.73)]
    P.append(extrude(grow, .016, (0, y, 0), TEAL, bevel=.004))
    P.append(extrude(win, .028, (0, y, 0), "#6F98AD", mat="Glass"))
    P.append(box((.014, .010, .74), (-1.37, s * .641, .58), TEAL_D)); P.append(box((.11, .022, .022), (-1.46, s * .650, .86), CHROME, bevel=.005, mat="Metal"))
ang = math.degrees(math.atan2(.165, .93))
P.append(box((.022, 1.02, .66), (-2.026, 0, 1.40), TEAL, bevel=.006, rot=(0, ang, 0)))
P.append(box((.022, .94, .58), (-2.036, 0, 1.40), "#6F98AD", rot=(0, ang, 0), mat="Glass"))
for s in (-1, 1):
    P.append(lathe([(.098, 0), (.098, .028), (.082, .040), (.078, .034), (0, .046)], 14, (-2.352, s * .44, .56), CHROME, rot=(0, -90, 0), cols=[CHROME, CHROME, CHROME, "#FFF1BE"], mat="Gloss"))
    P.append(tube([(-2.02, s * .60, 1.12), (-2.05, s * .70, 1.14)], .010, 5, CHROME, "Metal")); P.append(box((.03, .10, .15), (-2.05, s * .735, 1.20), CREAM, bevel=.010))
for k in range(4): P.append(box((.018, .52 - k * .02, .022), (-2.362, 0, .47 + k * .055), CREAM, bevel=.005))
P.append(box((.07, 1.36, .10), (-2.395, 0, .235), CHROME, bevel=.022, mat="Metal"))
P.append(box((.06, 1.36, .10), (1.335, 0, .235), CHROME, bevel=.022, mat="Metal"))
P.append(box((.014, .30, .12), (1.308, 0, .47), "#F6F1E4", bevel=.004)); P.append(text("HOT-DOG", .070, (1.3165, 0, .47), "#2C4A66", rot=(90, 0, 90)))
for s in (-1, 1):
    P.append(box((.022, .085, .10), (1.309, s * .50, .46), "#D93426", bevel=.006, mat="Gloss")); P.append(box((.022, .085, .055), (1.309, s * .50, .542), "#F29B26", bevel=.006, mat="Gloss"))
# wheels: tyre, whitewall and hub cap are one turned profile, plus real arches
for x in WX:
    for s in (-1, 1):
        P.append(lathe([(0, -.08), (.20, -.08), (.255, -.075), (WR, -.045), (WR, .045), (.255, .075), (.205, .080), (.178, .080), (.170, .062), (.110, .070), (.095, .092), (.050, .102), (0, .104)], 20,
                 (x, s * .580, .285), RUBBER, rot=(90 if s < 0 else -90, 0, 0), cols=[RUBBER] * 6 + [CREAM, CREAM, "#B9BFC4", "#D8DDE0", "#D8DDE0", "#D8DDE0"], angle=35))
        rim = arc(.392, 14, (0, 0), 200, -20) + list(reversed(arc(NR, 14, (0, 0), 200, -20)))
        P.append(extrude(rim, .10, (x, s * .655, .28), CREAM, bevel=.012))
# customer-side dressing
P.append(box((2.44, .014, .030), (0, -.645, .905), CREAM, bevel=.004)); P.append(box((2.44, .014, .030), (0, .645, .905), CREAM, bevel=.004))
for sx in (.12, .72): P.append(extrude([(0, 0), (0, -.13), (.012, -.13), (.13, -.012), (.13, 0)], .024, (sx, -.640, .890), CHROME, rot=(0, 0, -90), mat="Metal"))
cols = ["#E5533D", "#F6C33C", "#4C9FD0", "#6DB55A", "#F08A3C"]
a, b = Vector((-1.16, -.668, .885)), Vector((-.02, -.668, .885))
rope = [a.lerp(b, k / 10) - Vector((0, 0, math.sin(math.pi * k / 10) * .070)) for k in range(11)]
P.append(tube(rope, .0045, 4, "#EFE6D4"))
for k in range(8):
    t = (k + .5) / 8; c = a.lerp(b, t) - Vector((0, 0, math.sin(math.pi * t) * .070))
    P.append(extrude([(-.050, 0), (0, -.115), (.050, 0)], .006, (c.x, c.y, c.z - .002), cols[k % 5]))
P.append(extrude([(-.21, -.17), (.21, -.17), (.21, .17), (-.21, .17)], .026, (-.60, -.648, .46), "#C9833E", bevel=.006))
P.append(pane(.37, .29, (-.60, -.6625, .46), "#26343B", "Clay")); P.append(text("MENU", .075, (-.60, -.6645, .555), "#8FE6CB"))
for r in range(4):
    w = (.19, .15, .21, .17)[r]
    P.append(pane(w, .013, (-.76 + w / 2, -.6645, .490 - r * .042), "#EDE7DA", "Clay")); P.append(pane(.035, .013, (-.455, -.6645, .490 - r * .042), "#F6C33C", "Clay"))
# chef-side cabinet
P.append(box((.74, .024, .34), (.52, .645, .70), "#A9B0B5", bevel=.006, mat="Metal")); P.append(tube([(.40, .655, .76), (.40, .682, .76), (.64, .682, .76), (.64, .655, .76)], .008, 5, CHROME, "Metal", side=(0, 0, 1)))
for x in (-.84, -.36): P.append(box((.44, .024, .56), (x + .02, .645, .56), "#8A4B25", bevel=.008)); P.append(ball(.018, (x + (.18 if x < -.5 else -.14), .668, .62), CHROME, segs=8, rings=5, mat="Metal"))
# steel prep top (wood planks live in the tintable Counter object: tops never overlap)
P.append(slab(-1.275, 1.10, .012, .70, 1.005, 1.075, "#B9C0C5", bevel=.008, mat="Metal", skip="z"))
# counter clutter that stays clear of the working area
for k in range(5): P.append(lathe([(.060, 0), (.105, .010), (.108, .014), (.085, .007), (0, .005)], 16, (1.20, -.36, 1.076 + k * .011), "#ECE7DC", mat="Gloss"))
P.append(lathe([(.055, 0), (.062, .10), (.058, .105), (.052, .098), (.048, .02), (0, .02)], 12, (-1.12, -.50, 1.076), "#C8643A"))
for k, (dx, dy) in enumerate(((-.02, .01), (.018, -.014), (.004, .022))):
    P.append(tube([(-1.12 + dx, -.50 + dy, 1.10), (-1.12 + dx * 2.2, -.50 + dy * 2.2, 1.27)], .006, 5, ["#D9A566", CHROME, "#8A4B25"][k])); P.append(ball(.022, (-1.12 + dx * 2.3, -.50 + dy * 2.3, 1.285), ["#D9A566", CHROME, "#8A4B25"][k], (1, .4, 1.3), segs=8, rings=5))
from_b = lambda col: lathe([(.034, 0), (.041, .007), (.042, .060), (.039, .108), (.030, .130), (.0255, .136), (.0255, .152), (.0165, .158), (.006, .196), (0, .199)], 12, col=col, mat="Gloss", cols=[col] * 5 + ["#F4EEE2"] * 2 + [col] * 2)
P += [move(from_b("#F0BE14"), (.32, -.79, .9205)), move(from_b("#D42A1E"), (.46, -.79, .9205))]
# awning frame, sign
for x in (-1.24, 1.24):
    for y in (-.58, .58): P.append(cyl(.024, .024, 1.20, (x, y, 1.675), CREAM, 8))
N, W = 9, 2.72; sw = W / N
ts = [-1 + 2 * k / 8 for k in range(9)]
crv = lambda t: (t * .76, 2.52 - .29 * abs(t) ** 1.7)
R_, C_ = [], []
for k in range(N):
    x = -W / 2 + sw * (k + .5); dst, m, c = (R_, "TintA", "#FFFFFF") if k % 2 == 0 else (C_, "Clay", "#F8EFE0")
    outline = [crv(t) for t in ts] + [(y, z - .028) for y, z in (crv(t) for t in reversed(ts))]
    o = extrude(outline, sw, (0, 0, 0), c, mat=m, angle=50, caps=k in (0, N - 1)); xform(o.data, (x, 0, 0), (0, 0, 90)); dst.append(o)
    r = sw / 2 - .002
    sc = [(-r, 0)] + [(-r, -.055)] + arc(r, 7, (0, -.055), 180, 360)[1:-1] + [(r, -.055), (r, 0)]
    for s in (-1, 1): dst.append(extrude(sc, .016, (x, s * .763, 2.232), c, mat=m, bevel=.003))
P += C_
join("AwningStripes", R_)
for x in (-.42, .42): P.append(cyl(.018, .018, .30, (x, -.02, 2.58), CHROME, 6, mat="Metal"))
P.append(box((1.42, .07, .40), (0, -.03, 2.86), "#D9822B", bevel=.022, seg=2)); P.append(box((1.32, .084, .30), (0, -.03, 2.86), "#FFF4DA", bevel=.004))
P.append(text("HOT DOGS", .195, (.17, -.0735, 2.857), "#8A3B1E", spacing=1.02))
bun = blob([("c", (-.12, 0, .025), (.12, 0, .025), .042), ("c", (-.12, 0, -.030), (.12, 0, -.030), .045)], "#E09A48", 150, voxel=.013, smooth=2)
P += [move(bun, (-.46, -.085, 2.86), (0, -14, 0)), move(sausage_part(.37, .034, "#B8402A", "Gloss", 8, 0), (-.46, -.118, 2.858), (0, -14, 0))]
P.append(move(tube([(-.13 + k * .0325, 0, math.sin(k * 1.57) * .014) for k in range(9)], .008, 5, "#F7D02C", side=(0, 1, 0)), (-.46, -.152, 2.860), (0, -14, 0)))
# string lights
def lights(pts, n, sag, r):
    L = []; a, b = Vector(pts[0]), Vector(pts[1])
    L.append(tube([a.lerp(b, k / 12) - Vector((0, 0, math.sin(math.pi * k / 12) * sag)) for k in range(13)], .005, 4, "#3A322C"))
    for k in range(n):
        t = (k + .5) / n; c = a.lerp(b, t) - Vector((0, 0, math.sin(math.pi * t) * sag))
        L += [cyl(.011, .011, .020, c - Vector((0, 0, .012)), "#3A322C", 6), ball(r, c - Vector((0, 0, .022 + r)), "#FFE3A0", (1, 1, 1.15), segs=8, rings=5, mat="Glow")]
    return L
P += lights([(1.27, -.62, 2.17), (1.27, .62, 2.17)], 4, .09, .028)
join("Cart", P, weighted=True)
join("Lanterns", lights([(-1.20, -.70, 2.12), (1.20, -.70, 2.12)], 9, .10, .034))
# --- tintable wood counter
Q = []
ys = [-.70, -.522, -.344, -.166, .010]
sh = ["#FFFFFF", "#EDEDED", "#F8F8F8", "#E6E6E6"]
for k in range(4): Q.append(slab(-1.275, 1.34, ys[k] + .001, ys[k + 1] - .001, 1.005, 1.075, sh[k], bevel=.006, mat="TintWood", skip="z"))
Q.append(slab(1.102, 1.34, .012, .70, 1.005, 1.075, "#F2F2F2", bevel=.006, mat="TintWood", skip="z"))
Q.append(box((.86, .19, .034), (.42, -.755, .9035), "#F4F4F4", bevel=.006, mat="TintWood"))
join("Counter", Q, weighted=True)
c = box((1.12, 1.36, 2.0), (-1.83, 0, 1.0), "#FFFFFF"); c.name = "Cab-convcolonly"
bake_ao(dist=.30, strength=.55, floor=True)
save("cart")
