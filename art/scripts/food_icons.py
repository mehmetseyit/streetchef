"""Pictures of the food for orders, pickers and the shop, rendered from food.blend into assets/icons/*.png.
  blender -b --factory-startup -P food_icons.py [-- part of parts]   e.g. -- 0 4 renders every fourth one
bread_ main_ dish_ drink_ sauce_ topping_   one thing on its own
on_*                                        what lies in a bun, seen from the same camera: laid over bread_ it makes any hot dog"""
import sys, os, json; sys.path.insert(0, os.path.dirname(__file__))
from kit import *
bpy.ops.wm.open_mainfile(filepath=os.path.join(BLENDS, "food.blend"))
FOOD = json.load(open(os.path.join(ROOT, "data", "food.json"))); OUT = os.path.join(ROOT, "assets", "icons"); os.makedirs(OUT, exist_ok=True)
SIZE = 128
src = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
scene = bpy.data.scenes.new("icons"); bpy.context.window.scene = scene
scene.render.engine = "CYCLES"; scene.cycles.device = "CPU"; scene.cycles.samples = 48; scene.cycles.use_denoising = False; scene.render.threads_mode = "FIXED"; scene.render.threads = 2
scene.render.resolution_x = scene.render.resolution_y = SIZE; scene.render.film_transparent = True; scene.view_settings.view_transform = "Standard"
scene.render.image_settings.file_format = "PNG"; scene.render.image_settings.color_mode = "RGBA"
world = bpy.data.worlds.new("w"); world.use_nodes = True; scene.world = world
next(n for n in world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (1, .97, .93, 1); next(n for n in world.node_tree.nodes if n.type == "BACKGROUND").inputs[1].default_value = .75
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 2.6; sun.data.angle = .3; sun.rotation_euler = (.6, -.5, .3); scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; scene.collection.objects.link(cam); scene.camera = cam
def look(centre, width, tilt=42):
    a = math.radians(tilt); cam.location = Vector(centre) + Vector((0, -math.cos(a), math.sin(a))) * 2; cam.rotation_euler = (math.radians(90 - tilt), 0, 0); cam.data.ortho_scale = width
def cook(m, done):  # the finished colour for things the game browns
    c = m.copy(); nt = c.node_tree; b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"); v = next(n for n in nt.nodes if n.type == "VERTEX_COLOR" or n.bl_idname == "ShaderNodeVertexColor")
    mul = nt.nodes.new("ShaderNodeMix"); mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"; mul.inputs["Factor"].default_value = 1
    a_, b_ = [s for s in mul.inputs if s.type == "RGBA"]; b_.default_value = lin(done); nt.links.new(v.outputs["Color"], a_); nt.links.new([s for s in mul.outputs if s.type == "RGBA"][0], b.inputs["Base Color"]); return c
def put(name, z=0, turn=0, size=(1, 1, 1), done=None, hide=False):
    o = src[name].copy(); o.data = src[name].data.copy(); scene.collection.objects.link(o)
    o.matrix_world = Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Translation((0, 0, z)) @ Matrix.Diagonal((*size, 1)); o.is_holdout = hide
    if done:
        for k, m in enumerate(o.data.materials):
            if m.name.startswith("Cook"): o.data.materials[k] = cook(m, done)
    return o
def main(id, z, turn, **kw):
    m = FOOD["mains"][id]; L, T = m.get("size", [1, 1]); put("Main_" + m.get("model", "sausage"), z, turn, (L, T, T), m.get("done", "#FFFFFF"), **kw)
TURN = 28
def dish(d, turn=TURN):
    bread = d["bread"]; b = FOOD["breads"][bread]; lay = b.get("layout", "Top"); put("Bread_" + bread, 0, turn)
    for s in d.get("sauces", []) + d.get("toppings", []): put(f"{lay}_{s}", 0, turn)
    if d.get("main"):
        lift = 0 if b.get("plate") else .028 if lay == "Flat" else FOOD["mains"][d["main"]].get("lift", .025); main(d["main"], -.008 if bread == "paper" else lift, turn)
    if bread == "simit": put("SimitTop", .012, turn)
jobs = {}
for id, b in FOOD["breads"].items():
    if not b.get("plate"): jobs["bread_" + id] = lambda id=id: (look((0, 0, 0), .385 if id not in ("toast", "simit") else .33), dish({"bread": id}))
for id, m in FOOD["mains"].items():
    jobs["main_" + id] = lambda id=id, m=m: (look((0, 0, -.01), .385 if m.get("family") else .30), put("Bread_" + m.get("on", "pan"), 0, TURN) if m.get("on") or m.get("pan") else None, main(id, 0, TURN))
    if m.get("family"): jobs["on_" + id] = lambda id=id, m=m: (look((0, 0, 0), .385), put("Bread_classic", 0, TURN, hide=True), main(id, m.get("lift", .025), TURN))
for id in FOOD["sauces"]:
    jobs["sauce_" + id] = lambda id=id: (look((0, 0, .100), .235, 20), put("Bottle_" + id)); jobs["on_" + id] = lambda id=id: (look((0, 0, 0), .385), put("Top_" + id, 0, TURN))
for id in FOOD["toppings"]:
    jobs["topping_" + id] = lambda id=id: (look((0, 0, -.005), .22, 50), put("Flat_" + id, 0, TURN)); jobs["on_" + id] = lambda id=id: (look((0, 0, 0), .385), put("Top_" + id, 0, TURN))
for id, d in FOOD["dishes"].items():
    full = {"bread": "classic", "main": "beef_frank", "sauces": ["mustard"]} if id == "hot_dog" else d
    jobs["dish_" + id] = lambda full=full: (look((0, 0, 0), .385 if full["bread"] in ("classic", "lavash", "baguette") else .30), dish(full))
for id in FOOD["drinks"]: jobs["drink_" + id] = lambda id=id: (look((0, 0, .012), .165 if id in ("tea", "coffee") else .205, 24), put("Drink_" + id, 0, -20))
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["0", "1"]
for name, draw in list(jobs.items())[int(args[0])::int(args[1])]:
    for o in [o for o in scene.objects if o.type == "MESH"]: bpy.data.objects.remove(o)
    draw(); scene.render.filepath = os.path.join(OUT, name + ".png"); bpy.ops.render.render(write_still=True, scene="icons")
print(f"[icons] {len(jobs)} pictures, part {args[0]} of {args[1]}")
