extends RefCounted
## What can be cooked and sold, from data/food.json.
## An order item or a finished dish is {bread, main, sauces, toppings, toasted}, or {drink}; items also have a dish id.
##   breads    family "bun" for hot dogs; plate = comes with the food; layout = how toppings lie on it; seconds in the toaster
##   mains     seconds on the grill (half of the real time), flip = both sides; pan = cooked in one; on = the plate it is served on
##   price     what it adds to a hot dog, or what the dish costs; cost = price in the shop, without one it is there from the start
##   when      how much people want it in each part of the day; tags are compared with data/tastes.json

const GameData = preload("res://scripts/core/game_data.gd")
const KINDS := ["dishes", "mains", "breads", "drinks", "sauces", "toppings"]
const TOPPING_PRICE := 1.5
const FITS := 0.4 ## below this it is simply not what they ordered

static func table(kind: String) -> Dictionary:
	return GameData.table("food")[kind]

static func main(id: String) -> Dictionary:
	return table("mains").get(id, {})

static func bread(id: String) -> Dictionary:
	return table("breads").get(id, {})

## Text key of something's name: bread.sesame, main.ribeye, ingredient.feta, dish.menemen ...
static func name_key(kind: String, id: String) -> String:
	return {"dishes": "dish.", "mains": "main.", "breads": "bread.", "drinks": "drink.", "sauces": "ingredient.", "toppings": "ingredient."}[kind] + id

static func icon(kind: String, id: String) -> Texture2D:
	return load("res://assets/icons/%s_%s.png" % [{"dishes": "dish", "mains": "main", "breads": "bread", "drinks": "drink", "sauces": "sauce", "toppings": "topping"}[kind], id])

## What a new stand has: everything without a price, and what its dishes need.
static func starting_menu() -> Dictionary:
	var menu := {}
	for kind: String in KINDS:
		menu[kind] = table(kind).keys().filter(func(id: String) -> bool:
			var entry: Dictionary = table(kind)[id]
			return not entry.has("cost") and (entry.has("family") or not kind in ["breads", "mains"]))
	for dish: String in menu["dishes"].duplicate():
		learn(menu, "dishes", dish)
	return menu

## The menu of a stand that has learned it all.
static func whole_menu() -> Dictionary:
	var menu := {}
	for kind: String in KINDS:
		menu[kind] = table(kind).keys().filter(func(id: String) -> bool: return not table(kind)[id].get("plate", false))
	return menu

## Adds something to the menu, with everything a dish is made of.
static func learn(menu: Dictionary, kind: String, id: String) -> void:
	if not menu[kind].has(id):
		menu[kind].append(id)
	if kind != "dishes":
		return
	var dish: Dictionary = table("dishes")[id]
	var needs := {"breads": [dish["bread"]] if dish.has("bread") else [], "mains": [dish["main"]] if dish.has("main") else [], "sauces": dish.get("sauces", []), "toppings": dish.get("toppings", [])}
	for part: String in needs:
		for need: String in needs[part]:
			if not menu[part].has(need) and not (part == "breads" and bread(need).get("plate", false)):
				menu[part].append(need)

static func new_build(bread_id: String = "") -> Dictionary:
	return {"bread": bread_id, "main": "", "doneness": -1.0, "sauces": [], "toppings": [], "toasted": false}

static func dish_item(id: String) -> Dictionary:
	var dish: Dictionary = table("dishes")[id]
	return {"dish": id, "bread": dish.get("bread", "classic"), "main": dish.get("main", ""), "sauces": dish.get("sauces", []).duplicate(), "toppings": dish.get("toppings", []).duplicate(), "toasted": dish.get("toasted", false)}

static func _family(entry: Dictionary, id: String) -> String:
	return entry.get("family", id)

## How well something fits an order: 1.0 = exactly right. Missing things count more than extras; something else entirely is 0.
static func score(item: Dictionary, build: Dictionary) -> float:
	if item.has("drink") or build.has("drink"):
		return 1.0 if item.get("drink", "") == build.get("drink", "") else 0.0
	if _family(main(item["main"]), item["main"]) != _family(main(build["main"]), build["main"]) or _family(bread(item["bread"]), item["bread"]) != _family(bread(build["bread"]), build["bread"]):
		return 0.0
	var fits := 1.0
	for kind: String in ["sauces", "toppings"]:
		var weight := 0.15 if kind == "sauces" else 0.10
		for id in item[kind]:
			if not build[kind].has(id):
				fits -= weight
		for id in build[kind]:
			if not item[kind].has(id):
				fits -= 0.05
	if item["bread"] != build["bread"]:
		fits -= 0.10
	if item["main"] != build["main"]:
		fits -= 0.15
	if item.get("toasted", false) and not build.get("toasted", false):
		fits -= 0.10
	if item["main"].is_empty() and build["sauces"].is_empty() and build["toppings"].is_empty() and not item["toppings"].is_empty():
		return 0.0 # bare bread
	return clampf(fits, 0.5, 1.0)

static func price(item: Dictionary, build: Dictionary) -> float:
	if item.has("drink"):
		return table("drinks")[item["drink"]]["price"]
	var total: float = table("dishes")[item.get("dish", "hot_dog")]["price"]
	if item.get("dish", "hot_dog") == "hot_dog":
		total += float(bread(build["bread"]).get("price", 0.0)) + float(main(build["main"]).get("price", 0.0)) + TOPPING_PRICE * build["toppings"].size()
	return total

# --- cooking ------------------------------------------------------------------------------------
## Seconds the perfect moment lasts: longer for slow food.
static func perfect_seconds(id: String) -> float:
	return clampf(float(main(id).get("seconds", 0.0)) * 0.25, 15.0, 60.0)

## One side on the fire for a moment. 0 raw, 0.85 to 1.15 golden, above 1.8 burnt, 2 is charcoal.
static func cook(id: String, side: float, delta: float, heat: float) -> float:
	var food := main(id)
	var perfect := perfect_seconds(id)
	if side < 1.0:
		side += delta * heat / (float(food["seconds"]) * (0.5 if food.get("flip", false) else 1.0))
	elif side < 1.15:
		side += delta * 0.15 / perfect
	elif side < 1.8:
		side += delta * 0.65 / (perfect * 2.0)
	else:
		side += delta * 0.2 / perfect
	return minf(side, 2.0)

## Both sides count: the one that is furthest from right decides.
static func doneness(id: String, sides: Array) -> float:
	if not main(id).get("flip", false):
		return sides[0]
	var least := minf(sides[0], sides[1])
	return least if least < 0.85 else maxf(sides[0], sides[1])

static func quality(value: float) -> String:
	return "underdone" if value < 0.85 else "golden" if value <= 1.15 else "well_done" if value <= 1.8 else "overdone"
