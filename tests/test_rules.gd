extends SceneTree
## Saves (old and new), the parts of the day, and how hot dogs are matched to orders.

var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(what: String, ok: bool, extra: Variant = "") -> void:
	if not ok:
		fails += 1
	print("TEST|%s|%s %s" % ["ok  " if ok else "FAIL", what, extra])

func build(sauces: Array, garnishes: Array, bun := "classic", doneness := 1.0) -> Dictionary:
	return {"bun_type": bun, "protein_type": "beef_frank", "sausage_doneness": doneness, "sauces": sauces, "garnishes": garnishes}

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
	check("old save keeps its progress", gm.current_day == 9 and gm.money == 321.5 and gm.total_customers_served == 44 and gm.grill_capacity == 4 and gm.has_lanterns and gm.unlocked_sauces.size() == 4 and gm.active_awning_skin == "mint_pastel")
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
	var a: Dictionary = gm.open_ticket(customer, 0, [{"bun": "classic", "sauces": ["mustard"], "garnishes": []}], 1.0)
	var b: Dictionary = gm.open_ticket(customer, 1, [{"bun": "classic", "sauces": ["ketchup"], "garnishes": ["pickles"]}], 1.0)
	var c: Dictionary = gm.open_ticket(customer, 2, [{"bun": "sesame", "sauces": ["mustard"], "garnishes": []}, {"bun": "classic", "sauces": ["bbq"], "garnishes": []}], 1.0)
	check("exact order wins", gm.best_match(build(["ketchup"], ["pickles"]))["ticket"] == b)
	check("bun type matters", gm.best_match(build(["mustard"], [], "sesame"))["ticket"] == c)
	check("oldest wins a tie", gm.best_match(build(["mustard"], []))["ticket"] == a)
	var result: Dictionary = gm.deliver_sandwich(build(["ketchup"], ["pickles"]))
	check("perfect hot dog pays 150%", is_equal_approx(result["paid"], 13.5 * 1.5) and result["quality"] == "golden", result)
	check("only that order closes", gm.tickets == [a, c])
	gm.deliver_sandwich(build(["bbq"], []))
	check("a group order stays open until complete", gm.tickets == [a, c])
	gm.deliver_sandwich(build(["mustard"], [], "sesame"))
	check("then closes", gm.tickets == [a])
	result = gm.deliver_sandwich(build(["ketchup"], [], "classic", 0.6))
	check("wrong and underdone still sells, for less", result["ok"] and result["paid"] < 10.0 and result["quality"] == "underdone", result)

	# Toasted buns on a rainy day
	gm.tickets.clear()
	gm.current_modifier = {"id": "cozy_rain", "toast_bonus": 3.0}
	for i in 2:
		gm.open_ticket(customer, i, [{"bun": "classic", "sauces": ["mustard"], "garnishes": [], "toasted": true}], 1.0)
	result = gm.deliver_sandwich(build(["mustard"], []).merged({"toasted": true}))
	check("a toasted bun earns $3 more", is_equal_approx(result["paid"], 15.0 * 1.5), result["paid"])
	result = gm.deliver_sandwich(build(["mustard"], []))
	check("an untoasted one still sells", result["ok"] and is_equal_approx(result["paid"], 12.0 * 1.5 * 0.9), result["paid"])
	gm.current_modifier = {"id": "sunny_festival", "tip_bonus": 0.0}
	check("nobody waiting: nothing sold", not gm.deliver_sandwich(build([], []))["ok"])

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
