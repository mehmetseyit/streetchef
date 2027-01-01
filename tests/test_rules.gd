extends SceneTree
## Saves (old and new), the parts of the day, and how hot dogs are matched to orders.

var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(what: String, ok: bool, extra: Variant = "") -> void:
	if not ok:
		fails += 1
	print("TEST|%s|%s %s" % ["ok  " if ok else "FAIL", what, extra])

const Food = preload("res://scripts/core/food.gd")

func build(sauces: Array, toppings: Array, bread := "classic", doneness := 1.0, main := "beef_frank") -> Dictionary:
	return {"bread": bread, "main": main, "doneness": doneness, "sauces": sauces, "toppings": toppings, "toasted": false}

func order(sauces: Array, toppings: Array, bread := "classic", toasted := false) -> Dictionary:
	return {"dish": "hot_dog", "bread": bread, "main": "beef_frank", "sauces": sauces, "toppings": toppings, "toasted": toasted, "owner": 0}

func run() -> void:
	var gm = root.get_node("GameManager")
	var saves = root.get_node("SaveSystem")

	# A save written by the first version of the game
	var old := {
		"save_version": "1.0.0", "meta": {"day_number": 9.0, "total_playtime_seconds": 1234.5},
		"economy": {"wallet_balance": 321.5, "lifetime_earnings": 900.0, "total_customers_served": 44.0},
		"unlocked_ingredients": {"sauces": ["mustard", "ketchup", "mayo", "bbq"], "garnishes": ["pickles", "caramelized_onion"], "buns": ["classic", "sesame"], "proteins": ["beef_frank"]},
		"upgrades": {"grill_capacity": 4.0, "grill_heat_speed": 1.3, "has_ergonomic_dispensers": true, "active_awning_skin": "mint_pastel", "active_wood_finish": "honey_oak", "has_lanterns": true, "owned_awnings": ["coral_stripe", "mint_pastel"], "owned_woods": ["honey_oak"]}
	}
	var file := FileAccess.open(saves.SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	gm.continue_game()
	check("old save keeps its progress", gm.current_day == 9 and gm.money == 321.5 and gm.total_customers_served == 44 and gm.grill_capacity == 12 and gm.has_lanterns and gm.menu["sauces"].size() == 4 and gm.active_awning_skin == "mint_pastel")
	check("it keeps its food and gets the breakfast", gm.menu["toppings"].has("caramelized_onion") and gm.menu["breads"].has("sesame") and gm.menu["dishes"].has("simit") and gm.menu["mains"].has("greens_eggs") and gm.menu["drinks"] == ["tea"], gm.menu)
	check("old save starts in the morning", gm.day_part == 0 and is_equal_approx(gm.clock_hours(), 7.0))
	check("it is stored in the new format", saves.load_game()["save_version"] == saves.VERSION)

	# Parts of the day, saved as each one begins
	var parts := []
	gm.day_part_changed.connect(func(part: int) -> void: parts.append(part))
	gm.daily_served_count = 5
	gm.daily_earnings = 77.0
	gm.time_elapsed = 2 * gm.PART_SECONDS - 0.01
	gm.day_part = 1
	gm._process(0.02)
	check("afternoon begins at 15:00", parts == [2] and absf(gm.clock_hours() - 15.0) < 0.01, gm.clock_hours())
	gm.money = 1.0
	gm.continue_game()
	check("continuing resumes at that part", gm.day_part == 2 and gm.time_elapsed == 2 * gm.PART_SECONDS and gm.money == 321.5)
	check("and keeps the day's numbers", gm.daily_served_count == 5 and gm.daily_earnings == 77.0)
	for id: String in ["sunny_festival", "cozy_rain", "wholesale_discount"]:
		gm.current_modifier = gm.event(id)
		saves.save_game(gm.get_current_save_dict())
		var kept := true
		for i in 8: # a new roll would differ sooner or later
			gm.continue_game()
			kept = kept and gm.current_modifier["id"] == id
		check("the event lasts all day: " + id, kept)
	check("day length is 24 minutes", gm.day_duration == 24.0 * 60.0)

	# Matching
	var customer := Node.new()
	gm.tickets.clear()
	gm.current_modifier = {"id": "sunny_festival", "tip_bonus": 0.0}
	gm.has_ergonomic_dispensers = false
	var a: Dictionary = gm.open_ticket(customer, 0, [order(["mustard"], [])], 1.0)
	var b: Dictionary = gm.open_ticket(customer, 1, [order(["ketchup"], ["pickles"])], 1.0)
	var c: Dictionary = gm.open_ticket(customer, 2, [order(["mustard"], [], "sesame"), order(["bbq"], [])], 1.0)
	check("exact order wins", gm.best_match(build(["ketchup"], ["pickles"]))["ticket"] == b)
	check("bun type matters", gm.best_match(build(["mustard"], [], "sesame"))["ticket"] == c)
	check("oldest wins a tie", gm.best_match(build(["mustard"], []))["ticket"] == a)
	var result: Dictionary = gm.deliver(build(["ketchup"], ["pickles"]))
	check("perfect hot dog pays 150%", is_equal_approx(result["paid"], 13.5 * 1.5) and result["quality"] == "golden", result)
	check("only that order closes", gm.tickets == [a, c])
	gm.deliver(build(["bbq"], []))
	check("a group order stays open until complete", gm.tickets == [a, c])
	gm.deliver(build(["mustard"], [], "sesame"))
	check("then closes", gm.tickets == [a])
	result = gm.deliver(build(["ketchup"], [], "classic", 0.6))
	check("wrong and underdone still sells, for less", result["ok"] and result["paid"] < 10.0 and result["quality"] == "underdone", result)

	# Other dishes and drinks
	gm.tickets.clear()
	var d: Dictionary = gm.open_ticket(customer, 0, [Food.dish_item("menemen").merged({"owner": 0}), {"drink": "tea", "owner": 0}], 1.0)
	check("a hot dog is no menemen", not gm.deliver(build(["mustard"], []))["ok"] and gm.tickets == [d])
	check("coffee is no tea", not gm.deliver({"drink": "coffee"})["ok"])
	result = gm.deliver({"drink": "tea"})
	check("tea has its own price", result["ok"] and is_equal_approx(result["paid"], 2.5) and result["quality"] == "well_done", result["paid"])
	result = gm.deliver(build([], [], "pan", 1.0, "menemen"))
	check("perfect menemen pays 150%", is_equal_approx(result["paid"], 15.0 * 1.5) and gm.tickets.is_empty(), result["paid"])
	gm.open_ticket(customer, 0, [order(["mustard"], [])], 1.0)
	result = gm.deliver(build(["mustard"], [], "pretzel", 1.0, "chicken"))
	check("another sausage in another bun sells, for less", is_equal_approx(result["match"], 0.75), result["match"])
	check("every dish can be made and fits its order", Food.table("dishes").keys().all(func(id: String) -> bool:
		var item := Food.dish_item(id)
		return Food.score(item, {"bread": item["bread"], "main": item["main"] if item["main"] or id != "hot_dog" else "beef_frank", "sauces": item["sauces"], "toppings": item["toppings"], "toasted": item["toasted"]}) == 1.0 or id == "hot_dog"))

	# The shop: one thing at a time, and a dish brings what it is made of
	gm.menu = Food.starting_menu()
	gm.current_modifier = {"id": "sunny_festival"}
	check("a new stand has a few dishes", gm.menu["dishes"] == ["hot_dog", "greens_eggs", "simit", "yogurt"] and gm.menu["breads"] == ["classic", "simit"], gm.menu)
	gm.money = 60.0
	check("omelette wrap comes with its ingredients", gm.buy_food("dishes", "omelette_wrap") and gm.menu["breads"].has("lavash") and gm.menu["mains"].has("omelette") and gm.menu["toppings"].has("spinach") and gm.money == 5.0)
	check("no money, no coffee", not gm.buy_food("drinks", "coffee") and not gm.menu["drinks"].has("coffee"))
	check("the cheapest are offered first", gm.offers("dishes", 3) == ["fruit_cup", "banana_toast", "sucuk_eggs"], gm.offers("dishes", 3))
	saves.save_game(gm.get_current_save_dict())
	gm.continue_game()
	check("the menu is saved", gm.menu["breads"].has("lavash") and not gm.menu["dishes"].has("menemen"))
	gm.tickets.clear()

	# Toasted buns on a rainy day
	gm.tickets.clear()
	gm.current_modifier = {"id": "cozy_rain", "toast_bonus": 3.0}
	for i in 2:
		gm.open_ticket(customer, i, [order(["mustard"], [], "classic", true)], 1.0)
	result = gm.deliver(build(["mustard"], []).merged({"toasted": true}, true))
	check("a toasted bun earns $3 more", is_equal_approx(result["paid"], 15.0 * 1.5), result["paid"])
	result = gm.deliver(build(["mustard"], []))
	check("an untoasted one still sells", result["ok"] and is_equal_approx(result["paid"], 12.0 * 1.5 * 0.9), result["paid"])
	gm.current_modifier = {"id": "sunny_festival", "tip_bonus": 0.0}
	check("nobody waiting: nothing sold", not gm.deliver(build([], []))["ok"])

	# End of the day
	gm.is_day_active = true
	gm.time_elapsed = gm.day_duration - 0.01
	gm.day_part = 3
	gm._process(0.02)
	check("day ends at 23:00", gm.current_state == gm.GameState.DAY_SUMMARY and gm.current_day == 10)
	check("the next event is not in the save", saves.load_game()["today"]["event"] == "")
	gm.continue_game()
	check("next day starts fresh", gm.current_day == 10 and gm.day_part == 0 and gm.daily_served_count == 0)
	customer.free()
	print("RESULT|fails=%d" % fails)
	quit(1 if fails else 0)
