extends SceneTree
## Conversations, the chef's temper, his shows, trolls and the guest book, played in the real street.

var fails := 0
var gm: Node
var crowd: Node3D
var show: Node3D
var station: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(what: String, ok: bool, extra: Variant = "") -> void:
	if not ok:
		fails += 1
	print("TEST|%s|%s %s" % ["ok  " if ok else "FAIL", what, extra])

func wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await process_frame
		t += root.get_process_delta_time()

func until(seconds: float, done: Callable) -> bool:
	var t := 0.0
	while t < seconds and not done.call():
		await process_frame
		t += root.get_process_delta_time()
	return done.call()

## Empties the street and brings one kind of customer to the counter.
func bring(id: String, role: String = "") -> Node3D:
	gm.ignore_choice()
	gm.tickets.clear()
	crowd.clear()
	crowd.next_arrival = 9999.0
	crowd.troll_clock = 9999.0
	crowd.watch_clock = 9999.0
	gm.temper.new_day()
	gm.guests.guests.clear()
	crowd.add_customer(id)
	var p: Node3D = crowd.parties[-1].leader()
	p.role = role
	await until(60.0, func() -> bool: return p.party.state == "order" and not p.is_walking())
	return p

func run() -> void:
	seed(5)
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	Engine.max_fps = 0
	gm = root.get_node("GameManager")
	gm.start_new_game()
	crowd = current_scene.get_node("Crowd")
	show = current_scene.get_node("Show")
	station = current_scene.get_node("CookingStation")
	station.interact(current_scene.get_node("Player"))
	check_topics()
	await check_talks()
	await check_temper()
	await check_shows()
	await check_guest_book()
	print("RESULT|fails=%d" % fails)
	quit(1 if fails else 0)

func check_topics() -> void:
	var data = load("res://scripts/core/game_data.gd")
	var topics: Dictionary = data.table("talks")
	var people: Dictionary = data.table("people")
	var texts: Dictionary = root.get_node("Loc").texts("en")
	var missing := []
	var strangers := []
	var rude := []
	for id: String in topics:
		var replies: Array = topics[id].get("replies", ["kind", "joke", "gruff"])
		for key: String in ["say"] + replies + replies.map(func(r: String) -> String: return r + "_re"):
			if not texts.has("talk.%s.%s" % [id, key]):
				missing.append("%s.%s" % [id, key])
		for who: String in topics[id]["who"]:
			if not who in ["adult", "senior", "teen", "role:fan", "role:troll", "group:couple"] and not people.has(who):
				strangers.append("%s: %s" % [id, who])
			var young: bool = who == "teen" or people.get(who, {}).get("age", "adult") in ["teen", "child"]
			if young == replies.has("gruff"):
				rude.append("%s: %s" % [id, who])
	check("every conversation is complete", missing.is_empty() and strangers.is_empty(), str(missing) + str(strangers))
	check("the chef is never gruff with the young ones", rude.is_empty(), rude)
	var trolls: Dictionary = crowd.TROLLS
	var fans: Dictionary = data.table("groups")["fans"]["members"]
	var young := (trolls.keys() + fans.keys()).filter(func(id: String) -> bool: return not people.has(id.get_slice(":", 0)) or people[id.get_slice(":", 0)].get("age", "adult") in ["teen", "child"])
	check("trolls and fans are adults", young.is_empty(), young)

func check_talks() -> void:
	# Everybody finds something to say
	var silent := []
	var odd := []
	for id: String in ["office_worker", "nurse", "punk_teen", "schoolkid", "grandmother", "police_officer", "student"]:
		var p := await bring(id)
		if p.party.state != "order":
			silent.append(id + " never ordered")
			continue
		if not await until(12.0, func() -> bool: return not gm.choice.is_empty()):
			silent.append(id)
			continue
		if p.is_minor() != gm.choice["icons"].has("treat"):
			odd.append(id)
		var before: float = p.mood
		gm.choose(0)
		await wait(2.0)
		if p.mood <= before:
			odd.append(id + " did not like kindness")
		var nudged: float = gm.temper.mood
		await until(6.0, func() -> bool: return crowd.talk.speaking == null)
		if p.party.chatting or nudged < 0.0:
			odd.append(id + " still chatting")
	check("everybody has something to say", silent.is_empty(), silent)
	check("and the replies suit their age and mood", odd.is_empty(), odd)
	# A treat costs nothing and makes them happy
	var kid := await bring("skater_teen")
	await until(12.0, func() -> bool: return not gm.choice.is_empty())
	gm.choose(2)
	await wait(2.0)
	var item: Dictionary = kid.party.ticket["items"][0]
	check("a treat is on the house", kid.party.ticket["treat"])
	var result: Dictionary = gm.deliver_sandwich({"bun_type": item["bun"], "protein_type": "beef_frank", "sausage_doneness": 1.0, "sauces": item["sauces"], "garnishes": item["garnishes"], "toasted": item["toasted"]})
	check("and earns no money", result["ok"] and result["paid"] == 0.0)
	# Silence does no harm
	var quiet := await bring("office_worker")
	await until(12.0, func() -> bool: return not gm.choice.is_empty())
	var calm: float = gm.temper.anger
	await until(20.0, func() -> bool: return gm.choice.is_empty())
	check("no answer is fine too", gm.choice.is_empty() and is_zero_approx(gm.temper.anger - calm) and quiet.party.state == "order")

func check_temper() -> void:
	var t: Node = gm.temper
	t.new_day()
	var good := {"match": 1.0, "quality": "golden"}
	var bad := {"match": 1.0, "quality": "overdone"}
	check("an ordinary hot dog pays the ordinary price", is_equal_approx(t.tip_factor(0.5), 1.0))
	for i in 2:
		t.served(good)
	check("good ones make a streak", t.streak == 2 and t.mood > t.USUAL_MOOD)
	check("a streak and a happy customer pay more", t.tip_factor(1.0) >= 1.15 and t.tip_factor(0.0) >= 0.84)
	t.served(good)
	check("three in a row earn a show", gm.choice.get("kind", "") == "show")
	gm.ignore_choice()
	t.served(bad)
	check("a burnt one ends the streak and annoys him", t.streak == -1 and t.anger > 0.0)

	# A troll, a full meter and nobody at the buttons
	var troll := await bring("student", "troll")
	check("trolls start early", await until(4.0, func() -> bool: return not gm.choice.is_empty()) and t.anger > 0.0, t.anger)
	t.annoy(1.0)
	check("boiling over replaces the chat", gm.choice.get("kind", "") == "temper" and gm.choice["icons"] == ["throw", "kick", "calm"])
	gm.choose(2)
	check("a deep breath cools him down", t.anger < 0.3 and not t.boiling)
	await wait(2.5)
	check("and wears the troll out", troll.role == "" and troll.party.state == "order")
	troll = await bring("student", "troll")
	t.annoy(1.0)
	t.streak = 5
	check("waiting too long: he snaps", await until(11.0, func() -> bool: return gm.show_running) and t.streak == 0)
	await until(20.0, func() -> bool: return not gm.show_running)
	check("the show ends and the troll leaves", not gm.show_running and not gm.tickets.any(func(ticket: Dictionary) -> bool: return ticket["person"] == troll), gm.tickets.size())
	# Never in front of the young ones
	await bring("punk_teen")
	t.annoy(1.0)
	check("he swallows it near teenagers", gm.choice.get("kind", "") != "temper" and not t.boiling and t.anger < 0.5)
	# Walking away
	await bring("student")
	t.annoy(1.0)
	check("without a troll only the spatula flies", gm.choice.get("icons", []) == ["fling", "shout", "calm"])
	station.exit_station()
	check("walking away calms him too", not t.boiling and gm.choice.is_empty())
	station.interact(current_scene.get_node("Player"))

func check_shows() -> void:
	for what: String in ["throw", "kick"]:
		var troll := await bring("student", "troll")
		gm.temper.annoy(1.0)
		var time: float = gm.time_elapsed
		gm.choose(0 if what == "throw" else 1)
		check(what + ": the show starts", gm.show_running and show.camera.current)
		await wait(1.0)
		check(what + ": time stands still", absf(gm.time_elapsed - time) < 0.11)
		await until(20.0, func() -> bool: return not gm.show_running)
		check(what + ": back at the grill", not gm.show_running and station.station_camera.current and station.fp_hands["root"].visible and not show.chef.get_parent().visible)
		check(what + ": they remember it", troll.guest["marks"] == ["tomato" if what == "throw" else "kicked"])
		await wait(3.0)
		check(what + ": and walk off", is_instance_valid(troll) and troll.is_walking() and absf(troll.rig.rotation.x) < 0.01 and crowd.people.count(troll) == 1, troll.position)
		check(what + ": on open ground", crowd.on_street(troll.position).distance_to(Vector3(troll.position.x, 0, troll.position.z)) < 0.25)
	await bring("student")
	for what: String in ["fling", "shout", "song", "joke", "stunt", "stunt", "stunt", "stunt"]:
		var money: float = gm.money
		show.perform(what)
		await until(25.0, func() -> bool: return not gm.show_running)
		check("%s %s" % [what, show._last_stunt if what == "stunt" else ""], not gm.show_running and show._things.is_empty() and (gm.money > money) == (what in ["song", "joke", "stunt"]))
	# Skipping jumps to the end
	var troll := await bring("student", "troll")
	gm.temper.annoy(1.0)
	gm.choose(1)
	await wait(0.3)
	show._skip = true
	var quick := await until(0.5, func() -> bool: return not gm.show_running)
	check("a click skips it", quick and troll.position.y == 0.0 and crowd.people.has(troll))

func check_guest_book() -> void:
	var p := await bring("nurse")
	gm.guests.remember(p)
	p.guest["topics"]["monday"] = "kind"
	gm.guests.mark(p, "golden")
	var look: Dictionary = p.look
	root.get_node("SaveSystem").save_game(gm.get_current_save_dict())
	gm.guests.guests.clear()
	gm.continue_game()
	station.interact(current_scene.get_node("Player"))
	check("the guest book is saved", gm.guests.guests.size() == 1 and gm.guests.guests[0]["topics"].get("monday", "") == "kind")
	check("nobody comes twice on one day", gm.guests.someone(gm.day_part, load("res://scripts/core/game_data.gd").table("people"), []).is_empty())
	gm.current_day += 1
	var known: Dictionary = gm.guests.guests[0]
	var party: RefCounted = crowd._new_party("nurse", known)
	var back: Node3D = party.leader()
	back.came_with = known["marks"]
	check("they come back with the same looks", back.look["parts"] == look["parts"] and back.look["colors"] == look["colors"] and back.guest == known)
	crowd.talk._recent.clear()
	var talks: Dictionary = load("res://scripts/core/game_data.gd").table("talks")
	check("and remember the last time", crowd.talk.fitness(talks["golden_back"], back) > 5.0 and crowd.talk.fitness(talks["burnt_back"], back) == 0.0)
	for i in 40:
		var other := Node3D.new()
		other.set_script(load("res://scripts/ai/person.gd"))
		other.archetype = "student"
		gm.guests.remember(other)
		other.free()
	check("the book stays short", gm.guests.guests.size() <= gm.guests.LIMIT)
