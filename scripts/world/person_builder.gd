extends RefCounted
## Puts a person together from assets/people/people.res (made by art/scripts/people.py).
## A look is plain data: {sex, parts: [names], colors: {slot: "#hex"}, patterns: {slot: [id, "#hex"]},
##   shape: {shape name: amount}, height: scale, head: scale, face: {lips, liner, shadow, blush, beard, age, brow, freckles}}.
## The body is a set of points moved by the shapes; clothes hang on those points, so everything fits.
## All of it becomes a single mesh. prepare() is safe on a worker thread; finish() makes the mesh.

const FoodArt = preload("res://scripts/world/food_art.gd")
const FILE := "res://assets/people/people.res"
enum Slot {LITERAL, SKIN, HAIR, TOP, OUTER, BOTTOM, SHOES, ACCENT, HAT, METAL, BAG, LIPS, SLEEVE, LEGWEAR, BELT, GLOVES, EYE}
const ROUGHNESS := [0.42, 0.58, 0.55, 0.9, 0.82, 0.9, 0.5, 0.72, 0.82, 0.2, 0.58, 0.4, 0.9, 0.7, 0.5, 0.65, 0.3]
const PATTERNS := {"stripes": 1, "pinstripe": 2, "plaid": 3, "dots": 4, "flowers": 5, "camo": 6, "rugby": 7, "leopard": 8, "diamonds": 9, "band": 10, "football": 11, "halves": 12}
const FACE := 20 ## pattern numbers of things that are not cloth
const EYE := 21
const HAIR := 22

static var data: PeopleData = null
static var _food_meshes: Dictionary = {}

static func has_part(name: String) -> bool:
	load_parts()
	return data.parts.has(name) or data.parts.has(name + "@f") or data.parts.has(name + "@m") or data.food.has(name)

static func part_names() -> Array:
	load_parts()
	var names := {}
	for name: String in data.parts:
		names[name.get_slice("@", 0)] = true
	return names.keys()

## Reads the wardrobe once. Call it on the main thread before using worker threads.
static func load_parts() -> void:
	if data == null:
		data = load(FILE)

static func bone(name: String) -> int:
	return data.cage["bone_names"].find(name)

# --- the body -------------------------------------------------------------------------------
static func body_points(look: Dictionary) -> PackedVector3Array:
	var P: PackedVector3Array = data.cage["base"].duplicate()
	var shape: Dictionary = look.get("shape", {})
	for name: String in shape:
		var amount: float = shape[name]
		if absf(amount) < 0.01:
			continue
		var where: PackedInt32Array = data.cage["shapes"][name][0]
		var move: PackedVector3Array = data.cage["shapes"][name][1]
		for i in where.size():
			P[where[i]] += move[i] * amount
	var head: float = look.get("head", 1.0)
	if head != 1.0:
		var joints: Dictionary = data.cage["joints"]
		var centre := P[joints["head"]]
		for i: int in data.cage["head"]:
			P[i] = centre + (P[i] - centre) * head
		for part: String in ["eyes", "lashes", "teeth"]:
			var done := {}
			for i: int in data.cage[part]:
				if not done.has(i):
					done[i] = true
					P[i] = centre + (P[i] - centre) * head
		for name: String in joints:
			if name in ["jaw", "mouth", "crown"] or name.get_slice("_", 0) in ["eye", "lid", "brow", "smile"]:
				P[joints[name]] = centre + (P[joints[name]] - centre) * head
	return P

static func _normals(P: PackedVector3Array) -> PackedVector3Array:
	var N := PackedVector3Array()
	N.resize(data.cage["count"])
	var T: PackedInt32Array = data.cage["skin"]
	for t in range(0, T.size(), 3):
		var a := P[T[t]]
		var n := (P[T[t + 2]] - a).cross(P[T[t + 1]] - a)
		N[T[t]] += n
		N[T[t + 1]] += n
		N[T[t + 2]] += n
	for i in N.size():
		N[i] = N[i].normalized()
	return N

# --- assembling -----------------------------------------------------------------------------
static func prepare(look: Dictionary) -> Dictionary:
	var cage := data.cage
	var sex: String = look.get("sex", "m")
	var P := body_points(look)
	var skin_normals := _normals(P)
	var made_for: PackedVector3Array = data.normals[sex]

	# Final colour and pattern of every slot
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
		if slot_name == "HAIR":
			packed.append(float(HAIR * 65536))
		elif pattern.is_empty():
			packed.append(0.0)
		else:
			packed.append(float(int(PATTERNS[pattern[0]]) * 65536 + _pack(Color(String(pattern[1])))))

	# What each piece hides: skin under clothes, shirts under jackets
	var worn: Array[Dictionary] = []
	for name: String in look["parts"]:
		var part: Dictionary = data.parts.get(name + "@" + sex, data.parts.get(name, data.parts.get(name + "@f", {})))
		if not part.is_empty():
			worn.append(part)
	var hidden_from := PackedFloat32Array() ## per body point: the highest layer lying over it
	hidden_from.resize(P.size())
	hidden_from.fill(-1.0)
	for part in worn:
		var layer: float = part["layer"]
		for i: int in part["covers"]:
			hidden_from[i] = maxf(hidden_from[i], layer)

	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	var U := PackedVector2Array()
	var U2 := PackedVector2Array()
	var B := PackedInt32Array()
	var W := PackedFloat32Array()
	var I := PackedInt32Array()

	# Skin, eyes, lashes, teeth: points of the body itself
	var bones: PackedInt32Array = cage["bones"]
	var weights: PackedFloat32Array = cage["weights"]
	var uv: PackedVector2Array = cage["uv"]
	var eye_uv: PackedVector2Array = cage["eye_uv"]
	var pull: PackedVector3Array = cage["pull"]
	var mouth := {}
	for i: int in cage["inside"]:
		mouth[i] = true
	var lips_code := _pack(colors[Slot.LIPS])
	for kind: String in ["skin", "eyes", "teeth"] + (["lashes"] if look.get("lashes", sex == "f") else []):
		var T: PackedInt32Array = cage[kind]
		var made := {}
		for t in range(0, T.size(), 3):
			if kind == "skin" and hidden_from[T[t]] >= 0.0 and hidden_from[T[t + 1]] >= 0.0 and hidden_from[T[t + 2]] >= 0.0:
				continue
			for k in 3:
				var i := T[t + k]
				if not made.has(i):
					made[i] = V.size()
					V.append(P[i] + pull[i] if kind == "lashes" else P[i])
					var n := skin_normals[i] if kind == "skin" else Vector3(0, 0.2, 1)
					var color := colors[Slot.SKIN]
					var code := FACE * 65536 + lips_code
					match kind:
						"skin":
							U.append(uv[i])
							if mouth.has(i):
								color = Color("#4A1418")
						"eyes":
							n = (P[i] - P[cage["joints"]["eye_L" if P[i].x > 0.0 else "eye_R"]]).normalized()
							color = Color("#F4F1EC")
							code = EYE * 65536 + _pack(Color(look.get("eye_color", "#5A3820")))
							U.append(eye_uv[i])
						"teeth":
							color = Color("#F2EEE4")
							code = 0
							U.append(Vector2.ZERO)
						"lashes":
							color = Color("#14100E")
							code = 0
							U.append(Vector2.ZERO)
					N.append(n)
					color.a = ROUGHNESS[Slot.EYE] if kind == "eyes" else ROUGHNESS[Slot.SKIN]
					C.append(color)
					U2.append(Vector2(P[i].y, code))
					for b in 4:
						B.append(bones[i * 4 + b])
						W.append(weights[i * 4 + b])
				I.append(made[i])

	var thick_clothes: bool = look["parts"].any(func(n: String) -> bool: return n.begins_with("outer_") or n in ["top_hoodie", "top_sweater"])
	var over_collar: float = P[cage["joints"]["neck"]].y + 0.02
	var neck_z: float = P[cage["joints"]["neck"]].z
	# Clothes, hair and accessories
	for part in worn:
		var ref: PackedInt32Array = part["ref"]
		var refw: PackedFloat32Array = part["refw"]
		var off: PackedVector3Array = part["off"]
		var normal: PackedVector3Array = part["normal"]
		var shade: PackedFloat32Array = part["shade"]
		var slots: PackedInt32Array = part["slot"]
		var literal: PackedFloat32Array = part["color"]
		var index: PackedInt32Array = part["index"]
		var layer: float = part["layer"]
		var first := V.size()
		var gone := PackedByteArray()
		gone.resize(off.size())
		for i in off.size():
			var a := ref[i * 4]
			var p := off[i]
			var turn := Vector3.ZERO
			var away := Vector3.ZERO
			for k in 4:
				var w := refw[i * 4 + k]
				if w > 0.0:
					var r := ref[i * 4 + k]
					p += P[r] * w
					if r < skin_normals.size():
						turn += (skin_normals[r] - made_for[r]) * w
						away += made_for[r] * w
			p += turn * clampf(off[i].dot(away), -0.03, 0.03) # keep the distance where the body turned another way
			if thick_clothes and slots[i] == Slot.HAIR and p.y < over_collar: # long hair lies on the jacket, not in it
				p.z += (0.017 if p.z > neck_z else -0.017) * smoothstep(over_collar, over_collar - 0.05, p.y)
			gone[i] = 1 if hidden_from[a] > layer else 0
			var slot := slots[i]
			var color := Color.WHITE
			if slot == 0: # painted in its own colour
				color = Color(literal[i * 3], literal[i * 3 + 1], literal[i * 3 + 2]) * minf(shade[i], 1.0)
			else:
				var base := colors[slot]
				var k := shade[i]
				color = Color(_tone(base.r, k), _tone(base.g, k), _tone(base.b, k)) # above 1 a tint towards white
			color.a = ROUGHNESS[slot]
			V.append(p)
			N.append((normal[i] + turn * 0.8).normalized())
			C.append(color)
			U.append(Vector2(p.x, p.z))
			U2.append(Vector2(p.y, packed[slot]))
		B.append_array(part["bones"])
		W.append_array(part["weights"])
		for t in range(0, index.size(), 3):
			if gone[index[t]] + gone[index[t + 1]] + gone[index[t + 2]] < 3:
				I.append(first + index[t])
				I.append(first + index[t + 1])
				I.append(first + index[t + 2])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = V
	arrays[Mesh.ARRAY_NORMAL] = N
	arrays[Mesh.ARRAY_COLOR] = C
	arrays[Mesh.ARRAY_TEX_UV] = U
	arrays[Mesh.ARRAY_TEX_UV2] = U2
	arrays[Mesh.ARRAY_INDEX] = I
	arrays[Mesh.ARRAY_BONES] = B
	arrays[Mesh.ARRAY_WEIGHTS] = W

	var rest := {}
	for name: String in cage["joints"]:
		rest[name] = P[cage["joints"][name]]
	# How wide the hips and how deep the belly are, so arms hang clear of them
	var wide := 0.0
	var deep := 0.0
	for i in range(0, cage["count"], 2):
		if bones[i * 4] <= 2 and P[i].y < rest["chest"].y:
			wide = maxf(wide, P[i].x)
			deep = maxf(deep, P[i].z)
	return {"arrays": arrays, "lods": _simpler(arrays), "rest": rest, "height": look.get("height", 1.0), "wide": wide, "front": deep, "face": look.get("face", {}), "hair": colors[Slot.HAIR], "heel": _heel(look["parts"])}

static func _pack(c: Color) -> int:
	return roundi(c.r * 31.0) * 2048 + roundi(c.g * 63.0) * 32 + roundi(c.b * 31.0)

static func _tone(c: float, k: float) -> float:
	return c * k if k <= 1.0 else c + (1.0 - c) * (k - 1.0)

static func finish(prepared: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, prepared["arrays"], [], prepared.get("lods", {}))
	mesh.surface_set_material(0, load("res://assets/materials/Person.tres"))
	return mesh

## Simpler versions for the distance: {how coarse: triangles}. Slow enough to belong on the worker thread.
static func _simpler(arrays: Array) -> Dictionary:
	var tool := ImporterMesh.new()
	tool.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tool.generate_lods(60.0, 25.0, [])
	var lods := {}
	for i in tool.get_surface_lod_count(0):
		lods[tool.get_surface_lod_size(0, i)] = tool.get_surface_lod_indices(0, i)
	return lods

static func _heel(parts: Array) -> float:
	for name: String in parts:
		if data.heels.has(name):
			return data.heels[name]
	return 0.0

## Hair colour, make-up, stubble and age go to the shader per person.
static func paint(body: MeshInstance3D, prepared: Dictionary) -> void:
	var face: Dictionary = prepared["face"]
	body.set_instance_shader_parameter("hair_color", face.get("brow_color", prepared["hair"]))
	body.set_instance_shader_parameter("shadow_color", Color(face.get("shadow_color", "#5A3440")))
	body.set_instance_shader_parameter("makeup", Vector4(face.get("lips", 0.1), face.get("liner", 0.12), face.get("shadow", 0.0), face.get("blush", 0.15)))
	body.set_instance_shader_parameter("features", Vector4(face.get("stubble", 0.0), face.get("age", 0.0), face.get("brows", 0.85), face.get("freckles", 0.0)))

## A small prop for the hand, e.g. food(["food_phone"]). Shared by everyone who holds the same.
static func food(parts: Array) -> ArrayMesh:
	var key := ",".join(parts)
	if _food_meshes.has(key):
		return _food_meshes[key]
	load_parts()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	var U := PackedVector2Array()
	var I := PackedInt32Array()
	for name: String in parts:
		var part: Dictionary = data.food[name]
		for i: int in part["index"]:
			I.append(V.size() + i)
		V.append_array(part["points"])
		N.append_array(part["normals"])
		var c: PackedFloat32Array = part["color"]
		for i in range(0, c.size(), 3):
			C.append(Color(c[i], c[i + 1], c[i + 2], 0.42))
			U.append(Vector2.ZERO)
	arrays[Mesh.ARRAY_VERTEX] = V
	arrays[Mesh.ARRAY_NORMAL] = N
	arrays[Mesh.ARRAY_COLOR] = C
	arrays[Mesh.ARRAY_TEX_UV] = U
	arrays[Mesh.ARRAY_TEX_UV2] = U
	arrays[Mesh.ARRAY_INDEX] = I
	_food_meshes[key] = finish({"arrays": arrays})
	return _food_meshes[key]

const IN_HAND := 0.585 ## food on the counter is modelled larger than life

## A dish or drink as the chef made it, see food_art.gd.
static func dish(build: Dictionary) -> ArrayMesh:
	var key := "dish %s" % [build]
	if not _food_meshes.has(key):
		_food_meshes[key] = _prop(FoodArt.to_go(build), IN_HAND * (1.25 if build.has("drink") else 1.0))
	return _food_meshes[key]

static func fork() -> ArrayMesh:
	if not _food_meshes.has("fork"):
		_food_meshes["fork"] = _prop(FoodArt.gather([{"object": "Fork", "lift": 0.0}]), 0.9)
	return _food_meshes["fork"]

static func _prop(from: Dictionary, size: float) -> ArrayMesh:
	if from["points"].is_empty(): # without a screen there are no models to copy
		return food(["food_classic"])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var V: PackedVector3Array = from["points"]
	var C: PackedColorArray = from["colors"]
	var U := PackedVector2Array()
	U.resize(V.size())
	for i in V.size():
		V[i] *= size
		C[i] = Color(C[i].linear_to_srgb(), 0.42)
	arrays[Mesh.ARRAY_VERTEX] = V
	arrays[Mesh.ARRAY_NORMAL] = from["normals"]
	arrays[Mesh.ARRAY_COLOR] = C
	arrays[Mesh.ARRAY_TEX_UV] = U
	arrays[Mesh.ARRAY_TEX_UV2] = U
	arrays[Mesh.ARRAY_INDEX] = from["index"]
	return finish({"arrays": arrays})
