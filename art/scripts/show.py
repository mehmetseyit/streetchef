"""Props for the chef's stunts and tantrums, used by scripts/world/show.gd. Every object has its own origin:
tools are held in the middle of the grip and point up, the splat looks along -Y and lies against a face."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from kit import *
reset()
STEEL, WOODEN, RED, PULP = "#C3C9CD", "#8A4B25", "#D8301F", "#E8553A"
rnd = __import__("random").Random(3)

# --- tomato: a ripe one, slightly flat, with its green star ---------------------------------------
R = .040
T = [lathe([(0, -R * .80), (R * .45, -R * .76), (R * .84, -R * .46), (R, -R * .02), (R * .93, R * .42), (R * .60, R * .76), (R * .24, R * .80), (0, R * .68)], 16, col=RED, mat="Gloss", angle=None)]
for k in range(5):
    a = math.tau * k / 5; c, s = math.cos(a), math.sin(a)
    T.append(tube([(0, 0, R * .74), (c * R * .34, s * R * .34, R * .86), (c * R * .66, s * R * .66, R * .74)], .0045, 5, "#3F7D2B", taper=.25))
T.append(tube([(0, 0, R * .70), (.002, 0, R * 1.02), (.006, 0, R * 1.16)], .0032, 5, "#5C7F35"))
join("Tomato", T)

# --- splat ------------------------------------------------------------------------------------------
def splat(r, seed):
    q = __import__("random").Random(seed); arms = 11; outline = []
    for k in range(arms * 4):
        a = math.tau * k / (arms * 4); long = .62 + .38 * max(0, math.cos(a * arms / 2 + seed)) ** 2 * q.uniform(.6, 1.15)
        outline.append((math.cos(a) * r * long, math.sin(a) * r * long * 1.1))
    bend = lambda x, z: (x * x + z * z) * 3.2   # wraps round a face
    v = [(0, -.016, 0)] + [(x * .5, -.014 + bend(x * .5, z * .5), z * .5) for x, z in outline] + [(x * .88, -.008 + bend(x * .88, z * .88), z * .88) for x, z in outline] + [(x, .004 + bend(x, z), z) for x, z in outline]
    n = len(outline); f = [(0, 1 + (k + 1) % n, 1 + k) for k in range(n)]
    for ring in range(2):
        b = 1 + ring * n
        f += [(b + k, b + (k + 1) % n, b + n + (k + 1) % n, b + n + k) for k in range(n)]
    me = from_pydata(v, f); fix_normals(me)
    if me.polygons[0].normal.y > 0: me.flip_normals()
    return finish(me, RED, "Gloss", None)
S = [splat(.088, 2)]
for k in range(5): S.append(ball(.017, (rnd.uniform(-.045, .045), -.014, rnd.uniform(-.045, .050)), PULP, (1, .55, .8), segs=7, rings=5, mat="Gloss"))
for k in range(12): S.append(ball(.0042, (rnd.uniform(-.050, .050), -.0195, rnd.uniform(-.050, .050)), "#F4D58A", (1, .7, 1.6), segs=5, rings=4, mat="Gloss"))
join("Splat", S)
join("Drop", [ball(.011, (0, 0, 0), RED, (1, 1, .8), segs=7, rings=5, mat="Gloss")])

# --- tools ------------------------------------------------------------------------------------------
grip = lambda: lathe([(0, -.075), (.011, -.073), (.0145, -.060), (.0120, -.010), (.0145, .058), (.0115, .076), (0, .076)], 10, col=WOODEN, mat="Gloss")
P = [grip(), lathe([(.0125, 0), (.0125, .014), (0, .014)], 10, (0, 0, .074), STEEL, mat="Metal"), tube([(0, 0, .084), (0, 0, .135), (0, .018, .172), (0, .022, .198)], .0050, 6, STEEL, "Metal", side=(1, 0, 0))]
P += [box((.092, .004, .016), (0, .022, .204), STEEL, mat="Metal"), box((.092, .004, .020), (0, .022, .312), STEEL, mat="Metal")]
for k in range(5): P.append(box((.0112, .004, .090), (-.0404 + k * .0202, .022, .257), STEEL, mat="Metal", skip="zZ"))
join("Spatula", P)
K = [grip(), box((.030, .020, .012), (0, 0, .080), STEEL, bevel=.003, mat="Metal")]
K.append(extrude([(-.021, .086), (.021, .086), (.023, .150), (.021, .215), (.010, .262), (-.006, .285), (-.021, .290)], .0036, (0, 0, 0), STEEL, mat="Metal", bevel=.0009))
join("Knife", K)
join("Coin", [lathe([(0, -.0022), (.017, -.0022), (.019, 0), (.017, .0022), (0, .0022)], 16, col="#F2C23A", mat="Metal")])
save("show")
