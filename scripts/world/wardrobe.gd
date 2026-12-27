extends RefCounted
## Dresses people: turns an entry of data/people.json plus the styles in data/wardrobe.json into a look
## for person_builder.gd. "a|b|-" means pick one ("-" is nothing), "part:0.4" means 40% of the time,
## and "part+other" are worn together.

const Builder = preload("res://scripts/world/person_builder.gd")
const GameData = preload("res://scripts/core/game_data.gd")

const DEFAULT_SLEEVE := {"tee": "short", "polo": "short", "shirt": "long", "long": "long", "sweater": "long", "hoodie": "long", "turtle": "long", "vneck": "short", "tank": "bare", "crop": "cap"}
const HATS_OVER_ANY_HAIR := ["headphones", "headband", "flowers", "bunny", "veil", "hair_bow", "party"]
const DARK_SKIN := ["#A8693F", "#8A5230", "#6B3E24"]

static func pick(options: Variant) -> String:
	var choice := String(options).split("|")[randi() % String(options).split("|").size()]
	return "" if choice == "-" else choice

static func color(palettes: String) -> String:
	var name := pick(palettes)
	if name.begins_with("#"):
		return name
	return GameData.table("wardrobe")["palettes"][name].pick_random()

## Returns {look, sex, age}. sex: "m", "f" or "" for either. uniform: colours shared by a group.
static func dress(person: Dictionary, sex: String = "", uniform: Dictionary = {}) -> Dictionary:
	var data := GameData.table("wardrobe")
	var age: String = person.get("age", "adult")
	var style: Dictionary = data["styles"][pick(person["style"])]
	sex = String(person.get("sex", sex))
	if sex.is_empty():
		sex = "m" if style.has("m") and not style.has("f") else ("f" if style.has("f") and not style.has("m") else ["m", "f"].pick_random())
	var outfits: Array = style.get("any", style.get(sex, style.get("m", style.get("f", []))))
	var outfit: Dictionary = outfits.pick_random()
	var parts: Array[String] = ["hands"]

	_choose_face(parts, person, style, sex, age)
	var hat := pick(person.get("hat", outfit.get("hat", "-")))
	var hair := _choose_hair(data, person, style, sex, age)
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
	if modest and top in ["tank", "crop", "vneck", "tee"]:
		top = "long"
	if outer and top in ["hoodie", "sweater"]:
		top = "tee"
	parts.append("top_" + top)
	var bottom := pick(outfit["bottom"])
	if modest and bottom.contains("+"):
		bottom = "long+tights"
	elif modest and bottom in ["shorts", "hotpants", "tights"]:
		bottom = "wide"
	if bottom.contains("+"):
		parts.append("skirt_" + bottom.get_slice("+", 0))
		parts.append("legs_" + bottom.get_slice("+", 1))
	else:
		parts.append("legs_" + bottom)
	parts.append("shoes_" + pick(outfit["shoes"]))
	var sleeve := pick(outfit["sleeve"]) if outfit.has("sleeve") else String(DEFAULT_SLEEVE[top])
	var covered := outer != "" and not outer in ["hivis", "waistcoat"] and not (outer == "puffer" and randf() < 0.4)
	if modest:
		sleeve = "long"
	if covered:
		sleeve = "puffy" if outer == "puffer" else "long"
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
	var wishes := {"skin": "skin", "hair": "grey" if age == "senior" else "hair", "shoes": "shoe", "metal": "gold|silver", "belt": "leather|black", "bag": "bag", "accent": "bright", "hat": "bright", "lips": "lips", "legwear": "black", "outer": "earth", "top": "bright", "bottom": "denim"}
	for source: Dictionary in [style.get("colors", {}), outfit.get("colors", {}), person.get("colors", {})]:
		wishes.merge(source, true)
	var colors := {}
	for slot: String in wishes:
		colors[slot] = color(wishes[slot])
	if colors["skin"] in DARK_SKIN and wishes["hair"] == "hair":
		colors["hair"] = color("black_hair|hair")
	colors.merge(outfit.get("look", {}), true)
	colors.merge(uniform, true)
	var patterns := {}
	for slot: String in outfit.get("patterns", {}):
		var pattern := pick(outfit["patterns"][slot])
		if pattern:
			patterns[slot] = [pattern, _second_color(pattern, colors[slot])]
	if outfit.get("dress", false):
		colors["bottom"] = colors["top"]
		colors["belt"] = colors["accent"] if randf() < 0.5 else colors["top"]
		if patterns.has("top"):
			patterns["bottom"] = patterns["top"]
	var sleeve_like := "outer" if covered else "top"
	colors["sleeve"] = colors[sleeve_like]
	if patterns.has(sleeve_like):
		patterns["sleeve"] = patterns[sleeve_like]
	return {"look": {"parts": parts, "colors": colors, "patterns": patterns, "body": _choose_body(data, person, sex, age)}, "sex": sex, "age": age}

static func _choose_face(parts: Array[String], person: Dictionary, style: Dictionary, sex: String, age: String) -> void:
	parts.append("head_" + pick("button|button|small|long|broad|hook" if sex == "m" else "button|small|small|long|broad"))
	if age == "child":
		parts[-1] = "head_" + pick("button|small")
		parts.append("eyes_" + pick("round|round|wide"))
		parts.append("brows_" + pick("normal|thin"))
		parts.append("mouth_" + pick("smile|smile|small"))
		return
	if style.has("eyes") and (sex == "f" or style["eyes"] == "liner"):
		parts.append("eyes_" + String(style["eyes"]))
	else:
		parts.append("eyes_" + pick("round|round|small|wide|sleepy" if sex == "m" else "lash|lash|lash|round|wide"))
	parts.append("brows_" + pick("normal|normal|thick|stern" if sex == "m" else "thin|thin|normal"))
	parts.append("mouth_" + (pick("smile|smile|small|flat") if sex == "m" or age == "teen" else pick("lips|lips|smile|small")))
	if sex == "m" and age != "teen":
		var beard := pick(person.get("beard", "full|goatee|moustache|handlebar|long|-|-|-|-|-|-"))
		if beard:
			parts.append("beard_" + beard)

static func _choose_hair(data: Dictionary, person: Dictionary, style: Dictionary, sex: String, age: String) -> String:
	for source in [person.get("hair", {}), style.get("hair", {})]:
		if source.has(sex):
			return pick(source[sex])
	if age == "adult" and sex == "f" and not person["style"] in ["party", "bride", "hen", "glam", "metal|party|boho|glam", "smart|glam"] and randf() < 0.07:
		return "hijab"
	return pick(data["hair"][sex if age == "adult" else "%s_%s" % [age, sex]])

static func _choose_body(data: Dictionary, person: Dictionary, sex: String, age: String) -> Dictionary:
	var group := age if age in ["teen", "child"] else sex
	var name := pick(person["bodies"]) if person.has("bodies") else GameData.weighted(data["body_weights"]["senior" if age == "senior" else group])
	if not data["bodies"][group].has(name): # e.g. "stocky" or "short" exist for one sex only
		name = "average"
	var body: Dictionary = data["bodies"][group][name].duplicate()
	for key in ["height", "waist", "face", "jaw", "arm"]:
		body[key] = float(body.get(key, 1.0)) * randf_range(0.965, 1.035)
	return body

static func _second_color(pattern: String, first: String) -> String:
	match pattern:
		"camo": return "#3C4228"
		"leopard": return "#3A2418"
		"pinstripe": return "#C9CDD8"
		"plaid": return ["#2A2028", "#F2E8D8", "#24364A"].pick_random()
	var light := Color(first).get_luminance() > 0.55
	return color("jewel|bright|dark") if light else color("white|pastel|white")
