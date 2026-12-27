extends SceneTree
## Dresses every type of person many times and checks that the clothes exist, fit together and vary.

const TRIES := 14
var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(what: String, problems: Array, extra: Variant = "") -> void:
	if not problems.is_empty():
		fails += 1
	print("TEST|%s|%s %s" % ["ok  " if problems.is_empty() else "FAIL", what, extra if problems.is_empty() else str(problems.slice(0, 8))])

## Skin showing between the ribs and the armpits means a garment sits too low or too high.
func bare_chest(builder, look: Dictionary, made: Dictionary) -> bool:
	var low: float = made["rest"]["chest"].y - 0.01
	var high: float = lerpf(made["rest"]["chest"].y, made["rest"]["arm_L"].y, 0.52)
	var points: PackedVector3Array = made["arrays"][Mesh.ARRAY_VERTEX]
	var codes: PackedVector2Array = made["arrays"][Mesh.ARRAY_TEX_UV2]
	var bones: PackedInt32Array = made["arrays"][Mesh.ARRAY_BONES]
	var chest: int = builder.bone("chest")
	var spine: int = builder.bone("spine")
	var count := 0
	for i in points.size():
		if int(codes[i].y) / 65536 == builder.FACE and points[i].y > low and points[i].y < high and points[i].z > 0.02 and absf(points[i].x) < 0.07 and bones[i * 4] in [chest, spine]:
			count += 1
	return count > 9

func run() -> void:
	seed(7)
	var data = load("res://scripts/core/game_data.gd")
	var wardrobe = load("res://scripts/world/wardrobe.gd")
	var builder = load("res://scripts/world/person_builder.gd")
	var people: Dictionary = data.table("people")
	var missing := {}
	var alike := []
	var immodest := []
	var odd := {}
	var broken := []
	var used := {}
	for id: String in people:
		var looks := {}
		for i in TRIES:
			var dressed: Dictionary = wardrobe.dress(people[id])
			var look: Dictionary = dressed["look"]
			var parts: Array = look["parts"]
			looks[str(parts) + str(look["colors"]["top"])] = true
			for part: String in parts:
				used[part] = true
				if not builder.has_part(part):
					missing["%s (%s)" % [part, id]] = true
			for pattern: Array in look["patterns"].values():
				if not builder.PATTERNS.has(pattern[0]):
					missing[pattern[0]] = true
			for kind: String in ["top_", "shoes_"]:
				if parts.filter(func(p: String) -> bool: return p.begins_with(kind)).size() != 1:
					odd["%s needs one %s" % [id, kind]] = true
			if not parts.any(func(p: String) -> bool: return p.begins_with("legs_") or p.begins_with("skirt_")):
				odd["%s forgot their trousers" % id] = true
			for shape: String in look["shape"]:
				if not builder.data.cage["shapes"].has(shape):
					missing["shape " + shape] = true
			for clip: String in [look["moves"]["walk"], look["moves"]["idle"]] + look["moves"]["talk"]:
				if not builder.data.motion_info.has(clip):
					missing["%s (%s)" % [clip, id]] = true
			if dressed["age"] in ["teen", "child"] and parts.any(func(p: String) -> bool: return p in ["top_crop", "top_strapless", "top_offshoulder", "top_bra", "skirt_mini", "legs_hotpants", "shoes_heel", "shoes_stiletto"]):
				immodest.append("%s %s" % [id, parts])
			for kind: String in ["hat_", "hair_", "outer_", "skirt_", "neck_", "glasses_"]:
				if parts.filter(func(p: String) -> bool: return p.begins_with(kind)).size() > 1:
					odd["%s has two of %s" % [id, kind]] = true
			if parts.has("hair_hijab") and not parts.any(func(p: String) -> bool: return p in ["sleeve_long", "sleeve_bell", "sleeve_puffy", "sleeve_jacket", "sleeve_sweater"]):
				immodest.append("%s %s" % [id, parts])
			if i < 4 and missing.is_empty():
				var made: Dictionary = builder.prepare(look)
				var points: PackedVector3Array = made["arrays"][Mesh.ARRAY_VERTEX]
				if bare_chest(builder, look, made):
					immodest.append("%s shows their chest: %s" % [id, parts])
				var box := AABB(points[0], Vector3.ZERO)
				for p in points:
					box = box.expand(p)
				if box.position.y < -0.08 or box.end.y > 2.3 or box.size.x > 1.4 or box.size.z > 1.2 or points.size() > 22000:
					broken.append("%s %s %d points" % [id, box, points.size()])
		if looks.size() < 5:
			alike.append("%s: %d" % [id, looks.size()])
	check("every piece of clothing exists", missing.keys(), "%d of %d pieces in use" % [used.size(), builder.part_names().size()])
	check("nobody wears two hats or forgets their shoes", odd.keys())
	check("a headscarf comes with covering clothes, and the young dress their age", immodest)
	check("every body is a sensible size", broken)
	check("at least 40 types of people", [] if people.size() >= 40 else [people.size()], people.size())
	check("at least five versions of each", alike)
	var unknown := []
	var tastes: Dictionary = data.table("tastes")
	for id: String in people:
		if not tastes.has(people[id]["taste"]):
			unknown.append("%s likes %s" % [id, people[id]["taste"]])
	var groups: Dictionary = data.table("groups")
	for id: String in groups:
		var members: Array = groups[id].get("members", {}).keys()
		for role: String in groups[id].get("cast", []):
			members.append_array(Array(role.split("|")).filter(func(m: String) -> bool: return m != "-"))
		for member: String in members:
			if not people.has(member.get_slice(":", 0)):
				unknown.append("%s in %s" % [member, id])
			elif id in ["couple", "hen_party", "stag_party", "party_people", "creators"] and people[member.get_slice(":", 0)].get("age", "adult") != "adult":
				unknown.append("minor in " + id)
	check("groups are made of known people, couples and parties of adults", unknown, "%d kinds of groups" % groups.size())
	var idle: Array = builder.part_names().filter(func(p: String) -> bool: return not used.has(p) and not p.begins_with("food_"))
	print("INFO|pieces nobody wore this time: ", idle)
	print("RESULT|fails=%d" % fails)
	quit(1 if fails else 0)
