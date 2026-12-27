extends RefCounted
## Dresses people: turns an entry of data/people.json plus the styles in data/wardrobe.json into a look
## for person_builder.gd. "a|b|-" means pick one ("-" is nothing), "part:0.4" means 40% of the time,
## and "part+other" are worn together. Bodies, faces and colouring are mixed anew for everyone.

const Builder = preload("res://scripts/world/person_builder.gd")
const GameData = preload("res://scripts/core/game_data.gd")

const DEFAULT_SLEEVE := {"tee": "short", "polo": "short", "shirt": "long", "blouse": "long", "long": "long", "sweater": "sweater", "hoodie": "sweater", "turtle": "long", "vneck": "short", "offshoulder": "cap"}
const NO_SLEEVE := ["tank", "crop", "strapless", "bra"]
const HATS_OVER_ANY_HAIR := ["headphones", "headband", "flowers", "bunny", "veil", "hair_bow", "party"]
## What the young wear instead
const FOR_THE_YOUNG := {"crop": "tee", "strapless": "tee", "offshoulder": "blouse", "bra": "tee", "tank": "tee", "vneck": "tee", "hotpants": "shorts", "mini": "pleated", "pencil": "aline", "heel": "ballet", "stiletto": "ballet", "block": "ankle", "knee": "combat", "highwaist": "slim", "leggings": "joggers"}

static func pick(options: Variant) -> String:
	var choice := String(options).split("|")[randi() % String(options).split("|").size()]
	return "" if choice == "-" else choice

static func color(palettes: String) -> String:
	var name := pick(palettes)
	if name.begins_with("#"):
		return name
	return GameData.table("wardrobe")["palettes"][name].pick_random()

static func _between(range_: Variant) -> float:
	return randf_range(range_[0], range_[1]) if range_ is Array else float(range_)

## Returns {look, sex, age}. sex: "m", "f" or "" for either. uniform: colours shared by a group.
static func dress(person: Dictionary, sex: String = "", uniform: Dictionary = {}) -> Dictionary:
	var data := GameData.table("wardrobe")
	var age: String = person.get("age", "adult")
	var young := age in ["teen", "child"]
	var style: Dictionary = data["styles"][pick(person["style"])]
	sex = String(person.get("sex", sex))
	if sex.is_empty():
		sex = ["m", "f"].pick_random()
	for i in 20: # some styles exist for one sex only
		if style.has("any") or style.has(sex):
			break
		style = data["styles"][pick(person["style"])]
	if not style.has("any") and not style.has(sex):
		sex = "f" if style.has("f") else "m"
	var outfit: Dictionary = style.get("any", style.get(sex, [])).pick_random()
	var family := _family(data)
	var parts: Array[String] = []

	var hat := pick(person.get("hat", outfit.get("hat", "-")))
	var hair := _choose_hair(data, person, style, family, sex, age)
	var modest := hair == "hijab" # comes with long sleeves and covered legs
	if modest:
		hat = ""
	if hat and not HATS_OVER_ANY_HAIR.has(hat):
		if hat == "headscarf":
			hair = ""
		elif Builder.has_part("hair_%s_hat" % hair):
			hair += "_hat"
		else:
			hair = "short_hat" if sex == "m" else "long_hat"
	if hair:
		parts.append("hair_" + hair)
	if hat:
		parts.append("hat_" + hat)

	# Clothes
	var top := pick(outfit["top"])
	var outer := pick(outfit.get("outer", "-"))
	var bottom := pick(outfit["bottom"])
	var shoes := pick(outfit["shoes"])
	if young:
		top = FOR_THE_YOUNG.get(top, top)
		bottom = "+".join(Array(bottom.split("+")).map(func(b: String) -> String: return FOR_THE_YOUNG.get(b, b)))
		shoes = FOR_THE_YOUNG.get(shoes, shoes)
	if sex == "m":
		top = {"blouse": "shirt", "crop": "tank", "strapless": "tank", "offshoulder": "tee", "bra": "tank"}.get(top, top)
		bottom = {"highwaist": "slim", "hotpants": "shorts", "leggings": "joggers"}.get(bottom.get_slice("+", 0), bottom.get_slice("+", 0))
		if bottom in ["mini", "midi", "long", "aline", "pencil", "pleated"]:
			bottom = "slim"
	if modest:
		if top in NO_SLEEVE or top in ["vneck", "tee", "offshoulder", "polo"]:
			top = "long"
		if bottom.get_slice("+", 0) in ["mini", "aline", "pencil", "pleated"]:
			bottom = "long"
		elif bottom in ["shorts", "hotpants", "leggings"]:
			bottom = "wide"
	if outer and top in ["hoodie", "sweater"]:
		top = "long"
	parts.append("top_" + top)
	for piece in bottom.split("+"):
		parts.append(("skirt_" if piece in ["mini", "aline", "midi", "long", "pencil", "pleated"] else "legs_") + piece)
	parts.append("shoes_" + shoes)
	var covered: bool = outer != "" and data["jacket_sleeves"].has(outer)
	var sleeve := pick(outfit["sleeve"]) if outfit.has("sleeve") and not top in ["sweater", "hoodie"] else String(DEFAULT_SLEEVE.get(top, ""))
	if modest and not sleeve in ["long", "bell", "sweater"]:
		sleeve = "long"
	if top in NO_SLEEVE:
		sleeve = ""
	if covered:
		sleeve = data["jacket_sleeves"][outer]
	if sleeve:
		parts.append("sleeve_" + sleeve)
	if outer:
		parts.append("outer_" + outer)
	for extra: String in outfit.get("extras", []) + person.get("extras", []):
		if randf() >= float(extra.get_slice(":", 1)):
			continue
		for part in extra.get_slice(":", 0).split("+"):
			var kind := part.get_slice("_", 0)
			var clash := parts.any(func(worn: String) -> bool: return worn == part or (kind in ["glasses", "neck", "bag", "ear"] and worn.begins_with(kind + "_") and part != "bag_roll"))
			if part == "over_straps" and outer:
				part = "over_straps_wide"
			if not clash and not (modest and kind in ["ear", "neck"]) and not (part.begins_with("neck_tie") and outer.is_empty() and top != "shirt"):
				parts.append(part)
	if not parts.any(func(worn: String) -> bool: return worn.begins_with("bag_backpack") or worn.begins_with("bag_guitar")):
		parts.erase("over_straps")
		parts.erase("over_straps_wide")
	if not parts.has("bag_crossbody"):
		parts.erase("over_crossbody")
	if not parts.has("bag_backpack"):
		parts.erase("bag_roll")

	# Colours: the person's own wishes win over the outfit's, then the style's
	var wishes := {"shoes": "shoe", "metal": "gold|gold|silver", "belt": "leather|black", "bag": "bag", "accent": "bright", "hat": "bright", "lips": "lips", "legwear": "black", "outer": "earth", "top": "bright", "bottom": "denim"}
	for source: Dictionary in [style.get("colors", {}), outfit.get("colors", {}), person.get("colors", {})]:
		wishes.merge(source, true)
	var colors := {}
	for slot: String in wishes:
		colors[slot] = color(wishes[slot])
	colors["skin"] = _vary(family["skin"].pick_random())
	if not wishes.has("hair") or (age == "senior"):
		colors["hair"] = color("grey") if age == "senior" and randf() < 0.85 else String(family["hair"].pick_random())
	colors.merge(outfit.get("look", {}), true)
	colors.merge(uniform, true)
	var patterns := {}
	for slot: String in outfit.get("patterns", {}):
		var pattern := pick(outfit["patterns"][slot])
		if pattern:
			patterns[slot] = [pattern, _second_color(pattern, colors[slot])]
	if outfit.get("dress", false):
		colors["bottom"] = colors["top"]
		colors["belt"] = colors["accent"] if randf() < 0.4 else colors["top"]
		if patterns.has("top"):
			patterns["bottom"] = patterns["top"]
	var sleeve_like := "outer" if covered else "top"
	colors["sleeve"] = colors[sleeve_like]
	if patterns.has(sleeve_like):
		patterns["sleeve"] = patterns[sleeve_like]

	var beauty := clampf(maxf(float(style.get("beauty", 0.45)), float(person.get("beauty", 0.0))) + randf_range(-0.35, 0.35), 0.0, 1.0) if age == "adult" else 0.4
	var body := _choose_body(data, person, family, sex, age, beauty)
	var face := _paint_face(person, style, family, parts, colors, sex, age)
	return {"look": {"sex": sex, "parts": parts, "colors": colors, "patterns": patterns, "shape": body["shape"], "height": body["height"], "head": body["head"], "radius": body["radius"], "face": face,
		"eye_color": String(family["eyes"].pick_random()), "lashes": sex == "f", "moves": _choose_moves(person, parts, sex, age)}, "sex": sex, "age": age}

## Where someone's family comes from decides skin, hair, eyes and features together.
static func _family(data: Dictionary) -> Dictionary:
	var weights := {}
	for name: String in data["ancestry"]:
		weights[name] = data["ancestry"][name]["weight"]
	return data["ancestry"][GameData.weighted(weights)]

static func _vary(hex: String) -> String:
	var c := Color(hex)
	c.v = clampf(c.v * randf_range(0.96, 1.03), 0.0, 1.0)
	c.s *= randf_range(0.94, 1.06)
	return "#" + c.to_html(false)

static func _choose_hair(data: Dictionary, person: Dictionary, style: Dictionary, family: Dictionary, sex: String, age: String) -> String:
	for source in [person.get("hair", {}), style.get("hair", {})]:
		if source.has(sex) and not (family.has("hair_" + sex) and source[sex] != "hijab" and randf() < 0.65):
			return pick(source[sex])
	if family.has("hair_" + sex) and age != "senior":
		return pick(family["hair_" + sex])
	return pick(data["hair"][sex if age == "adult" else "%s_%s" % [age, sex]])

static func _choose_body(data: Dictionary, person: Dictionary, family: Dictionary, sex: String, age: String, beauty: float) -> Dictionary:
	var group := age if age in ["teen", "child"] else sex
	var name := pick(person["bodies"]) if person.has("bodies") else GameData.weighted(data["body_weights"]["senior" if age == "senior" else group])
	if not data["bodies"][group].has(name): # e.g. "stocky" or "curvy" exist for one sex only
		name = {"stocky": "curvy", "tall": "model", "short": "petite", "belly": "chubby", "curvy": "stocky", "model": "tall", "petite": "short", "fit": "athletic", "hourglass": "athletic", "pear": "average"}.get(name, "average")
		if not data["bodies"][group].has(name):
			name = "average"
	var shape := {}
	match age:
		"child": shape["child"] = 1.0
		"teen": shape = {"female": 0.75, "f_thin": 0.5, "f_flat": 0.7, "child": 0.12} if sex == "f" else {"male": 0.7, "m_thin": 0.7, "child": 0.12}
		_: shape["female" if sex == "f" else "male"] = 1.0
	var height := randf_range(0.97, 1.03)
	var wanted: Dictionary = data["bodies"][group][name]
	for key: String in wanted:
		if key == "height":
			height = _between(wanted[key])
		else:
			shape[key] = shape.get(key, 0.0) + _between(wanted[key])
	if age == "adult" and sex == "f": # everybody is built a little differently
		var bust := randf_range(-0.35, 0.45)
		shape["f_bust" if bust > 0.0 else "f_flat"] = shape.get("f_bust" if bust > 0.0 else "f_flat", 0.0) + absf(bust)
	# The face: chance first, then family, then looks
	var grown := 0.35 if age == "child" else 1.0
	for feature: Array in [["nose_wide", 0.35], ["nose_long", 0.35], ["nose_up", 0.35], ["nose_hump", 0.25], ["lips_full", 0.40], ["mouth_wide", 0.35], ["eyes_big", 0.35], ["eyes_slant", 0.30], ["jaw_wide", 0.40], ["chin_long", 0.35], ["cheekbones", 0.35], ["face_round", 0.35], ["face_oval", 0.35], ["brow_low", 0.30]]:
		shape[feature[0]] = shape.get(feature[0], 0.0) + clampf(randfn(0.0, feature[1]), -0.8, 0.8) * grown * (1.0 - 0.45 * beauty)
	for feature: String in family.get("shape", {}):
		var key := feature + ("_f" if sex == "f" else "_m") if feature in ["asian", "african"] else feature
		shape[key] = shape.get(key, 0.0) + _between(family["shape"][feature]) * (0.6 if age == "child" else 1.0)
	var fine: Dictionary = {"eyes_big": 0.55, "lips_full": 0.40, "nose_wide": -0.35, "jaw_wide": -0.60, "cheekbones": 0.35, "nose_up": 0.20, "face_oval": 0.35, "brow_low": -0.35} if sex == "f" else {"jaw_wide": 0.35, "cheekbones": 0.35, "chin_long": 0.20, "nose_hump": -0.15, "eyes_big": 0.15}
	if age != "child":
		for feature: String in fine:
			shape[feature] = shape.get(feature, 0.0) + fine[feature] * (0.35 + 0.65 * beauty)
	var girth: float = 0.190 + 0.045 * maxf(shape.get("f_heavy", 0.0), shape.get("m_heavy", 0.0)) + 0.030 * maxf(shape.get("m_muscle", 0.0), shape.get("f_muscle", 0.0) * 0.6)
	if age == "child":
		girth = 0.155
	return {"shape": shape, "height": height, "head": randf_range(0.98, 1.02), "radius": clampf(girth * height, 0.15, 0.32)}

## Make-up, stubble, wrinkles and freckles; painted on by the shader.
static func _paint_face(person: Dictionary, style: Dictionary, family: Dictionary, parts: Array[String], colors: Dictionary, sex: String, age: String) -> Dictionary:
	var face := {"lips": 0.05, "liner": 0.10, "shadow": 0.0, "blush": 0.15, "brows": 0.9, "stubble": 0.0, "age": 0.0, "freckles": 0.0}
	if randf() < float(family.get("freckles", 0.0)):
		face["freckles"] = randf_range(0.3, 1.0)
	face["shadow_color"] = "#4A2C34"
	if age == "child":
		face["blush"] = 0.45
		face["brows"] = 0.6
	elif sex == "f":
		face["brows"] = randf_range(0.6, 0.85)
		var made_up: Array = {"glam": [0.85, 0.9, 0.6, 0.45], "red": [0.95, 0.7, 0.2, 0.4], "soft": [0.5, 0.5, 0.2, 0.4], "goth": [0.95, 1.0, 0.85, 0.0], "liner": [0.3, 1.0, 0.4, 0.1]}.get(style.get("makeup", ["none", "soft"].pick_random()), [0.15, 0.3, 0.05, 0.25])
		if age == "teen" and style.get("makeup", "") != "goth":
			made_up = [0.15, 0.3, 0.05, 0.3]
		face.merge({"lips": made_up[0], "liner": made_up[1], "shadow": made_up[2], "blush": made_up[3]}, true)
		face["shadow_color"] = "#1C1420" if style.get("makeup", "") == "goth" else ["#5A3440", "#6B4A3A", "#4A3A5A", "#7A5A48"].pick_random()
	else:
		if style.get("makeup", "") == "goth":
			face["liner"] = 0.8
		if age != "teen":
			var beard := pick(person.get("beard", "full|full|goatee|moustache|handlebar|long|-|-|-|-|-|-|-|-"))
			if beard:
				parts.append("beard_" + beard)
				face["stubble"] = 0.45 if beard in ["full", "long"] else 0.15
			else:
				face["stubble"] = [0.0, 0.10, 0.25, 0.45, 0.65].pick_random()
	if age == "senior":
		face["age"] = randf_range(0.7, 1.0)
	elif age == "adult":
		face["age"] = maxf(0.0, randf_range(-0.35, 0.45))
	return face

## Which recordings someone walks, waits and talks with.
static func _choose_moves(person: Dictionary, parts: Array[String], sex: String, age: String) -> Dictionary:
	var wanted: Dictionary = person.get("moves", {})
	var walk := pick(wanted.get("walk", "neutral"))
	if sex == "m" and walk in ["cross_over", "wiggle_hips", "graceful_arms"]:
		walk = ["strutting", "proud", "neutral"].pick_random()
	if sex == "f" and walk == "neutral" and age == "adult":
		walk = ["neutral", "neutral", "graceful_arms", "strutting"].pick_random()
		if parts.has("shoes_heel") or parts.has("shoes_stiletto"):
			walk = ["cross_over", "wiggle_hips", "strutting", "neutral"].pick_random()
	if walk == "on_phone_right" or walk == "walking_stick_right": # these need something in the hand
		walk = "neutral" if walk.begins_with("on") else "old"
	var idle := pick(wanted.get("idle", "neutral"))
	if idle == "on_phone_right":
		idle = "neutral"
	return {"walk": "walk_" + walk, "idle": "idle_" + idle, "talk": Array(String(wanted.get("talk", "talk_a|talk_b")).split("|")), "cheer": clampf(float(wanted.get("cheer", 0.2)) + (0.12 if sex == "f" else 0.05), 0.0, 1.0)}

static func _second_color(pattern: String, first: String) -> String:
	match pattern:
		"camo": return "#3C4228"
		"leopard": return "#3A2418"
		"pinstripe": return "#C9CDD8"
		"plaid": return ["#2A2028", "#F2E8D8", "#24364A"].pick_random()
	var light := Color(first).get_luminance() > 0.55
	return color("jewel|bright|dark") if light else color("white|pastel|white")
