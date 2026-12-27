extends SceneTree
## Plays one part of the day (PART=0..3) with a simple chef who fills orders, and watches the street.
## Run headless with --fixed-fps so six minutes pass in seconds.

var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(what: String, ok: bool, extra: Variant = "") -> void:
	if not ok:
		fails += 1
	print("TEST|%s|%s %s" % ["ok  " if ok else "FAIL", what, extra])

func run() -> void:
	seed(11)
	var part := int(OS.get_environment("PART"))
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	Engine.max_fps = 0
	var gm = root.get_node("GameManager")
	var saves = root.get_node("SaveSystem")
	var data: Dictionary = saves.get_default_data()
	data["today"]["part"] = part
	saves.save_game(data)
	gm.continue_game()
	var crowd = current_scene.get_node("Crowd")
	var station = current_scene.get_node("CookingStation")
	station.interact(current_scene.get_node("Player"))
	await process_frame

	var last_position := {}
	var still_for := {}
	var longest_stuck := 0.0
	var outside := {}
	var close_time := 0.0
	var person_time := 0.0
	var next_serve := 8.0
	var waits := []
	var opened := {}
	var worst_queue := 0
	var archetypes := {}
	var paid := 0.0
	var time := 0.0
	while time < 355.0 and gm.is_day_active:
		await process_frame
		var delta: float = root.get_process_delta_time()
		time += delta
		for ticket in gm.tickets:
			if not opened.has(ticket["id"]):
				opened[ticket["id"]] = time
		next_serve -= delta
		if next_serve <= 0.0 and not gm.tickets.is_empty():
			var ticket: Dictionary = gm.tickets[0]
			var item: Dictionary = ticket["items"][0]
			waits.append(time - opened[ticket["id"]])
			paid += gm.deliver_sandwich({"bun_type": item["bun"], "protein_type": "beef_frank", "sausage_doneness": 1.0, "sauces": item["sauces"], "garnishes": item["garnishes"]})["paid"]
			next_serve = 9.0
		worst_queue = maxi(worst_queue, crowd.queue.size())
		for i in crowd.people.size():
			var p = crowd.people[i]
			var at: Vector3 = p.position
			archetypes[p.archetype] = true
			person_time += delta
			if p.is_walking() and last_position.has(p) and at.distance_to(last_position[p]) < p.speed * delta * 0.15:
				still_for[p] = still_for.get(p, 0.0) + delta
				longest_stuck = maxf(longest_stuck, still_for[p])
			else:
				still_for[p] = 0.0
			last_position[p] = at
			if not p.indoors and crowd._on_street(at).distance_to(Vector3(at.x, 0.0, at.z)) > 0.15:
				outside["%s %.1f %.1f" % [p.role, at.x, at.z]] = true
			for j in range(i + 1, crowd.people.size()):
				var q = crowd.people[j]
				if not p.indoors and not q.indoors and at.distance_to(q.position) < 0.28:
					close_time += delta
	check("customers keep coming", gm.daily_served_count >= [12, 25, 18, 20][part], "%d served, $%.0f, longest line %d" % [gm.daily_served_count, paid, worst_queue])
	waits.sort()
	print("INFO|wait after ordering: middle %.0f s, longest %.0f s" % [waits[waits.size() / 2], waits[-1]])
	check("nobody gets stuck", longest_stuck < 4.0, "%.1f s" % longest_stuck)
	check("nobody walks through walls or props", outside.is_empty(), outside.keys().slice(0, 6))
	check("people rarely overlap", close_time / person_time < 0.02, "%.1f%% of the time" % (100.0 * close_time / person_time))
	check("a mix of people", archetypes.size() >= 5, archetypes.keys())
	check("the street does not fill up", crowd.people.size() < 40, crowd.people.size())
	print("RESULT|fails=%d" % fails)
	quit(1 if fails else 0)
