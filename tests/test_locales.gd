extends SceneTree
## Every language has every text, with the same placeholders, and it all fits on screen.

const TEXT_SOURCES := ["res://scripts", "res://scenes"]
var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(what: String, problems: Array) -> void:
	if not problems.is_empty():
		fails += 1
	print("TEST|%s|%s %s" % ["ok  " if problems.is_empty() else "FAIL", what, "" if problems.is_empty() else str(problems)])

func placeholders(text: String) -> Array:
	var found := []
	for m in RegEx.create_from_string("\\{[a-z_]+\\}").search_all(text):
		found.append(m.get_string())
	found.sort()
	return found

func files(dir: String) -> Array:
	var found := []
	for entry in DirAccess.get_files_at(dir):
		if entry.get_extension() in ["gd", "tscn"]:
			found.append("%s/%s" % [dir, entry])
	for sub in DirAccess.get_directories_at(dir):
		found.append_array(files("%s/%s" % [dir, sub]))
	return found

func run() -> void:
	var loc = root.get_node("Loc")
	var english: Dictionary = loc.texts("en")
	for code: String in loc.languages:
		var texts: Dictionary = loc.texts(code)
		check(code + ": no missing texts", english.keys().filter(func(k: String) -> bool: return not texts.has(k)))
		check(code + ": no unknown texts", texts.keys().filter(func(k: String) -> bool: return not english.has(k)))
		check(code + ": same placeholders", texts.keys().filter(func(k: String) -> bool: return placeholders(texts[k]) != placeholders(english.get(k, ""))))

	var unknown := []
	var hard_coded := []
	var groups := {}
	for key: String in english:
		groups[key.get_slice(".", 0)] = true
	for path: String in TEXT_SOURCES.reduce(func(all: Array, dir: String) -> Array: return all + files(dir), []):
		var source := FileAccess.get_file_as_string(path)
		for m in RegEx.create_from_string("\"([a-z]+)(\\.[a-z_]+)+\"").search_all(source):
			var key := m.get_string().trim_prefix("\"").trim_suffix("\"")
			if groups.has(m.get_string(1)) and not english.has(key) and not english.has(key + ".1"):
				unknown.append("%s in %s" % [key, path])
		for m in RegEx.create_from_string("\"[^\"\\n]*[çğışöüÇĞİŞÖÜ][^\"\\n]*\"").search_all(source):
			hard_coded.append("%s in %s" % [m.get_string(), path])
	check("texts used in the game exist", unknown)
	check("no text written into code or scenes", hard_coded)
	var people: Dictionary = (load("res://scripts/core/game_data.gd")).table("people")
	check("everyone has a name", people.keys().filter(func(id: String) -> bool: return not english.has("person." + id)))

	await check_fit(loc)
	print("RESULT|fails=%d" % fails)
	quit(1 if fails else 0)

func check_fit(loc: Node) -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	var gm = root.get_node("GameManager")
	var hud = current_scene.get_node("HUD")
	gm.start_new_game()
	await process_frame
	var events: Array = (load("res://scripts/core/game_data.gd")).table("events").keys()
	var busy := Node3D.new()
	busy.set_script(load("res://scripts/ai/person.gd"))
	for code: String in loc.languages:
		loc.set_language(code)
		var too_big := []
		for panel_name in ["MainMenuPanel", "PauseMenuPanel", "OptionsPanel", "DaySummaryPanel"]:
			var panel: Control = hud.get_node(panel_name)
			panel.visible = true
			for event: String in events:
				for owned in [false, true]:
					set_upgrades(gm, owned)
					hud._on_day_ended({"day": 365, "event": event, "customers_served": 240, "total_earned": 12345.67, "total_money": 123456.78, "chats": 120, "streak": 120, "thrown": 24, "kicked": 24})
					await process_frame
					var inside := panel.get_global_rect()
					for child: Control in panel.find_children("*", "Control", true, false):
						if child.is_visible_in_tree() and not inside.grow(-6).encloses(child.get_global_rect()):
							too_big.append("%s/%s" % [panel_name, child.name])
			panel.visible = false
		hud.top_bar.visible = true
		for event: String in events:
			for part in 4:
				gm.day_part = part
				hud._on_money_changed(123456.78)
				hud._on_day_started(365, gm.event(event))
				hud._on_time_updated(0.0, 0.0)
				await process_frame
				var end := 0.0
				for pill: Control in hud.top_bar.get_children():
					if pill.get_global_rect().position.x < end or pill.get_global_rect().end.x > 1280.0:
						too_big.append("TopBar/%s (%s)" % [pill.name, event])
					end = pill.get_global_rect().end.x
		gm.day_part = 0
		# Three customers who want everything
		gm.change_state(gm.GameState.GAMEPLAY_COOKING)
		gm.tickets.clear()
		var longest := ""
		for key: String in loc.texts(code):
			if key.get_slice(".", 0) in ["person", "group"] and tr(key).length() > tr(longest).length():
				longest = key
		for wishes: Array in [
			[
				{"bun": "sesame", "sauces": ["mustard", "ketchup", "mayo", "bbq"], "garnishes": ["pickles", "caramelized_onion"], "toasted": true, "done": false},
				{"bun": "classic", "sauces": ["mustard", "ketchup"], "garnishes": ["caramelized_onion"], "done": false},
				{"bun": "sesame", "sauces": ["ketchup"], "garnishes": ["pickles"], "done": false},
				{"bun": "classic", "sauces": ["ketchup", "mayo"], "garnishes": ["pickles"], "done": false}],
			[
				{"bun": "sesame", "sauces": ["mustard", "ketchup"], "garnishes": [], "done": false},
				{"bun": "sesame", "sauces": ["mustard", "ketchup", "mayo"], "garnishes": [], "done": false},
				{"bun": "classic", "sauces": ["mustard"], "garnishes": [], "done": false},
				{"bun": "classic", "sauces": ["ketchup"], "garnishes": [], "done": false}],
			[
				{"bun": "classic", "sauces": ["mustard"], "garnishes": [], "done": false},
				{"bun": "classic", "sauces": ["ketchup"], "garnishes": [], "done": false},
				{"bun": "classic", "sauces": ["mayo"], "garnishes": [], "done": false}],
			[
				{"bun": "sesame", "sauces": ["mustard", "ketchup"], "garnishes": [], "toasted": true, "done": false},
				{"bun": "classic", "sauces": ["mustard", "ketchup"], "garnishes": ["pickles"], "toasted": true, "done": false},
				{"bun": "classic", "sauces": ["ketchup"], "garnishes": [], "toasted": true, "done": false}]]:
			gm.tickets.clear()
			for slot in 3:
				gm.open_ticket(busy, slot, wishes, 1.0, longest)
			await process_frame
			await process_frame
			hud.ticket_list.reset_size()
			await process_frame
			if hud.ticket_list.get_global_rect().end.y > 430.0 or hud.ticket_list.size.x > 281.0:
				too_big.append("Tickets %s" % hud.ticket_list.get_global_rect())
		for key: String in loc.texts(code):
			if key.begins_with("feedback.") or key.begins_with("hover."):
				var label: Label = hud.feedback_label if key.begins_with("feedback.") else hud.hover_label
				label.text = tr(key).format({"number": 3, "count": 4, "percent": 180})
				if label.get_minimum_size().x > 760.0:
					too_big.append("%s %.0f wide" % [key, label.get_minimum_size().x])
		gm.temper.streak = 24
		gm.temper.mood = 1.0
		gm.temper.changed.emit()
		for mood: String in ["radiant", "cheerful", "calm", "grumpy", "furious"]:
			var heading: Label = hud.chef_heading
			heading.text = tr("mood." + mood) + "  ·  " + tr("hud.streak").format({"count": 24})
			if heading.get_minimum_size().x > 252.0:
				too_big.append("mood %s %.0f wide" % [mood, heading.get_minimum_size().x])
		await check_chat(loc, code, gm, hud.chat, too_big)
		check(code + ": everything fits", too_big)
		gm.tickets.clear()
	busy.free()

## Every conversation in its bubbles and buttons.
func check_chat(loc: Node, code: String, gm: Node, chat: Control, too_big: Array) -> void:
	var texts: Dictionary = loc.texts(code)
	var topics: Dictionary = (load("res://scripts/core/game_data.gd")).table("talks")
	var longest := "person.student"
	for key: String in texts:
		if key.get_slice(".", 0) in ["person", "group"] and texts[key].length() > texts[longest].length():
			longest = key
	var nothing := func(_i: int = 0) -> void: pass
	for id: String in topics:
		var replies: Array = topics[id].get("replies", ["kind", "joke", "gruff"])
		gm.choice = {}
		gm.offer({"kind": "talk", "title": tr("talk_title.troll").format({"name": tr(longest)}), "seconds": 9.0, "icons": replies, "options": replies.map(func(r: String) -> String: return tr("talk.%s.%s" % [id, r])), "pick": nothing, "ignored": nothing})
		await process_frame
		if chat.panel.size.x > 656.0 or chat.panel.size.y > 142.0:
			too_big.append("replies of %s %s" % [id, chat.panel.size])
	gm.choice = {}
	gm.choice_changed.emit()
	for key: String in texts:
		if key.get_slice(".", 0) in ["talk", "chef"]:
			for line: String in texts[key].split("~"): # jokes and songs come in two parts
				gm.said.emit(null, line, 9.0)
				var bubble: Control = chat.bubbles["chef"]["box"]
				bubble.visible = true
				await process_frame
				if bubble.size.x > 364.0 or bubble.size.y > 92.0:
					too_big.append("%s %s" % [key, bubble.size])
	gm.said.emit(null, "", 0.0)

func set_upgrades(gm: Node, owned: bool) -> void:
	gm.grill_capacity = 4 if owned else 3
	gm.grill_heat_speed = 1.3 if owned else 1.0
	gm.has_ergonomic_dispensers = owned
	gm.has_lanterns = owned
	gm.unlocked_sauces = ["mustard", "ketchup", "mayo", "bbq"] if owned else ["mustard", "ketchup"]
	gm.owned_awnings = ["coral_stripe", "mint_pastel"] if owned else ["coral_stripe"]
	gm.owned_woods = ["honey_oak", "dark_walnut"] if owned else ["honey_oak"]
	gm.upgrades_changed.emit()
