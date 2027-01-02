extends SceneTree
## Packs what art/scripts/people.py and motions.py wrote into one resource. Run by art/scripts/build_all.sh:
##   PEOPLE_CACHE=... godot --headless --path . -s tools/pack_people.gd
##   godot --headless --path . -s tools/pack_people.gd -- motions      (only the recordings; no cache needed)

const TARGET := "res://assets/people/people.res"

func _initialize() -> void:
	if OS.get_cmdline_user_args().has("motions"):
		var packed: PeopleData = load(TARGET)
		packed.motion_info = {}
		_pack_motions(packed, _read(ProjectSettings.globalize_path("res://art/source/motions")))
		_save(packed)
		return
	var cache := OS.get_environment("PEOPLE_CACHE")
	var data := PeopleData.new()
	var body := _read(cache + "/body")
	var c: Dictionary = body["cage"]
	var points: int = c["points"]
	var all := _vectors(c["deltas"], 0.00002)
	var shapes := {}
	for s in (c["shapes"] as Array).size():
		var where := PackedInt32Array()
		var move := PackedVector3Array()
		for i in points:
			var d := all[s * points + i]
			if d.length_squared() > 1.0e-9:
				where.append(i)
				move.append(d)
		shapes[c["shapes"][s]] = [where, move]
	var joints := {}
	for name: String in c["joints"]:
		joints[name] = int(c["joints"][name])
	data.cage = {"base": _vectors(c["base"]), "count": int(c["count"]), "shapes": shapes, "uv": _pairs(c["uv"]), "eye_uv": _pairs(c["eye_uv"]), "inside": c["inside"], "bones": c["bones"],
		"weights": _shares(c["weights"]), "skin": c["skin"], "eyes": c["eyes"], "lashes": c["lashes"], "pull": _vectors(c["pull"]), "teeth": c["teeth"], "head": c["head"],
		"bone_names": PackedStringArray(c["bone_names"]), "parents": PackedInt32Array(c["parents"]), "joints": joints, "moves": body["face"]["moves"]}
	for name: String in body:
		if name.begins_with("food_"):
			var f: Dictionary = body[name]
			data.food[name] = {"points": _vectors(f["points"]), "normals": _vectors(f["normal"], 0.01), "color": f["color"], "index": f["index"]}
	for sex: String in ["f", "m"]:
		var clothes := _read(cache + "/clothes_" + sex)
		for name: String in clothes:
			var p: Dictionary = clothes[name]
			if name == "figure":
				data.normals[sex] = _vectors(p["normals"], 0.01)
				data.heels = p["heel"]
				continue
			var shared := sex == "f" and (name.begins_with("hair_") or name.begins_with("hat_") or name.begins_with("glasses_"))
			data.parts[name if shared else name + "@" + sex] = {"ref": p["ref"], "refw": _shares(p["refw"]), "off": _vectors(p["off"], 0.0001), "normal": _vectors(p["normal"], 0.02),
				"slot": p["slot"], "shade": _round(p["shade"], 64.0), "color": p["color"], "bones": p["bones"], "weights": _shares(p["weights"]),
				"index": p["index"], "covers": p["covers"], "layer": float(p["layer"])}
	_pack_motions(data, _read(ProjectSettings.globalize_path("res://art/source/motions")))
	_save(data)

func _save(data: PeopleData) -> void:
	var error := ResourceSaver.save(data, TARGET, ResourceSaver.FLAG_COMPRESS)
	print("[pack] %s: %d parts, %d food, %d motions, %.1f MB, error %d" % [TARGET, data.parts.size(), data.food.size(), data.motion_info.size(), FileAccess.get_file_as_bytes(TARGET).size() / 1048576.0, error])
	quit(error)

func _pack_motions(data: PeopleData, motions: Dictionary) -> void:
	data.motions = AnimationLibrary.new()
	var bones: Array = motions["_bones"]["names"]
	motions.erase("_bones")
	for name: String in motions:
		var m: Dictionary = motions[name]
		var frames: int = m["frames"]
		var step: float = m["length"] / (frames - 1)
		var clip := Animation.new()
		clip.length = m["length"]
		clip.loop_mode = Animation.LOOP_LINEAR if m["loop"] else Animation.LOOP_NONE
		var turns: PackedFloat32Array = m["turns"]
		var hips: PackedFloat32Array = m["hips"]
		for b in bones.size():
			var track := clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(track, NodePath("Skeleton3D:" + String(bones[b])))
			for f in frames:
				var i := (f * bones.size() + b) * 4
				clip.rotation_track_insert_key(track, f * step, Quaternion(turns[i], turns[i + 1], turns[i + 2], turns[i + 3]).normalized())
		var place := clip.add_track(Animation.TYPE_POSITION_3D)
		clip.track_set_path(place, NodePath("Skeleton3D:hips"))
		for f in frames:
			clip.position_track_insert_key(place, f * step, Vector3(hips[f * 3], hips[f * 3 + 1], hips[f * 3 + 2]))
		clip.optimize(0.004, 0.004, 3)
		data.motions.add_animation(name, clip)
		data.motion_info[name] = {"speed": float(m["speed"]), "length": float(m["length"]), "loop": bool(m["loop"]), "moment": float(m.get("moment", 0.0)), "beat": float(m.get("beat", 0.0)), "travel": float(m.get("travel", 0.0))}

func _read(path: String) -> Dictionary:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	var bytes := FileAccess.get_file_as_bytes(path + ".bin")
	for name: String in index:
		for key: String in index[name]:
			var e: Variant = index[name][key]
			if e is Array and e.size() == 3 and e[0] is String:
				var slice := bytes.slice(int(e[1]), int(e[1]) + int(e[2]) * 4)
				index[name][key] = slice.to_float32_array() if e[0] == "f" else slice.to_int32_array()
	return index

func _vectors(a: PackedFloat32Array, step: float = 0.00001) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(a.size() / 3)
	for i in out.size():
		out[i] = Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2]).snappedf(step)
	return out

func _pairs(a: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(a.size() / 2)
	for i in out.size():
		out[i] = Vector2(a[i * 2], a[i * 2 + 1])
	return out

## Four weights per point that add up to exactly 1; if they did not, points high above the ground would jump about.
func _shares(a: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(a.size())
	for i in range(0, a.size(), 4):
		var largest := i
		var total := 0.0
		for k in 4:
			out[i + k] = roundf(a[i + k] * 1024.0) / 1024.0
			total += out[i + k]
			if out[i + k] > out[largest]:
				largest = i + k
		out[largest] += 1.0 - total
	return out

func _round(a: PackedFloat32Array, steps: float) -> PackedFloat32Array:
	for i in a.size():
		a[i] = roundf(a[i] * steps) / steps
	return a
