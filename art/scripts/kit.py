"""Street Chef modelling kit (Blender 5.x, run headless: see build_all.sh).

Conventions: metres, Z up, models face -Y (which becomes +Z in Godot).
Colour is stored per face corner; only a handful of shared materials exist, so each
exported object costs one draw call per material it touches.
"""
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Matrix, Euler

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MODELS = os.path.join(ROOT, "assets", "models")
BLENDS = os.path.join(ROOT, "art", "blender")

# name: (roughness, metallic, emission strength). Godot swaps these for assets/materials/*.tres
MATERIALS = {
    "Clay": (0.75, 0.0, 0), "Gloss": (0.28, 0.0, 0), "Metal": (0.34, 0.7, 0),
    "Glass": (0.12, 0.35, 0), "Glow": (0.5, 0.0, 2.0), "Brick": (0.8, 0.0, 0),
    "Wood": (0.6, 0.0, 0), "Leaf": (0.8, 0.0, 0), "TintA": (0.7, 0.0, 0),
    "TintWood": (0.55, 0.0, 0), "Sausage": (0.3, 0.0, 0), "Cook": (0.45, 0.0, 0),
}

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def lin(hexcol):
    h = hexcol.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)

def mix(a, b, t):
    pa = [int(a.lstrip('#')[i:i + 2], 16) for i in (0, 2, 4)]
    pb = [int(b.lstrip('#')[i:i + 2], 16) for i in (0, 2, 4)]
    return "#%02X%02X%02X" % tuple(max(0, min(255, round(x + (y - x) * t))) for x, y in zip(pa, pb))

def shade(c, amt):
    return mix(c, "#FFFFFF" if amt > 0 else "#000000", abs(amt))

def material(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    rough, metal, emit = MATERIALS[name]
    if m.node_tree is None:
        m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    att = nt.nodes.new("ShaderNodeVertexColor")
    att.layer_name = "Col"
    nt.links.new(att.outputs["Color"], bsdf.inputs["Base Color"])
    if emit:
        nt.links.new(att.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emit
    return m

def finish(me, col, mat="Clay", angle=40.0, grain=None, name="part", face_cols=None):
    """Mesh datablock -> object with colour, metric UVs, material and sharp edges."""
    me.materials.clear()
    me.materials.append(material(mat))
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    if angle is not None and len(me.polygons):
        me.set_sharp_from_angle(angle=math.radians(angle))
    ca = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    me.color_attributes.active_color = ca
    buf = np.empty((len(me.loops), 4), np.float32)
    if face_cols:
        for p in me.polygons:
            c = lin(face_cols[p.index]) if face_cols[p.index] else lin(col)
            for li in p.loop_indices:
                buf[li] = c
    else:
        buf[:] = lin(col)
    ca.data.foreach_set("color", buf.ravel())
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    if mat in ("Brick", "Wood", "TintWood"):
        for p in me.polygons:
            n = p.normal
            ax = max(range(3), key=lambda k: abs(n[k]))
            if mat == "Brick":
                u, v = ((1, 2), (0, 2), (0, 1))[ax]
            else:  # U follows the grain
                rest = [k for k in range(3) if k != ax]
                g = grain if grain in rest else rest[0]
                u, v = g, next(k for k in rest if k != g)
            for li in p.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                uv.data[li].uv = (co[u], co[v])
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob

def xform(me, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    me.transform(Matrix.LocRotScale(Vector(loc), Euler([math.radians(a) for a in rot]), Vector(scale)))
    me.update()

def from_pydata(v, f):
    me = bpy.data.meshes.new("m")
    me.from_pydata([tuple(p) for p in v], [], f)
    me.validate()
    me.update()
    return me

def fix_normals(me):
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free(); me.update()

def apply_mods(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg)
    bpy.data.objects.remove(ob)
    return me

def temp(me):
    ob = bpy.data.objects.new("tmp", me)
    bpy.context.collection.objects.link(ob)
    return ob

# --- hard surface ----------------------------------------------------------
def box(size, loc, col, bevel=0.0, rot=(0, 0, 0), mat="Clay", skip="", grain=None, seg=1):
    """skip: any of 'xXyYzZ' (lower = negative side) - faces that can never be seen."""
    sx, sy, sz = (s / 2 for s in size)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0, matrix=Matrix.Diagonal((sx, sy, sz, 1)))
    if bevel > 0:
        b = min(bevel, min(sx, sy, sz) * 0.9)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=b, segments=seg, profile=0.5, affect='EDGES')
    if skip:
        kill = []
        for f in bm.faces:
            c, n = f.calc_center_median(), f.normal
            for k, ch in enumerate("xyz"):
                h = (sx, sy, sz)[k]
                if (ch in skip and n[k] < -0.99 and c[k] < -h * 0.999) or (ch.upper() in skip and n[k] > 0.99 and c[k] > h * 0.999):
                    kill.append(f)
        bmesh.ops.delete(bm, geom=list(set(kill)), context='FACES')
    me = bpy.data.meshes.new("box"); bm.to_mesh(me); bm.free()
    if grain is None:
        grain = max(range(3), key=lambda k: size[k])
    ob = finish(me, col, mat, None if bevel > 0 else 40, grain)
    ob.data.transform(Matrix.LocRotScale(Vector(loc), Euler([math.radians(a) for a in rot]), None))
    if mat in ("Brick",):  # metric UVs must continue across neighbouring boxes
        uvl = ob.data.uv_layers["UVMap"]
        for p in ob.data.polygons:
            ax = max(range(3), key=lambda k: abs(p.normal[k]))
            u, v = ((1, 2), (0, 2), (0, 1))[ax]
            for li in p.loop_indices:
                co = ob.data.vertices[ob.data.loops[li].vertex_index].co
                uvl.data[li].uv = (co[u], co[v])
    return ob

def slab(x0, x1, y0, y1, z0, z1, col, **kw):
    return box((x1 - x0, y1 - y0, z1 - z0), ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), col, **kw)

def lathe(profile, segs, loc=(0, 0, 0), col="#FFFFFF", rot=(0, 0, 0), scale=(1, 1, 1), mat="Clay", cols=None, angle=40, phase=0.0):
    """profile [(radius, z)] bottom -> top. cols: one colour per profile segment."""
    v, f, fc, rows = [], [], [], []
    for r, z in profile:
        if r < 1e-6:
            rows.append([len(v)]); v.append((0, 0, z))
        else:
            rows.append(list(range(len(v), len(v) + segs)))
            for j in range(segs):
                a = math.tau * (j + phase) / segs
                v.append((math.sin(a) * r, -math.cos(a) * r, z))
    for i in range(len(rows) - 1):
        a, b = rows[i], rows[i + 1]
        for j in range(segs):
            k = (j + 1) % segs
            q = [a[j % len(a)], a[k % len(a)], b[k % len(b)], b[j % len(b)]]
            q = [x for n, x in enumerate(q) if x not in q[:n]]
            if len(q) > 2:
                f.append(q); fc.append(cols[i] if cols else None)
    me = from_pydata(v, f)
    ob = finish(me, col, mat, angle, face_cols=fc if cols else None)
    xform(ob.data, loc, rot, scale)
    if min(scale) < 0: ob.data.flip_normals()
    return ob

def cyl(r0, r1, h, loc, col, segs=12, rot=(0, 0, 0), mat="Clay", closed=False, bevel=0.0):
    p = [(0, -h / 2)] if closed else []
    if bevel: p += [(r0 - bevel, -h / 2), (r0, -h / 2 + bevel), (r1, h / 2 - bevel), (r1 - bevel, h / 2), (0, h / 2)]
    else: p += [(r0, -h / 2), (r1, h / 2), (0, h / 2)]
    return lathe(p, segs, loc, col, rot, mat=mat)

def extrude(poly, depth, loc, col, rot=(0, 0, 0), bevel=0.0, mat="Clay", angle=40, caps=True, seg=1):
    """Outline in XZ, thickness along Y (centred)."""
    bm = bmesh.new()
    vs = [bm.verts.new((x, -depth / 2, z)) for x, z in poly]
    face = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[face])
    bmesh.ops.translate(bm, vec=(0, depth, 0), verts=[g for g in r["geom"] if isinstance(g, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    capf = [f for f in bm.faces if abs(f.normal.y) > 0.99]
    if bevel > 0:
        rim = list({e for f in capf for e in f.edges})
        bmesh.ops.bevel(bm, geom=rim, offset=bevel, segments=seg, profile=0.5, affect='EDGES')
    if not caps:
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if abs(f.normal.y) > 0.99], context='FACES')
    else:
        big = [f for f in bm.faces if len(f.verts) > 4]
        bmesh.ops.triangulate(bm, faces=big)
    me = bpy.data.meshes.new("ex"); bm.to_mesh(me); bm.free()
    ob = finish(me, col, mat, angle)
    xform(ob.data, loc, rot)
    return ob

def arc(r, segs, c=(0, 0), a0=0, a1=360):
    full = abs(a1 - a0) >= 359.9
    n = segs if full else segs + 1
    return [(c[0] + math.cos(math.radians(a0 + (a1 - a0) * k / segs)) * r,
             c[1] + math.sin(math.radians(a0 + (a1 - a0) * k / segs)) * r) for k in range(n)]

def text(s, size, loc, col, rot=(90, 0, 0), depth=0.012, mat="Clay", res=3, spacing=1.0):
    cu = bpy.data.curves.new("t", "FONT")
    cu.body = s; cu.size = size; cu.align_x = "CENTER"; cu.align_y = "CENTER"
    cu.resolution_u = res; cu.extrude = 0.0; cu.space_character = spacing
    ob = temp(cu)
    me = apply_mods(ob)
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=size * 0.0005)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1), verts=bm.verts, edges=bm.edges)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    if len(me.polygons) and sum(p.normal.z for p in me.polygons) < 0: me.flip_normals()
    ob = finish(me, col, mat)
    xform(ob.data, loc, rot)
    return ob

# --- organic ---------------------------------------------------------------
def loft(rings, segs, col, mat="Clay", side=(1, 0, 0), solid=0.0, smooth=0, centre=0.0, angle=60, cap=True):
    """rings: dicts/tuples (centre, rx, ry[, colour[, half_arc_deg]]). Arc < 180 opens the back.
    Colour applies to the band that starts at that ring. solid > 0 gives open shells thickness."""
    side = Vector(side)
    P = [Vector(r[0]) for r in rings]
    v, f, fc, rows = [], [], [], []
    prev = Vector((0, -1, 0)); is_open = False
    for i, r in enumerate(rings):
        a, b = i, i
        while a > 0 and (P[a] - P[i]).length < 1e-5: a -= 1
        while b < len(P) - 1 and (P[b] - P[i]).length < 1e-5: b += 1
        t = P[min(b, len(P) - 1)] - P[a]
        t = t.normalized() if t.length > 1e-6 else Vector((0, 0, 1))
        fw = side.cross(t).normalized()
        if fw.dot(prev) < 0: fw = -fw
        prev = fw
        half = r[4] if len(r) > 4 and r[4] is not None else 180
        op = half < 179.9
        is_open |= op
        n = segs + 1 if op else segs
        rows.append(list(range(len(v), len(v) + n)))
        for j in range(n):
            ang = math.radians(centre - half + 2 * half * j / segs)
            v.append(P[i] + side * math.sin(ang) * r[1] + fw * math.cos(ang) * r[2])
    for i in range(len(rows) - 1):
        a, b = rows[i], rows[i + 1]
        c = rings[i][3] if len(rings[i]) > 3 else None
        for j in range(segs):
            k = j + 1 if is_open else (j + 1) % segs
            f.append([a[j], a[k], b[k], b[j]]); fc.append(c)
    if cap and not is_open:
        f.append(list(reversed(rows[0]))); fc.append(rings[0][3] if len(rings[0]) > 3 else None)
        f.append(rows[-1]); fc.append(rings[-2][3] if len(rings[-2]) > 3 else None)
    bm = bmesh.new(); bv = [bm.verts.new(p) for p in v]
    lay = bm.faces.layers.int.new("fc")
    for q, idx in zip(f, range(len(f))):
        try: bm.faces.new([bv[x] for x in q])[lay] = idx
        except ValueError: pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if is_open:  # orient outwards explicitly
        s = sum(((fa.calc_center_median() - sum(P, Vector()) / len(P)).dot(fa.normal)) * fa.calc_area() for fa in bm.faces)
        if s < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    big = [x for x in bm.faces if len(x.verts) > 4]
    if big: bmesh.ops.triangulate(bm, faces=big)
    me = bpy.data.meshes.new("loft"); bm.to_mesh(me); bm.free()
    if solid or smooth:
        ob = temp(me)
        if solid:
            m = ob.modifiers.new("s", "SOLIDIFY"); m.thickness = solid; m.offset = 1.0; m.use_rim = True
        if smooth:
            m = ob.modifiers.new("ss", "SUBSURF"); m.levels = m.render_levels = smooth
        me = apply_mods(ob)
    at = me.attributes.get("fc")
    ids = [d.value for d in at.data]
    cols = [fc[x] or col for x in ids]
    me.attributes.remove(at)
    return finish(me, col, mat, angle, face_cols=cols)

def tube(points, r, segs, col, mat="Clay", taper=1.0, side=None, ends=True):
    pts = [Vector(p) for p in points]
    d = (pts[-1] - pts[0]).normalized()
    if side is None:
        side = d.cross(Vector((0, 0, 1)))
        side = Vector((1, 0, 0)) if side.length < 0.3 else side.normalized()
    rr = [r * (1 + (taper - 1) * k / (len(pts) - 1)) for k in range(len(pts))]
    rings = [(p, q, q) for p, q in zip(pts, rr)]
    if ends:
        a = (pts[0] - pts[1]).normalized(); b = (pts[-1] - pts[-2]).normalized()
        rings = [(pts[0] + a * rr[0] * .65, rr[0] * .55, rr[0] * .55)] + rings + [(pts[-1] + b * rr[-1] * .65, rr[-1] * .55, rr[-1] * .55)]
    return loft(rings, segs, col, mat, side=side, cap=ends)

def ball(r, loc, col, scale=(1, 1, 1), rot=(0, 0, 0), segs=10, rings=6, mat="Clay"):
    p = [(math.sin(math.pi * k / rings) * r if 0 < k < rings else 0, -math.cos(math.pi * k / rings) * r) for k in range(rings + 1)]
    return lathe(p, segs, loc, col, rot, scale, mat, angle=None)

def _prim_mesh(p, sub=3):
    bm = bmesh.new()
    if p[0] == "s":  # ("s", centre, radii[, rot])
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
        rad = p[2] if hasattr(p[2], "__len__") else (p[2],) * 3
        rot = p[3] if len(p) > 3 else (0, 0, 0)
        bm.transform(Matrix.LocRotScale(Vector(p[1]), Euler([math.radians(a) for a in rot]), Vector(rad)))
    elif p[0] == "c":  # ("c", a, b, ra, rb) tapered capsule
        a, b = Vector(p[1]), Vector(p[2]); ra = p[3]; rb = p[4] if len(p) > 4 else ra
        n = max(3, int((b - a).length / (min(ra, rb) * 0.35)))
        for k in range(n + 1):
            t = k / n
            tmp = bmesh.new(); bmesh.ops.create_icosphere(tmp, subdivisions=2, radius=ra + (rb - ra) * t)
            tmp.transform(Matrix.Translation(a.lerp(b, t)))
            me = bpy.data.meshes.new("t"); tmp.to_mesh(me); tmp.free(); bm.from_mesh(me); bpy.data.meshes.remove(me)
    elif p[0] == "b":  # ("b", centre, size[, rot])
        bmesh.ops.create_cube(bm, size=1.0)
        rot = p[3] if len(p) > 3 else (0, 0, 0)
        bm.transform(Matrix.LocRotScale(Vector(p[1]), Euler([math.radians(a) for a in rot]), Vector(p[2])))
    me = bpy.data.meshes.new("p"); bm.to_mesh(me); bm.free()
    return me

def blob(prims, col, tris, voxel=0.01, smooth=6, cut=(), mat="Clay", cut_smooth=2, factor=0.5):
    """Sculpted form: voxel-union the primitives, melt the seams, optionally carve, then
    decimate to a triangle budget."""
    def union(ps):
        bm = bmesh.new()
        for p in ps:
            m = _prim_mesh(p); bm.from_mesh(m); bpy.data.meshes.remove(m)
        me = bpy.data.meshes.new("u"); bm.to_mesh(me); bm.free()
        return me
    ob = temp(union(prims))
    def mod(o, t, **kw):
        m = o.modifiers.new(t, t)
        for k, x in kw.items(): setattr(m, k, x)
    mod(ob, "REMESH", mode="VOXEL", voxel_size=voxel)
    mod(ob, "SMOOTH", factor=factor, iterations=smooth)
    if cut:
        co = temp(union(cut)); co.hide_render = True
        mod(co, "REMESH", mode="VOXEL", voxel_size=voxel)
        mod(ob, "BOOLEAN", operation="DIFFERENCE", object=co, solver="EXACT")
        mod(ob, "REMESH", mode="VOXEL", voxel_size=voxel)
        mod(ob, "SMOOTH", factor=0.5, iterations=cut_smooth)
    me = apply_mods(ob)
    if cut: bpy.data.objects.remove(co)
    n = sum(len(p.vertices) - 2 for p in me.polygons)
    if n > tris:
        ob = temp(me)
        mod(ob, "DECIMATE", ratio=tris / n, use_collapse_triangulate=True)
        me = apply_mods(ob)
    return finish(me, col, mat, None)

# --- assembly --------------------------------------------------------------
def join(name, parts, origin=(0, 0, 0), weighted=False):
    parts = [p for p in parts if p]
    ob = parts[0]
    if len(parts) > 1:
        with bpy.context.temp_override(active_object=ob, object=ob, selected_objects=parts, selected_editable_objects=parts):
            bpy.ops.object.join()
    if origin != (0, 0, 0):
        ob.data.transform(Matrix.Translation(-Vector(origin)))
        ob.location = origin
    ob.name = name; ob.data.name = name
    if weighted:
        m = ob.modifiers.new("wn", "WEIGHTED_NORMAL"); m.keep_sharp = True; m.weight = 70
    return ob

def move(ob, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    xform(ob.data, loc, rot, scale); return ob

def tint_vertical(ob, z0, z1, amount):
    """Fake contact shadow: darken colours towards z0."""
    me = ob.data; ca = me.color_attributes["Col"]
    for lp in me.loops:
        t = min(1, max(0, (me.vertices[lp.vertex_index].co.z - z0) / (z1 - z0)))
        k = 1 - amount * (1 - t)
        c = ca.data[lp.index].color
        ca.data[lp.index].color = (c[0] * k, c[1] * k, c[2] * k, 1)
    return ob

def tris(ob):
    dg = bpy.context.evaluated_depsgraph_get(); me = ob.evaluated_get(dg).data
    return sum(len(p.vertices) - 2 for p in me.polygons)

def save(name, skins=False, report=True):
    os.makedirs(MODELS, exist_ok=True); os.makedirs(BLENDS, exist_ok=True)
    if report:
        seen = {}
        for o in bpy.data.objects:
            if o.type == "MESH": seen[o.name] = tris(o)
        print(f"[{name}] objects={len(seen)} tris={sum(seen.values())} " + (str(seen) if len(seen) < 40 else ""))
    bpy.ops.object.select_all(action='DESELECT') if bpy.context.view_layer.objects.active else None
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLENDS, name + ".blend"), compress=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(MODELS, name + ".glb"), export_format="GLB",
        export_apply=not skins, export_yup=True, export_vertex_color="ACTIVE", export_skins=skins,
        export_animations=False, export_morph=False, export_tangents=False)

def recolor(ob, fn):
    """fn(co, normal) -> hex, evaluated per face corner with smooth normals."""
    me = ob.data; ca = me.color_attributes["Col"]; cache = {}
    for lp in me.loops:
        v = me.vertices[lp.vertex_index]
        if v.index not in cache: cache[v.index] = lin(fn(v.co, v.normal))
        ca.data[lp.index].color = cache[v.index]
    return ob

def torus(R, r, segs, sides, loc, col, rot=(0, 0, 0), scale=(1, 1, 1), mat="Clay"):
    v, f = [], []
    for i in range(segs):
        a = math.tau * i / segs
        for j in range(sides):
            b = math.tau * j / sides
            q = R + math.cos(b) * r
            v.append((math.sin(a) * q, -math.cos(a) * q, math.sin(b) * r))
            i2, j2 = (i + 1) % segs, (j + 1) % sides
            f.append((i * sides + j, i2 * sides + j, i2 * sides + j2, i * sides + j2))
    me = from_pydata(v, f); fix_normals(me)
    ob = finish(me, col, mat, None); xform(ob.data, loc, rot, scale); return ob

def picture_frame(w, h, width, depth, loc, col, mat="Clay"):
    """Ring facing -Y whose back sits at loc.y (no hidden back face)."""
    v, f = [], []
    for hw, hh, y in ((w / 2, h / 2, 0), (w / 2, h / 2, -depth), (w / 2 - width, h / 2 - width, -depth), (w / 2 - width, h / 2 - width, 0)):
        for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)): v.append((sx * hw, y, sz * hh))
    for k in range(3):
        for j in range(4):
            q = (j + 1) % 4; f.append((k * 4 + j, k * 4 + q, k * 4 + 4 + q, k * 4 + 4 + j))
    me = from_pydata(v, f)
    ob = finish(me, col, mat, 40)
    if sum(p.normal.y for p in me.polygons if abs(p.normal.y) > .9) > 0: me.flip_normals()
    xform(ob.data, loc); return ob

def pane(w, h, loc, col, mat="Glass"):
    """Single quad facing -Y."""
    me = from_pydata([(-w / 2, 0, -h / 2), (w / 2, 0, -h / 2), (w / 2, 0, h / 2), (-w / 2, 0, h / 2)], [(0, 1, 2, 3)])
    ob = finish(me, col, mat, 40); xform(ob.data, loc); return ob

def sausage_part(length=.35, r=.032, col="#FFFFFF", mat="Sausage", segs=12, bend=.009):
    R = []
    n = 9
    for k in range(n + 1):
        t = -1 + 2 * k / n
        x = t * (length / 2)
        q = max(0.0, 1 - abs(t) ** 7) ** .5
        rr = r * q if 0 < k < n else r * .18
        R.append(((x, -bend * (1 - t * t), 0), rr, rr))
    return loft(R, segs, col, mat, side=(0, 1, 0), angle=None)

def bake_ao(targets=None, dist=.5, strength=.5, rays=14, floor=False, occluders=None):
    """Bake ambient occlusion into the vertex colours (replaces screen-space AO at runtime).
    floor adds a ground plane at z = 0 as an occluder for models exported on their own."""
    if os.environ.get("NO_AO"): return  # fast preview builds
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get(); dg.update()
    vis = lambda o: o.type == "MESH" and "colonly" not in o.name and not o.name.startswith("Cloud")
    V, F = [], []
    for o in (occluders or [o for o in bpy.data.objects if vis(o)]):
        n = len(V); mw = o.matrix_world
        V += [mw @ v.co for v in o.data.vertices]; F += [[n + i for i in p.vertices] for p in o.data.polygons]
    if floor:
        n = len(V); V += [Vector((x, y, 0)) for x, y in ((-50, -50), (50, -50), (50, 50), (-50, 50))]; F.append([n, n + 1, n + 2, n + 3])
    bvh = BVHTree.FromPolygons(V, F)
    dirs = []
    for k in range(rays):  # cosine-weighted hemisphere, fixed pattern = no noise between vertices
        r = math.sqrt((k + .5) / rays); a = k * 2.39996
        dirs.append(Vector((math.cos(a) * r, math.sin(a) * r, math.sqrt(1 - r * r))))
    done = set()
    for o in (targets or [o for o in bpy.data.objects if vis(o)]):
        me = o.data
        if me.name in done: continue
        done.add(me.name); mw = o.matrix_world; nm = mw.to_3x3()
        ca = me.color_attributes["Col"]; cn = me.corner_normals; cache = {}
        glow = {i for i, m in enumerate(me.materials) if m.name.startswith(("Glow", "Glass"))}
        for p in me.polygons:
            if p.material_index in glow: continue
            mid = p.center
            for li in p.loop_indices:
                vi = me.loops[li].vertex_index; n = cn[li].vector
                key = (vi, round(n.x, 1), round(n.y, 1), round(n.z, 1))
                ao = cache.get(key)
                if ao is None:
                    wn = (nm @ n).normalized(); co = mw @ me.vertices[vi].co.lerp(mid, .03) + wn * .004
                    t = wn.orthogonal().normalized(); b = wn.cross(t); hit = 0.0
                    for d in dirs:
                        h = bvh.ray_cast(co, t * d.x + b * d.y + wn * d.z, dist)
                        if h[0] is not None: hit += 1 - h[3] / dist
                    ao = cache[key] = 1 - strength * min(1.0, hit / rays * 1.35)
                c = ca.data[li].color; ca.data[li].color = (c[0] * ao, c[1] * ao * .985 if ao < 1 else c[1], c[2] * ao * .97 if ao < 1 else c[2], 1)
