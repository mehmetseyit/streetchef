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
			for kind: String in ["head_", "eyes_", "top_", "sleeve_", "shoes_", "legs_"]:
				if parts.filter(func(p: String) -> bool: return p.begins_with(kind)).size() != 1:
					odd["%s needs one %s" % [id, kind]] = true
			for kind: String in ["hat_", "hair_", "outer_", "skirt_", "neck_", "glasses_"]:
				if parts.filter(func(p: String) -> bool: return p.begins_with(kind)).size() > 1:
					odd["%s has two of %s" % [id, kind]] = true
			if parts.has("hair_hijab") and not (parts.has("sleeve_long") or parts.has("sleeve_puffy") or parts.has("legs_bare")):
				immodest.append("%s %s" % [id, parts])
			if i == 0 and missing.is_empty():
				var made: Dictionary = builder.prepare(look)
				var points: PackedVector3Array = made["arrays"][Mesh.ARRAY_VERTEX]
				var box := AABB(points[0], Vector3.ZERO)
				for p in points:
					box = box.expand(p)
				if box.position.y < -0.03 or box.end.y > 2.3 or box.size.x > 1.4 or box.size.z > 1.2 or points.size() > 5000:
					broken.append("%s %s %d points" % [id, box, points.size()])
		if looks.size() < 5:
			alike.append("%s: %d" % [id, looks.size()])
	check("every piece of clothing exists", missing.keys(), "%d of %d pieces in use" % [used.size(), builder.part_names().size()])
	check("nobody wears two hats or forgets their shoes", odd.keys())
	check("a headscarf comes with covering clothes", immodest)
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
