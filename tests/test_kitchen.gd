extends SceneTree
## The cooking station: what every click does, and a chef who cooks a whole part of the day by hand (PART=0..3, MENU=start|all).
## The bot is as quick as a person: one click every ACTION seconds, and it looks at the orders only then.

const Food = preload("res://scripts/core/food.gd")
const ACTION := 1.1
var fails := 0
var gm: Node
var st: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(what: String, ok: bool, extra: Variant = "") -> void:
	if not ok:
		fails += 1
	print("TEST|%s|%s %s" % ["ok  " if ok else "FAIL", what, extra])

func click(type: String, which: Variant, right := false) -> void:
	st.click({"type": type, "pos": Vector3.ZERO, "index": which if which is int else -1, "id": which if which is String else ""}, right)

func cook(seconds: float) -> void:
	for i in int(seconds * 10.0):
		st.cook(0.1)

func start(part: int, menu: String) -> void:
	var saves = root.get_node("SaveSystem")
	var data: Dictionary = saves.get_default_data()
	data["today"]["part"] = part
	data["today"]["event"] = OS.get_environment("EVENT") if OS.get_environment("EVENT") else "wholesale_discount"
	data["economy"]["total_customers_served"] = 20
	if menu == "all":
		data["upgrades"]["grill_capacity"] = 12
		data["menu"] = Food.whole_menu()
	saves.save_game(data)
	gm.continue_game()
	st = current_scene.get_node("CookingStation")
	st.interact(current_scene.get_node("Player"))

func run() -> void:
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 11)
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	Engine.max_fps = 0
	gm = root.get_node("GameManager")
	start(0, "all")
	await process_frame
	if not OS.has_environment("ONLY_PLAY"):
		clicks()
	st.exit_station()
	await play(int(OS.get_environment("PART")), OS.get_environment("MENU") if OS.get_environment("MENU") else "all")
	print("RESULT|fails=%d" % fails)
	quit(1 if fails else 0)

func clicks() -> void:
	gm.tickets.clear()
	gm.is_day_active = false
	# Times are half of the real ones
	for id_seconds: Array in [["beef_frank", 150], ["menemen", 240], ["bratwurst", 300], ["ribeye", 105], ["halloumi", 120], ["egg", 75]]:
		check("%s takes %d s" % id_seconds, int(Food.main(id_seconds[0])["seconds"]) == id_seconds[1])
	check("bread takes 30 s, onions 15 minutes", int(Food.bread("classic")["seconds"]) == 30 and st.ONION_SECONDS == 900.0)
	check("twelve places and a warm zone", st.grill.size() == 12 and st.warm.size() == 6)
	check("slow food stays perfect for longer", Food.perfect_seconds("bratwurst") > Food.perfect_seconds("beef_frank") and Food.perfect_seconds("beef_frank") > Food.perfect_seconds("egg"))

	# A sausage: both sides, then into the bun
	st.pick("meat", "beef_frank")
	var place: Dictionary = st.grill[0]
	click("grill", 0)
	check("raw food stays where it is", place["main"] == "beef_frank" and place["down"] == 0)
	cook(75.0)
	click("grill", 0)
	check("half the time, then it is turned over", place["down"] == 1 and place["sides"][0] >= 0.99, place["sides"])
	cook(75.0)
	click("grill", 0)
	check("without a bread it goes to the warm zone", place["main"] == "" and st.warm[0]["main"] == "beef_frank" and Food.quality(st.warm[0]["doneness"]) == "golden", st.warm[0]["doneness"])
	cook(200.0)
	check("and is still golden minutes later", st.warm[0]["doneness"] <= 1.17, st.warm[0]["doneness"])
	st.pick("breads", "sesame")
	click("warm", 0)
	click("sauces", "mustard")
	click("toppings", "pickles")
	var build: Dictionary = st.board[0]["build"]
	check("a hot dog comes together", build["bread"] == "sesame" and build["main"] == "beef_frank" and build["sauces"] == ["mustard"] and build["toppings"] == ["pickles"] and st.warm[0]["main"] == "")
	st.serve()
	check("nobody ordered: it stays", st.board[0]["build"]["bread"] == "sesame")
	click("board", 0, true)
	check("a right click throws it away", st.board[0]["build"]["bread"] == "" and st.selected == -1)

	# In a pan, and forgotten
	st.pick("eggs", "menemen")
	cook(240.0)
	click("grill", 0)
	check("menemen comes in its own pan", st.board[0]["build"]["bread"] == "pan" and st.board[0]["build"]["main"] == "menemen" and Food.quality(st.board[0]["build"]["doneness"]) == "golden")
	st.pick("meat", "beef_frank")
	cook(400.0)
	check("forgotten food burns on one side", st._doneness(st.grill[0]) < 0.5 and st.grill[0]["sides"][0] > 1.8)
	click("grill", 0)
	cook(75.0)
	click("grill", 0, true)
	check("burnt food goes into the bin", st.grill[0]["main"] == "" and st.warm.all(func(w: Dictionary) -> bool: return w["main"] == ""))

	# Toast, things without cooking, plates that are in the way
	click("toaster", 0)
	st.pick("breads", "toast")
	check("bread goes into the toaster", st.toaster[0]["bread"] == "toast")
	cook(59.0)
	click("toaster", 0)
	check("not ready after 59 s", st.toaster[0]["bread"] == "toast")
	cook(2.0)
	click("toaster", 0)
	check("toasted after a minute", st.board[1]["build"]["bread"] == "toast" and st.board[1]["build"]["toasted"])
	st.pick("eggs", "banana")
	check("banana needs no cooking", st.board[1]["build"]["main"] == "banana")
	st.pick("eggs", "yogurt")
	st.pick("eggs", "fruit")
	st.pick("breads", "classic")
	check("the board has four places", st.board.all(func(b: Dictionary) -> bool: return b["build"]["bread"] != "classic" and b["build"]["bread"] != ""))
	st.pick("breads", "classic")
	for i in 4:
		click("board", i, true)
	st.pick("breads", "classic")
	click("toaster", 2)
	check("the selected bread is warmed", st.toaster[0]["bread"] == "classic" and st.board[0]["build"]["bread"] == "")

	# Full places
	click("crate", "meat")
	for i in 13:
		st.pick("meat", "chicken")
	check("the grill is full at twelve", st.grill.all(func(p: Dictionary) -> bool: return p["main"] == "chicken") and st.status_feedback_msg != "")
	check("customers see what is on it", gm.kitchen["mains"] == {"chicken": 12}, gm.kitchen)

	# Onions and drinks
	click("toppings", "caramelized_onion")
	check("one batch of onions", st.onions == 0.0 and not gm.kitchen["onions"])
	cook(901.0)
	check("ready after 15 minutes", gm.kitchen["onions"])
	click("drinks", "coffee")
	cook(21.0)
	check("the coffee is ready", st.machines["coffee"]["ready"])
	click("drinks", "coffee")
	check("and waits for somebody", st.machines["coffee"]["ready"])
	gm.open_ticket(null, 0, [{"drink": "coffee", "owner": 0}], 1.0)
	click("drinks", "coffee")
	check("who gets it", not st.machines["coffee"]["ready"] and gm.tickets.is_empty())
	# A dressed bun waits for its own sausage
	st.reset_station()
	gm.tickets.clear()
	var order := {"dish": "hot_dog", "bread": "classic", "main": "sucuk", "sauces": ["mustard"], "toppings": [], "toasted": false}
	gm.open_ticket(null, 0, [order.merged({"owner": 0}), order.merged({"main": "veggie", "sauces": ["ketchup"], "owner": 1}, true)], 1.0)
	st.pick("breads", "classic")
	click("sauces", "mustard")
	st._put_on_grill(0, "veggie", 0.0)
	st.grill[0]["sides"] = [1.0, 1.0]
	click("grill", 0)
	check("another order's sausage stays off it", st.board[0]["build"]["main"] == "" and st.warm[0]["main"] == "veggie", st.board[0]["build"])
	st._put_on_grill(0, "sucuk", 0.0)
	st.grill[0]["sides"] = [1.0, 1.0]
	click("grill", 0)
	check("its own goes in", st.board[0]["build"]["main"] == "sucuk")
	# Every dish by hand
	var bad := []
	for id: String in Food.table("dishes"):
		if id != "hot_dog" and not make(id):
			bad.append(id)
	check("every dish can be made at the counter", bad.is_empty(), bad)

func make(id: String) -> bool:
	st.reset_station()
	gm.tickets.clear()
	var item := Food.dish_item(id)
	gm.open_ticket(null, 0, [item.merged({"owner": 0})], 1.0)
	if not Food.bread(item["bread"]).get("plate", false):
		if item["toasted"]:
			st._toast(item["bread"])
			cook(61.0)
			click("toaster", 0)
		else:
			st.pick("breads", item["bread"])
	if item["main"]:
		st.pick("eggs", item["main"])
		if Food.main(item["main"]).has("seconds"):
			var flips: bool = Food.main(item["main"]).get("flip", false)
			for side in 2 if flips else 1:
				cook(float(Food.main(item["main"])["seconds"]) * (0.5 if flips else 1.0))
				click("grill", 0)
	for kind: String in ["sauces", "toppings"]:
		for extra: String in item[kind]:
			click(kind, extra)
	st.serve()
	return gm.tickets.is_empty() and Food.score(item, item) == 1.0

# --- a chef at work -----------------------------------------------------------------------------------
var _ahead: Dictionary = {}

func play(part: int, menu: String) -> void:
	start(part, menu)
	# What people usually want at this time, to cook ahead
	var crowd = current_scene.get_node("Crowd")
	for i in 400:
		var item: Dictionary = crowd.order_for(crowd.GameData.table("people")[crowd._pick_archetype()])
		if Food.main(item["main"]).has("seconds"):
			_ahead[item["main"]] = _ahead.get(item["main"], 0) + 1
	var time := 0.0
	var now := [0.0] # for the function below
	var next := 2.0
	var opened := {}
	var waits := []
	var qualities := {}
	var paid := [0.0]
	var busy := 0.0
	var show: Node3D = current_scene.get_node("Show")
	gm.item_served.connect(func(ticket: Dictionary, result: Dictionary) -> void:
		qualities[result["quality"]] = qualities.get(result["quality"], 0) + 1
		paid[0] += result["paid"]
		if not gm.tickets.has(ticket):
			waits.append(now[0] - opened.get(ticket["id"], now[0])))
	while time < 355.0 and gm.is_day_active:
		await process_frame
		if gm.show_running:
			show._skip = true
			continue
		var delta: float = root.get_process_delta_time()
		time += delta
		now[0] = time
		if not gm.choice.is_empty() and gm.choice["left"] < 5.0:
			gm.choose(randi() % 3)
		for ticket in gm.tickets:
			if not opened.has(ticket["id"]):
				opened[ticket["id"]] = time
		busy += delta if gm.tickets.size() == 3 else 0.0
		next -= delta
		if next <= 0.0:
			next = ACTION if act() else 0.3
	waits.sort()
	var golden: float = float(qualities.get("golden", 0)) / maxf(1.0, qualities.values().reduce(func(a: int, b: int) -> int: return a + b, 0) - qualities.get("well_done", 0))
	print("INFO|%d served, $%.0f, %s, waits %.0f / %.0f / %.0f s, counter full %.0f%%" % [gm.daily_served_count, paid[0], qualities, waits[waits.size() / 4], waits[waits.size() / 2], waits[-1], 100.0 * busy / time])
	if OS.has_environment("DEBUG"):
		for t in gm.tickets: print("INFO|ticket ", t["items"].filter(func(i): return not i["done"]))
		for b in st.board: print("INFO|board ", b["build"])
		print("INFO|grill ", st.grill.map(func(g): return [g["main"], g["sides"]]), " warm ", st.warm.map(func(g): return g["main"]), " toaster ", st.toaster.map(func(g): return g["bread"]), st.status_feedback_msg)
	check("a quick chef can keep up", gm.daily_served_count >= 9 and waits[waits.size() / 2] < 110.0)
	check("most of it is golden", golden > 0.8, "%.0f%%" % (100.0 * golden))

## One sensible click. False if there was nothing to do.
func act() -> bool:
	# 1. serve what is ready
	for i in st.board.size():
		if st.board[i]["build"]["bread"] and float(gm.best_match(st.board[i]["build"]).get("score", 0.0)) >= 0.99:
			st.selected = i
			st.serve()
			return true
	# 2. food on the grill: turn it over, take it off
	for i in gm.grill_capacity:
		var place: Dictionary = st.grill[i]
		if place["main"] and (st._wants_flip(place) or st._doneness(place) >= 0.95):
			if st._wants_flip(place) or needed(place["main"]):
				st.status_feedback_msg = ""
				click("grill", i)
				return true
			if st.warm.any(func(w: Dictionary) -> bool: return w["main"] == ""):
				click("grill", i, true)
				return true
			for k in st.warm.size(): # no room for it: out with something nobody wants
				if gm.wanted("mains", st.warm[k]["main"]) == 0:
					click("warm", k, true)
					return true
			if st._doneness(place) > 1.8:
				click("grill", i, true)
				return true
	# 3. open orders, oldest first
	for ticket in gm.tickets:
		for item: Dictionary in ticket["items"]:
			if not item["done"] and work_on(item):
				return true
	# 4. cook ahead what people like
	var choices := _ahead.keys()
	choices.sort_custom(func(a: String, b: String) -> bool: return _ahead[a] > _ahead[b])
	var total := 0.0
	for id: String in choices:
		total += _ahead[id]
	for id: String in choices:
		if free_places() > 2 and gm.kitchen["mains"].get(id, 0) - gm.wanted("mains", id) < roundi(_ahead[id] / total * gm.grill_capacity * 1.1):
			st.pick("meat" if Food.main(id).get("family", "") == "sausage" else "eggs", id)
			return true
	if gm.menu["toppings"].has("caramelized_onion") and st.onions < 0.0:
		click("toppings", "caramelized_onion")
		return true
	return false

func needed(id: String) -> bool:
	if Food.main(id).has("on"):
		return gm.wanted("mains", id) > 0 and st.board.any(func(b: Dictionary) -> bool: return b["build"]["bread"] == "")
	for i in st.board.size():
		var build: Dictionary = st.board[i]["build"]
		if build["bread"] and build["main"].is_empty() and not st._meant_for_another(build, id) and gm.tickets.any(func(t: Dictionary) -> bool: return t["items"].any(func(o: Dictionary) -> bool: return not o["done"] and o.get("main", "") == id and o["bread"] == build["bread"])):
			st.selected = i
			return true
	return false

func free_places() -> int:
	return st.grill.slice(0, gm.grill_capacity).filter(func(p: Dictionary) -> bool: return p["main"] == "").size()

func work_on(item: Dictionary) -> bool:
	if item.has("drink"):
		var machine: Dictionary = st.machines[item["drink"]]
		if machine["left"] >= 0.0:
			return false
		click("drinks", item["drink"])
		return true
	# The dish that is closest on the board
	for i in st.board.size():
		var build: Dictionary = st.board[i]["build"]
		if build["bread"] != item["bread"] or build["main"] and build["main"] != item["main"] or build["toasted"] != item["toasted"]:
			continue
		if (build["sauces"] + build["toppings"]).any(func(id: String) -> bool: return not (item["sauces"] + item["toppings"]).has(id)):
			continue
		for kind: String in ["sauces", "toppings"]:
			for id: String in item[kind]:
				if not build[kind].has(id):
					st.selected = i
					click(kind, id)
					return true
		if item["main"] and build["main"].is_empty():
			st.selected = i
			return bring(item["main"])
		return false
	if Food.bread(item["bread"]).get("plate", false):
		return bring(item["main"])
	if item["toasted"] and st.toaster.all(func(t: Dictionary) -> bool: return t["bread"] != item["bread"]) and st._toast(item["bread"]):
		return true
	if item["main"] and Food.main(item["main"]).has("seconds") and not st.warm.any(func(w: Dictionary) -> bool: return w["main"] == item["main"]) and st.grill.all(func(p: Dictionary) -> bool: return p["main"] != item["main"] or st._doneness(p) < 0.7):
		return bring(item["main"]) # no hurry with the bread
	if st.board.all(func(b: Dictionary) -> bool: return b["build"]["bread"] != ""):
		return false
	if item["toasted"]:
		for i in st.toaster.size():
			if st.toaster[i]["bread"] == item["bread"]:
				if st.toaster[i]["left"] > 0.0:
					return false
				click("toaster", i)
				return true
		return st._toast(item["bread"])
	st.pick("breads", item["bread"])
	return true

## Takes a main from the warm zone, or puts one on.
func bring(id: String) -> bool:
	if not Food.main(id).has("seconds"):
		st.pick("eggs", id)
		return st.status_feedback_msg == ""
	for i in st.warm.size():
		if st.warm[i]["main"] == id:
			click("warm", i)
			return st.status_feedback_msg == ""
	if st.grill.filter(func(p: Dictionary) -> bool: return p["main"] == id).size() >= gm.wanted("mains", id) or free_places() == 0:
		return false
	st.pick("meat" if Food.main(id).get("family", "") == "sausage" else "eggs", id)
	return true
