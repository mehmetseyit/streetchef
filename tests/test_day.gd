extends SceneTree
## Plays one part of the day (PART=0..3, EVENT=an id of data/events.json) with a simple chef who fills orders, and watches the street.
## Run headless with --fixed-fps so six minutes pass in seconds.

var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(what: String, ok: bool, extra: Variant = "") -> void:
	if not ok:
		fails += 1
	print("TEST|%s|%s %s" % ["ok  " if ok else "FAIL", what, extra])

## Benches, stools and tables stand off the walkable ground; sitting down and getting up is fine.
func near_seat(crowd: Node3D, at: Vector3) -> bool:
	for spot in crowd.spots:
		for seat in spot["seats"]:
			if Vector2(at.x - seat[0].x, at.z - seat[0].z).length() < 1.15:
				return true
		if spot["kind"] == "table" and Vector2(at.x - spot["center"].x, at.z - spot["center"].z).length() < 1.2:
			return true
	return false

func run() -> void:
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 11)
	var part := int(OS.get_environment("PART"))
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	Engine.max_fps = 0
	var gm = root.get_node("GameManager")
	var saves = root.get_node("SaveSystem")
	var data: Dictionary = saves.get_default_data()
	data["today"]["part"] = part
	if OS.get_environment("MENU") != "start": # a stand that has learned everything
		data["upgrades"]["grill_capacity"] = 12
		data["menu"] = (load("res://scripts/core/food.gd") as GDScript).whole_menu()
	var event := OS.get_environment("EVENT")
	data["today"]["event"] = event if event else "wholesale_discount"
	saves.save_game(data)
	gm.continue_game()
	var crowd = current_scene.get_node("Crowd")
	var station = current_scene.get_node("CookingStation")
	station.interact(current_scene.get_node("Player"))
	var rain: bool = gm.current_modifier.get("rain", false)
	var umbrellas := 0
	var untoasted := 0
	await process_frame

	var people: Dictionary = (load("res://scripts/core/game_data.gd")).table("people")
	var last_position := {}
	var still_for := {}
	var longest_stuck := 0.0
	var stuck_where := ""
	var outside := {}
	var close_time := 0.0
	var person_time := 0.0
	var next_serve := 8.0
	var waits := []
	var opened := {}
	var worst_queue := 0
	var archetypes := {}
	var paid := 0.0
	var kinds := {}
	var seen := {"eating": 0, "sitting": 0, "talking": 0, "gestures": {}}
	var slowest := 0.0
	var most := 0
	var behind := {}
	var crowded := {}
	var longest_knot := 0.0
	var knot_where := ""
	var chef: Node3D = current_scene.get_node("Player")
	var chef_place := chef.global_position
	var hungry := {}
	var wanted := {}
	var ordering := {}
	var turned_away := {}
	var away := {}
	var time := 0.0
	var thinking := 0.0
	var show: Node3D = current_scene.get_node("Show")
	var last_show := ""
	var chosen := {}
	var roles := {}
	var young_roles := {}
	while time < 355.0 and gm.is_day_active:
		await process_frame
		var delta: float = root.get_process_delta_time()
		if gm.show_running: # the clock waits; most shows are cut short
			if show.running != last_show:
				last_show = show.running
				if randf() < 0.85:
					show._skip = true
			continue
		last_show = ""
		time += delta
		if not gm.choice.is_empty(): # answers after a moment, or sometimes not at all
			thinking += delta
			if thinking > 2.5:
				thinking = 0.0
				chosen[gm.choice["kind"]] = chosen.get(gm.choice["kind"], 0) + 1
				if randf() < 0.85:
					gm.choose(randi() % 3)
				else:
					gm.ignore_choice()
		for p in crowd.people:
			if p.role:
				roles[p.role] = true
				if p.is_minor():
					young_roles[p.archetype] = true
		for ticket in gm.tickets:
			if not opened.has(ticket["id"]):
				opened[ticket["id"]] = time
				untoasted += ticket["items"].filter(func(i: Dictionary) -> bool: return i.get("dish", "") == "hot_dog" and i["toasted"] != rain).size()
		next_serve -= delta
		if next_serve <= 0.0 and not gm.tickets.is_empty() and time - opened[gm.tickets[0]["id"]] > 8.0: # cooking takes a moment
			var ticket: Dictionary = gm.tickets[0]
			var item: Dictionary = ticket["items"].filter(func(i: Dictionary) -> bool: return not i["done"])[0]
			waits.append(time - opened[ticket["id"]])
			paid += gm.deliver({"drink": item["drink"]} if item.has("drink") else item.merged({"doneness": 1.0 if randf() < 0.8 else 2.0}))["paid"]
			wanted[item.get("drink", item.get("dish", ""))] = wanted.get(item.get("drink", item.get("dish", "")), 0) + 1
			next_serve = 9.0
		for party in crowd.counter:
			if party and party.state in ["order", "served"] and not party.leader().is_walking():
				ordering[party] = ordering.get(party, 0.0) + delta
				away[party] = away.get(party, 0.0) + delta if absf(wrapf(party.leader().rotation.y - PI, -PI, PI)) > 0.4 else 0.0
				if away[party] > 1.5: # a moment to turn round after a show is fine
					turned_away["%s %.1f" % [party.kind, party.leader().rotation.y]] = true
		most = maxi(most, crowd.people.size())
		worst_queue = maxi(worst_queue, crowd.queue.size())
		for i in crowd.people.size():
			var p = crowd.people[i]
			var at: Vector3 = p.position
			archetypes[p.archetype] = true
			kinds[p.party.kind] = true
			if p.is_eating():
				seen["eating"] += 1
			if p.rig.talking:
				seen["talking"] += 1
			if p.seat_height > 0.0:
				seen["sitting"] += 1
			if p.rig.has_umbrella() and p.rig.umbrella_up:
				umbrellas += 1
			if p.rig.gesture:
				seen["gestures"][p.rig.gesture] = true
			if p.party.state in ["settle", "eat"]:
				hungry[p] = hungry.get(p, 0.0) + delta
				slowest = maxf(slowest, hungry[p])
			person_time += delta
			if p.is_walking() and p.waiting <= 0.0 and last_position.has(p) and at.distance_to(last_position[p]) < p.speed * delta * 0.15:
				still_for[p] = still_for.get(p, 0.0) + delta
				if still_for[p] > longest_stuck:
					longest_stuck = still_for[p]
					stuck_where = "%s %s, %d of %d, goal %s" % [p.party.state, at.snapped(Vector3.ONE * 0.1), p.path_index, p.path.size(), p.path[-1].snapped(Vector3.ONE * 0.1)]
			else:
				still_for[p] = 0.0
			last_position[p] = at
			if not p.indoors and not near_seat(crowd, at) and crowd.on_street(at).distance_to(Vector3(at.x, 0.0, at.z)) > 0.22:
				outside["%s %.1f %.1f" % [p.party.state, at.x, at.z]] = true
			if not p.indoors and absf(at.x) < 1.7 and at.z < 1.1 and at.z > -2.6:
				behind["%s %.1f %.1f" % [p.party.state, at.x, at.z]] = true
			var close: int = crowd.people.filter(func(q: Node3D) -> bool: return not q.indoors and at.distance_to(q.position) < 0.9).size()
			crowded[p] = crowded.get(p, 0.0) + delta if close >= 7 else 0.0
			if crowded[p] > longest_knot:
				longest_knot = crowded[p]
				knot_where = "%s %s" % [p.party.state, at.snapped(Vector3.ONE * 0.1)]
			for j in range(i + 1, crowd.people.size()):
				var q = crowd.people[j]
				if not p.indoors and not q.indoors and at.distance_to(q.position) < 0.36:
					close_time += delta
	check("customers keep coming", gm.daily_served_count >= [14, 18, 16, 15][part] * (0.85 if rain else 1.0), "%d served, $%.0f, longest line %d" % [gm.daily_served_count, paid, worst_queue])
	check("customers chat with the chef", chosen.get("talk", 0) >= [1, 6, 6, 6][part], "%s, %d chats, %d thrown, %d kicked, best streak %d" % [chosen, gm.temper.chats, gm.temper.thrown, gm.temper.kicked, gm.temper.best_streak])
	check("trolls come, and watchers too", roles.has("troll") and young_roles.is_empty(), "%s, %d remembered" % [roles.keys(), gm.guests.guests.size()])
	check("they order all kinds of things", wanted.size() >= [8, 8, 8, 6][part], wanted) # at night most want a hot dog
	waits.sort()
	print("INFO|wait after ordering: middle %.0f s, longest %.0f s" % [waits[waits.size() / 2], waits[-1]])
	check("nobody gets stuck", longest_stuck < 6.0, "%.1f s, %s" % [longest_stuck, stuck_where])
	check("nobody walks through walls or props", outside.is_empty(), outside.keys().slice(0, 6))
	check("people rarely overlap", close_time / person_time < 0.008, "%.1f%% of the time" % (100.0 * close_time / person_time))
	check("nobody walks behind the counter", behind.is_empty(), behind.keys())
	check("nobody pushes the chef", chef.global_position.distance_to(chef_place) < 0.01)
	check("nobody gathers in a knot", longest_knot < 10.0, "7 or more together for %.1f s, %s" % [longest_knot, knot_where])
	check("a mix of people", archetypes.size() >= 5, archetypes.keys())
	check("the street does not fill up", most < 64, most)
	check("groups come too", kinds.size() >= 5, kinds.keys())
	check("people sit down unless it rains", (seen["sitting"] > 0) != rain)
	check("umbrellas go up only in the rain", (umbrellas > 0) == rain, "%.0f open on average" % (umbrellas / (time * 20.0)))
	check("rainy orders ask for toasted buns, others do not", untoasted == 0)
	if event == "sunny_festival":
		# Tourists per minute compared with an ordinary day, from the same weights the crowd uses
		var sums := [0.0, 0.0, 0.0]
		for id: String in people:
			var weight: float = people[id]["when"][part] * float(people[id].get("group_only", 1.0))
			sums[0] += weight
			sums[1] += weight * crowd._interest(id)
			if id == "tourist" or people[id].get("tags", []).has("tourist"):
				sums[2] += weight
		var more: float = 1.5 * gm.current_modifier["crowd"] * sums[0] / sums[1]
		check("half as many tourists again", absf(more - 1.5) < 0.1, "x%.2f, normally %.0f%% of the people" % [more, 100.0 * sums[2] / sums[0]])
	check("people eat and talk", seen["eating"] > 0 and seen["talking"] > 0 and seen["gestures"].size() >= 3, seen["gestures"].keys())
	check("customers face the chef", turned_away.is_empty(), turned_away.keys())
	check("everybody finishes their food", slowest < 75.0, "longest meal %.0f s" % slowest)
	print("RESULT|fails=%d" % fails)
	quit(1 if fails else 0)
