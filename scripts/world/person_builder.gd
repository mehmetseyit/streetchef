extends RefCounted
## Assembles a person from the wardrobe (assets/models/people_*.glb, made by art/scripts/people.py).
## A look is plain data: {parts: [names], colors: {slot: "#hex"}, patterns: {slot: [id, "#hex"]}, body: {...}}.
## Everything is reshaped to the body, coloured and merged, so a person costs a single draw call.
## prepare() is safe to run on a worker thread; finish() turns its result into nodes' resources.

const MODELS := ["people_body", "people_head", "people_gear", "people_food"]
enum Slot {LITERAL, SKIN, HAIR, TOP, OUTER, BOTTOM, SHOES, ACCENT, HAT, METAL, BAG, LIPS, SLEEVE, LEGWEAR, BELT, GLOVES}
const ROUGHNESS := [0.42, 0.62, 0.58, 0.9, 0.82, 0.9, 0.5, 0.72, 0.82, 0.2, 0.58, 0.4, 0.9, 0.8, 0.5, 0.65]
const PATTERNS := {"stripes": 1, "pinstripe": 2, "plaid": 3, "dots": 4, "flowers": 5, "camo": 6, "rugby": 7, "leopard": 8, "diamonds": 9, "band": 10, "football": 11, "halves": 12}

## name, parent, joint position on the mannequin
const BONES := [
	["hips", -1, Vector3(0, 0.74, 0)], ["spine", 0, Vector3(0, 0.86, 0)], ["head", 1, Vector3(0, 1.29, 0)],
	["eyes", 2, Vector3(0, 1.5284, 0.1582)], ["brows", 2, Vector3(0, 1.5872, 0.1695)], ["mouth", 2, Vector3(0, 1.4019, 0.1582)], ["mouth_open", 2, Vector3(0, 1.4019, 0.1526)],
	["arm_L", 1, Vector3(0.183, 1.185, 0)], ["fore_L", 7, Vector3(0.217, 0.945, 0)], ["arm_R", 1, Vector3(-0.183, 1.185, 0)], ["fore_R", 9, Vector3(-0.217, 0.945, 0)],
	["leg_L", 0, Vector3(0.08, 0.74, 0)], ["shin_L", 11, Vector3(0.08, 0.40, 0)], ["leg_R", 0, Vector3(-0.08, 0.74, 0)], ["shin_R", 13, Vector3(-0.08, 0.40, 0)]
]
const HEAD := Vector3(0, 1.29, 0)
const ANCHORS := [Vector3.ZERO, Vector3(0, 1.05, 0.116), Vector3(0, 0.90, 0.108), Vector3(0, 1.05, -0.116), Vector3(0.146, 0.80, 0), Vector3(-0.146, 0.80, 0), Vector3(0, 1.25, 0)]
enum Group {TORSO, ARM_L, ARM_R, LEG_L, LEG_R, HEAD, CARRIED}

## Body shape: multipliers on the mannequin. belly, bust and seat push outwards (front, front, back).
const SHAPE := {"height": 1.0, "head": 1.0, "hip": 1.0, "waist": 1.0, "chest": 1.0, "shoulder": 1.0, "neck": 1.0, "belly": 0.0, "bust": 0.0, "seat": 0.0,
	"arm": 1.0, "fore": 1.0, "thigh": 1.0, "calf": 1.0, "face": 1.0, "jaw": 1.0}
const STEPS := 128      ## height samples in the reshaping tables
const PER_METRE := 64.0

static var _parts: Dictionary = {}
static var _food_meshes: Dictionary = {}

static func has_part(name: String) -> bool:
	load_parts()
	return _parts.has(name)

static func part_names() -> Array:
	load_parts()
	return _parts.keys()

## Reads the wardrobe once. Call it on the main thread before using worker threads.
static func load_parts() -> void:
	if not _parts.is_empty():
		return
	var bone_index := {}
	for i in BONES.size():
		bone_index[BONES[i][0]] = i
	for file: String in MODELS:
		var root := (load("res://assets/models/%s.glb" % file) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			_parts[String(mi.name)] = _read_part(String(mi.name), mi, bone_index)
		root.free()

static func _read_part(name: String, mi: MeshInstance3D, bone_index: Dictionary) -> Dictionary:
	var arrays := mi.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var slots := PackedInt32Array()
	var groups := PackedInt32Array()
	var bones := PackedInt32Array()
	slots.resize(points.size())
	groups.resize(points.size())
	for i in points.size():
		slots[i] = roundi(uv[i].x)
	if mi.skin:
		var remap := PackedInt32Array()
		var skeleton := mi.get_node(mi.skeleton) as Skeleton3D
		for b in mi.skin.get_bind_count():
			var bone := String(mi.skin.get_bind_name(b))
			remap.append(bone_index[bone if bone else String(skeleton.get_bone_name(mi.skin.get_bind_bone(b)))])
		bones = (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).duplicate()
		for i in bones.size():
			bones[i] = remap[bones[i]]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var on_legs := name.begins_with("legs_") or name.begins_with("shoes_") or name == "over_cargo"
		for i in points.size():
			var strongest := 0
			for k in 4:
				if weights[i * 4 + k] > weights[i * 4 + strongest]:
					strongest = k
			var bone := bones[i * 4 + strongest]
			if bone >= 2 and bone <= 6:
				groups[i] = Group.HEAD
			elif bone >= 7 and bone <= 10:
				groups[i] = Group.CARRIED if name.begins_with("bag_") else (Group.ARM_L if bone <= 8 else Group.ARM_R)
			elif bone >= 11 and on_legs:
				groups[i] = Group.LEG_L if bone <= 12 else Group.LEG_R
	return {
		"points": points, "normals": arrays[Mesh.ARRAY_NORMAL], "shade": arrays[Mesh.ARRAY_COLOR], "slots": slots, "groups": groups,
		"bones": bones, "weights": arrays[Mesh.ARRAY_WEIGHTS], "index": arrays[Mesh.ARRAY_INDEX], "anchor": roundi(uv[0].y)
	}

# --- reshaping ------------------------------------------------------------------------------
static func _curve(y: float, keys: Array) -> float:
	if y <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if y <= keys[i][0]:
			return lerpf(keys[i - 1][1], keys[i][1], smoothstep(keys[i - 1][0], keys[i][0], y))
	return keys[-1][1]

static func _bump(y: float, centre: float, width: float) -> float:
	return exp(-pow((y - centre) / width, 2.0))

## Tables by height: [side, front, back] scale for the torso, one thickness each for arms and legs, side and depth for the head.
static func _tables(s: Dictionary) -> Dictionary:
	var side := PackedFloat32Array()
	var front := PackedFloat32Array()
	var back := PackedFloat32Array()
	var arm := PackedFloat32Array()
	var leg := PackedFloat32Array()
	var face := PackedFloat32Array()
	# The top of the leg follows the hips, so trousers meet the waistband without a step
	var leg_out: float = joints(s)["leg"] + 0.08
	var leg_top := clampf((0.150 * s["hip"] - leg_out) / 0.072, 0.7, maxf(1.0, s["thigh"]))
	for i in STEPS + 1:
		var y := i / PER_METRE
		var torso := _curve(y, [[0.70, s["hip"]], [0.78, s["hip"]], [0.90, s["waist"]], [1.09, s["chest"]], [1.18, s["shoulder"]], [1.25, s["neck"]]])
		var depth := 1.0 + (torso - 1.0) * (0.75 if torso > 1.0 else 0.6)
		side.append(torso)
		front.append(depth + s["belly"] * _bump(y, 0.91, 0.13) + s["bust"] * _bump(y, 1.085, 0.052))
		back.append(depth + s["seat"] * _bump(y, 0.75, 0.075))
		arm.append(_curve(y, [[0.70, 1.0 + (s["fore"] - 1.0) * 0.35], [0.78, s["fore"]], [0.90, s["fore"]], [1.02, s["arm"]], [1.20, s["arm"]]]))
		leg.append(_curve(y, [[0.06, 1.0 + (s["calf"] - 1.0) * 0.25], [0.24, s["calf"]], [0.38, s["calf"]], [0.56, s["thigh"]], [0.64, s["thigh"]], [0.75, leg_top]]))
		face.append(_curve(y, [[1.27, s["neck"]], [1.36, s["jaw"]], [1.44, s["jaw"]], [1.54, s["face"]], [1.70, s["face"]]]))
	return {"side": side, "front": front, "back": back, "arm": arm, "leg": leg, "face": face}

static func _at(table: PackedFloat32Array, y: float) -> float:
	var f := clampf(y * PER_METRE, 0.0, STEPS - 1.001)
	var i := int(f)
	return lerpf(table[i], table[i + 1], f - i)

## Arms and legs move apart so thick limbs and wide bodies do not run into each other.
static func joints(shape: Dictionary) -> Dictionary:
	var leg_out: float = maxf(0.08 * (0.55 + 0.45 * shape["hip"]), 0.071 * shape["thigh"])
	var arm_out: float = 0.183 * (0.35 + 0.65 * shape["shoulder"]) + 0.028 * (shape["arm"] - 1.0)
	return {"arm": arm_out - 0.183, "leg": leg_out - 0.08}

static func shape_of(body: Dictionary) -> Dictionary:
	var shape := SHAPE.duplicate()
	shape.merge(body, true)
	return shape

# --- assembling -----------------------------------------------------------------------------
static func prepare(look: Dictionary) -> Dictionary:
	var shape := shape_of(look.get("body", {}))
	var t := _tables(shape)
	var out := joints(shape)
	var head_size: float = shape["head"]
	var side: PackedFloat32Array = t["side"]
	var front: PackedFloat32Array = t["front"]
	var back: PackedFloat32Array = t["back"]

	# Final colour, roughness and pattern of every slot
	var colors: Array[Color] = []
	var packed := PackedFloat32Array()
	var given: Dictionary = look["colors"]
	var patterns: Dictionary = look.get("patterns", {})
	for slot_name: String in Slot:
		var key := slot_name.to_lower()
		var fallback := {"SLEEVE": "top", "GLOVES": "skin", "BELT": "shoes", "LEGWEAR": "bottom", "LIPS": "skin", "OUTER": "top", "HAT": "accent", "BAG": "accent", "METAL": "gold"}.get(slot_name, "") as String
		var hex: String = given.get(key, given.get(fallback, "#D9A93F" if slot_name == "METAL" else "#808080"))
		colors.append(Color(hex))
		var pattern: Array = patterns.get(key, [])
		if pattern.is_empty():
			packed.append(0.0)
		else:
			var c := Color(String(pattern[1]))
			packed.append(float(int(PATTERNS[pattern[0]]) * 65536 + roundi(c.r * 31.0) * 2048 + roundi(c.g * 63.0) * 32 + roundi(c.b * 31.0)))

	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	var U := PackedVector2Array()
	var U2 := PackedVector2Array()
	var B := PackedInt32Array()
	var W := PackedFloat32Array()
	var I := PackedInt32Array()
	for part_name: String in look["parts"]:
		var part: Dictionary = _parts[part_name]
		var points: PackedVector3Array = part["points"]
		var normals: PackedVector3Array = part["normals"]
		var shade: PackedColorArray = part["shade"]
		var slots: PackedInt32Array = part["slots"]
		var groups: PackedInt32Array = part["groups"]
		var first := V.size()
		var anchor: Vector3 = ANCHORS[part["anchor"]]
		var shift := Vector3.ZERO
		if part["anchor"] > 0:
			shift = Vector3(anchor.x * _at(side, anchor.y), anchor.y, anchor.z * _at(front if anchor.z > 0.0 else back, anchor.y)) - anchor
		for i in points.size():
			var p := points[i]
			var n := normals[i]
			var slot := slots[i]
			var color := shade[i]
			if slot > 0:
				var base := colors[slot]
				var k := Vector3(color.r, color.g, color.b) * 2.0
				# Above 1 the shade is a tint towards white rather than an overexposed colour
				color = Color(_tone(base.r, k.x), _tone(base.g, k.y), _tone(base.b, k.z))
			color.a = ROUGHNESS[slot]
			C.append(color)
			var centre_x := 0.0
			match groups[i]:
				Group.TORSO:
					if part["anchor"] > 0:
						p += shift
					else:
						var depth := front if p.z > 0.0 else back
						var sx := _at(side, p.y)
						var sz := _at(depth, p.y)
						var dx := (_at(side, p.y + 0.012) - _at(side, p.y - 0.012)) / 0.024
						var dz := (_at(depth, p.y + 0.012) - _at(depth, p.y - 0.012)) / 0.024
						n = Vector3(n.x / sx, n.y - p.x * dx * n.x / sx - p.z * dz * n.z / sz, n.z / sz).normalized()
						p = Vector3(p.x * sx, p.y, p.z * sz)
				Group.ARM_L, Group.ARM_R:
					var way := 1.0 if groups[i] == Group.ARM_L else -1.0
					centre_x = way * (0.193 + (1.185 - p.y) * 0.10)
					var a := _at(t["arm"], p.y)
					p = Vector3(centre_x + (p.x - centre_x) * a + way * out["arm"], p.y - maxf(0.0, a - 1.0) * 0.025 * smoothstep(0.95, 1.18, p.y), p.z * a)
				Group.LEG_L, Group.LEG_R:
					var way := 1.0 if groups[i] == Group.LEG_L else -1.0
					centre_x = way * 0.08
					var l := _at(t["leg"], p.y)
					p = Vector3(centre_x + (p.x - centre_x) * l + way * out["leg"], p.y, p.z * l)
				Group.HEAD:
					var f := _at(t["face"], p.y)
					p = HEAD + (Vector3(p.x * f, p.y, p.z * (1.0 + (f - 1.0) * 0.5)) - HEAD) * head_size
				Group.CARRIED:
					p.x += out["arm"]
			V.append(p)
			N.append(n)
			var q := points[i]
			U.append(Vector2(q.x - centre_x, q.z))
			U2.append(Vector2(q.y, packed[slot]))
		if not part["bones"].is_empty():
			B.append_array(part["bones"])
			W.append_array(part["weights"])
		for i: int in part["index"]:
			I.append(first + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = V
	arrays[Mesh.ARRAY_NORMAL] = N
	arrays[Mesh.ARRAY_COLOR] = C
	arrays[Mesh.ARRAY_TEX_UV] = U
	arrays[Mesh.ARRAY_TEX_UV2] = U2
	arrays[Mesh.ARRAY_INDEX] = I
	if not B.is_empty():
		arrays[Mesh.ARRAY_BONES] = B
		arrays[Mesh.ARRAY_WEIGHTS] = W

	var rest := PackedVector3Array()
	for bone: Array in BONES:
		var at: Vector3 = bone[2]
		var name: String = bone[0]
		if name.begins_with("arm") or name.begins_with("fore"):
			at.x += signf(at.x) * out["arm"]
		elif name.begins_with("leg") or name.begins_with("shin"):
			at.x += signf(at.x) * out["leg"]
		elif at.y > HEAD.y:
			at = HEAD + (at - HEAD) * head_size
		rest.append(at)
	# How far the arms must lean out to clear the hips and belly, and where the belly ends in front
	var lean := 0.0
	for y: float in [0.72, 0.80, 0.90, 1.0]:
		var clear: float = 0.150 * _at(side, y) + 0.050 * shape["fore"] - (absf(rest[7].x) + (1.185 - y) * 0.13)
		lean = maxf(lean, clear / (1.185 - y))
	return {"arrays": arrays, "rest": rest, "height": shape["height"], "lean": clampf(lean, 0.0, 0.6), "front": 0.112 * _at(front, 0.93)}

static func _tone(c: float, k: float) -> float:
	return c * k if k <= 1.0 else c + (1.0 - c) * (k - 1.0)

static func finish(prepared: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, prepared["arrays"])
	mesh.surface_set_material(0, load("res://assets/materials/Person.tres"))
	return mesh

## A small prop for the hand, e.g. food(["food_classic", "food_mustard"]). Shared by everyone who holds the same.
static func food(parts: Array) -> ArrayMesh:
	var key := ",".join(parts)
	if not _food_meshes.has(key):
		load_parts()
		_food_meshes[key] = finish(prepare({"parts": parts, "colors": {}}))
	return _food_meshes[key]
