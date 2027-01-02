extends Node

const GameData = preload("res://scripts/core/game_data.gd")
const Food = preload("res://scripts/core/food.gd")
const Temper = preload("res://scripts/core/temper.gd")
const GuestBook = preload("res://scripts/core/guest_book.gd")

enum GameState {
	BOOT,
	SPLASH,
	MAIN_MENU,
	CUTSCENE,
	GAMEPLAY_ROAM,
	GAMEPLAY_COOKING,
	GAMEPLAY_MENU_OPEN,
	PAUSED,
	DAY_SUMMARY
}

signal state_changed(new_state: GameState)
signal money_changed(new_amount: float)
signal day_time_updated(current_time: float, max_time: float)
signal day_started(day_num: int, modifier: Dictionary)
signal day_ended(summary_data: Dictionary)
signal day_part_changed(part: int)
signal ticket_opened(ticket: Dictionary)
signal item_served(ticket: Dictionary, result: Dictionary) ## result: ok, paid, tip, quality, match, item, build
signal tickets_changed()
signal upgrades_changed()
signal choice_changed()
signal said(who: Node3D, text: String, seconds: float) ## a line in a speech bubble; who is null for the chef

var current_state: GameState = GameState.MAIN_MENU

var current_day: int = 1
var total_playtime_seconds: float = 0.0
var money: float = 50.0
var lifetime_earnings: float = 0.0
var total_customers_served: int = 0
var mouse_sensitivity_scale: float = 1.0

## What can be on the menu: {dishes, mains, breads, drinks, sauces, toppings}, each a list of ids from data/food.json
var menu: Dictionary = Food.starting_menu()
## What people can see on the stand right now, set by the cooking station: {mains: {id: how many}, onions: the batch is ready}
var kitchen: Dictionary = {"mains": {}, "onions": false}

# Equipment & Cosmetics (GDD 5.5)
const GRILL_PLACES := [8, 12]
var grill_capacity: int = GRILL_PLACES[0]
var grill_heat_speed: float = 1.0
var has_ergonomic_dispensers: bool = false
var active_awning_skin: String = "coral_stripe"
var active_wood_finish: String = "honey_oak"
var has_lanterns: bool = false
var owned_awnings: Array = ["coral_stripe"]
var owned_woods: Array = ["honey_oak"]

# A day is four parts of six minutes, 07:00 to 23:00. The game saves whenever a part begins.
const DAY_PARTS := ["morning", "lunch", "afternoon", "night"]
const PART_SECONDS := 360.0
const PART_HOURS := 4.0
const OPENING_HOUR := 7.0
var day_duration: float = PART_SECONDS * DAY_PARTS.size()
var time_elapsed: float = 0.0
var day_part: int = 0
var is_day_active: bool = false

# Daily Statistics
var daily_served_count: int = 0
var daily_earnings: float = 0.0

## Today's event: a row of data/events.json with its id. It lasts all day, also after loading a save.
## tip_bonus, shop_discount, toast_bonus: money; crowd: how many people are out;
## pace: how quickly they come to the counter; interest: who comes more
## or less often (a person type, a tag or a group); rain: weather; shows: decorations in events.glb
var current_modifier: Dictionary = {}
var _saved_event: String = ""

## Open orders, oldest first: {id, slot, person, title (text key), items: [{dish, bread, main, sauces, toppings, toasted} or {drink}, each with owner and done], tip, mood (of the customer, 0..1), treat (on the house)}
var tickets: Array[Dictionary] = []
var _next_ticket_id: int = 1
var is_cooking_station_active: bool = false

var temper: Node = Temper.new()
var guests: RefCounted = GuestBook.new()
## What the player can decide right now, or {}: {kind, title, options: [text], seconds, left, pick: Callable(index), ignored: Callable}
var choice: Dictionary = {}
const CHOICE_RANK := {"talk": 0, "show": 1, "temper": 2} ## the more urgent one replaces the other
var talker = null ## the customer the chef is talking with
var show_running: bool = false ## an outside shot of the chef: time, grill and customers wait

func _ready() -> void:
	randomize()
	temper.name = "Temper"
	add_child(temper)
	var loaded_data := SaveSystem.load_game()
	apply_loaded_data(loaded_data)
	_begin_event()
	# Start in MAIN_MENU over the live 3D street corner diorama
	change_state(GameState.MAIN_MENU)

func _process(delta: float) -> void:
	if current_state == GameState.GAMEPLAY_ROAM or current_state == GameState.GAMEPLAY_COOKING:
		total_playtime_seconds += delta
		if show_running:
			return
		if current_state == GameState.GAMEPLAY_COOKING:
			_wait_for_choice(delta)
		if is_day_active:
			time_elapsed += delta
			day_time_updated.emit(time_elapsed, day_duration)
			if time_elapsed >= day_duration:
				end_day()
			elif int(time_elapsed / PART_SECONDS) != day_part:
				_enter_part(int(time_elapsed / PART_SECONDS))

## Time of day in hours, e.g. 13.5 = 13:30.
func clock_hours() -> float:
	return OPENING_HOUR + time_elapsed / PART_SECONDS * PART_HOURS

func _enter_part(part: int) -> void:
	day_part = part
	SaveSystem.save_game(get_current_save_dict())
	day_part_changed.emit(part)

func change_state(new_state: GameState) -> void:
	current_state = new_state
	state_changed.emit(new_state)

# --- choices ------------------------------------------------------------------------------------
func offer(new_choice: Dictionary) -> bool:
	if not choice.is_empty():
		if CHOICE_RANK[new_choice["kind"]] <= CHOICE_RANK[choice["kind"]]:
			return false
		ignore_choice()
	choice = new_choice.merged({"left": new_choice["seconds"]})
	choice_changed.emit()
	return true

func choose(index: int) -> void:
	if choice.is_empty() or show_running or index < 0 or index >= choice["options"].size():
		return
	var chosen := choice
	choice = {}
	choice_changed.emit()
	chosen["pick"].call(index)

func ignore_choice() -> void:
	if choice.is_empty():
		return
	var missed := choice
	choice = {}
	choice_changed.emit()
	missed["ignored"].call()

## Walking away from the counter ends a chat, and is a fine way to calm down.
func leave_counter() -> void:
	if choice.get("kind", "") == "temper":
		choice = {}
		choice_changed.emit()
		temper.cool_down(0.3)
	else:
		ignore_choice()

func _wait_for_choice(delta: float) -> void:
	if not choice.is_empty():
		choice["left"] -= delta
		if choice["left"] <= 0.0:
			ignore_choice()

## Takes the buttons away without an answer: of one kind, or whatever is there.
func forget_choice(kind: String = "") -> void:
	if kind.is_empty() or choice.get("kind", "") == kind:
		choice = {}
		choice_changed.emit()

## Coins from people who enjoyed the show.
func add_tips(amount: float) -> void:
	money += amount
	lifetime_earnings += amount
	daily_earnings += amount
	money_changed.emit(money)

func start_new_game() -> void:
	var defaults := SaveSystem.get_default_data()
	apply_loaded_data(defaults)
	upgrades_changed.emit()
	money_changed.emit(money)
	start_day()

func continue_game() -> void:
	var loaded := SaveSystem.load_game()
	apply_loaded_data(loaded)
	upgrades_changed.emit()
	money_changed.emit(money)
	start_day()

func toggle_pause() -> void:
	if current_state == GameState.GAMEPLAY_ROAM:
		change_state(GameState.PAUSED)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif current_state == GameState.PAUSED:
		change_state(GameState.GAMEPLAY_ROAM)
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func start_day() -> void:
	time_elapsed = day_part * PART_SECONDS
	if day_part == 0:
		daily_served_count = 0
		daily_earnings = 0.0
		temper.new_day()
	tickets.clear()
	tickets_changed.emit()
	forget_choice()
	is_day_active = true
	_begin_event()
	change_state(GameState.GAMEPLAY_ROAM)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	day_started.emit(current_day, current_modifier)
	_enter_part(day_part)

func event(id: String) -> Dictionary:
	return GameData.table("events")[id].merged({"id": id})

## The event of a saved day goes on; a new day gets a new one.
func _begin_event() -> void:
	var events := GameData.table("events")
	current_modifier = event(_saved_event if events.has(_saved_event) else String(events.keys().pick_random()))
	_saved_event = ""

## What the street shows: the main menu is always an ordinary sunny day.
func street_event() -> Dictionary:
	return {} if current_state == GameState.MAIN_MENU else current_modifier

func end_day() -> void:
	is_day_active = false
	is_cooking_station_active = false
	forget_choice()
	AudioManager.set_sizzle_active(false)
	tickets.clear()
	tickets_changed.emit()
	change_state(GameState.DAY_SUMMARY)
	var summary := {
		"day": current_day,
		"event": current_modifier["id"],
		"customers_served": daily_served_count,
		"total_earned": daily_earnings,
		"total_money": money,
		"chats": temper.chats, "streak": temper.best_streak, "thrown": temper.thrown, "kicked": temper.kicked
	}
	current_day += 1
	day_part = 0
	daily_served_count = 0
	daily_earnings = 0.0
	SaveSystem.save_game(get_current_save_dict())
	day_ended.emit(summary)

func open_ticket(person: Object, slot: int, items: Array, tip_multiplier: float, title: String = "") -> Dictionary:
	for item: Dictionary in items:
		item["done"] = false
	var ticket := {"id": _next_ticket_id, "slot": slot, "person": person, "items": items, "tip": tip_multiplier, "title": title, "mood": 0.5, "treat": false}
	_next_ticket_id += 1
	tickets.append(ticket)
	ticket_opened.emit(ticket)
	tickets_changed.emit()
	return ticket

## The customer is gone, by foot or by air.
func cancel_ticket(ticket: Dictionary) -> void:
	tickets.erase(ticket)
	tickets_changed.emit()

## The open order something suits best (the oldest one wins a tie): {ticket, item, score}, or {} if nobody wants it.
func best_match(build: Dictionary) -> Dictionary:
	var best := {}
	for ticket in tickets:
		for item: Dictionary in ticket["items"]:
			if item["done"]:
				continue
			var score := Food.score(item, build)
			if score >= Food.FITS and (best.is_empty() or score > float(best["score"]) + 0.001):
				best = {"ticket": ticket, "item": item, "score": score}
	return best

## How many of a main people are waiting for.
func wanted(kind: String, id: String) -> int:
	var key: String = {"mains": "main", "breads": "bread"}[kind]
	return tickets.reduce(func(sum: int, t: Dictionary) -> int: return sum + t["items"].filter(func(i: Dictionary) -> bool: return not i["done"] and i.get(key, "") == id).size(), 0)

## Hands a dish or a drink over the counter.
func deliver(build: Dictionary) -> Dictionary:
	var target := best_match(build)
	if target.is_empty():
		return {"ok": false}
	var ticket: Dictionary = target["ticket"]
	target["item"]["done"] = true
	
	var base_price := Food.price(target["item"], build)
	if build.get("toasted", false) and target["item"].get("dish", "") == "hot_dog":
		base_price += float(current_modifier.get("toast_bonus", 0.0))
	if has_ergonomic_dispensers and not build.has("drink"):
		base_price += 1.0 * float(build["sauces"].size())
	
	# Doneness quality multiplier (GDD 5.3). What needs no cooking is simply good.
	var quality := "well_done"
	if Food.main(build.get("main", "")).has("seconds"):
		quality = Food.quality(float(build.get("doneness", 0.0)))
	var multiplier: float = {"golden": 1.5, "well_done": 1.0, "underdone": 0.8, "overdone": 0.7}[quality]
	if quality == "golden":
		AudioManager.play_golden_chime()
	
	var tip_bonus: float = base_price * float(current_modifier.get("tip_bonus", 0.0))
	var paid: float = base_price * multiplier * float(ticket["tip"]) * float(target["score"]) * temper.tip_factor(float(ticket["mood"])) + tip_bonus
	if ticket["treat"]: # on the house
		paid = 0.0
	money += paid
	lifetime_earnings += paid
	daily_earnings += paid
	daily_served_count += 1
	total_customers_served += 1
	
	if ticket["items"].all(func(i: Dictionary) -> bool: return i["done"]):
		tickets.erase(ticket)
	AudioManager.play_coin_register()
	money_changed.emit(money)
	var result := {"ok": true, "paid": paid, "tip": maxf(0.0, paid - base_price), "quality": quality, "match": target["score"], "item": target["item"], "build": build, "treat": ticket["treat"]}
	temper.served(result)
	item_served.emit(ticket, result)
	tickets_changed.emit()
	return result

# --- shop ---------------------------------------------------------------------------------------
## The next things to learn, cheapest first.
func offers(kind: String, count: int) -> Array:
	var food := Food.table(kind)
	var left := food.keys().filter(func(id: String) -> bool: return food[id].has("cost") and not menu[kind].has(id))
	left.sort_custom(func(a: String, b: String) -> bool: return float(food[a]["cost"]) < float(food[b]["cost"]))
	return left.slice(0, count)

func buy_food(kind: String, id: String) -> bool:
	var cost := get_discounted_cost(float(Food.table(kind)[id].get("cost", 0.0)))
	if menu[kind].has(id) or money < cost:
		return false
	Food.learn(menu, kind, id)
	_pay(cost)
	return true

func _pay(cost: float) -> void:
	money -= cost
	AudioManager.play_coin_register()
	money_changed.emit(money)
	upgrades_changed.emit()
	SaveSystem.save_game(get_current_save_dict())

func get_discounted_cost(base_cost: float) -> float:
	var discount: float = float(current_modifier.get("shop_discount", 0.0))
	return round(base_cost * (1.0 - discount))

func buy_upgrade(upgrade_id: String, base_cost: float) -> bool:
	var cost := get_discounted_cost(base_cost)
	# Allow free switching if cosmetic is already owned
	if upgrade_id == "awning_mint" and owned_awnings.has("mint_pastel"):
		active_awning_skin = "mint_pastel" if active_awning_skin != "mint_pastel" else "coral_stripe"
		AudioManager.play_ui_click()
		upgrades_changed.emit()
		SaveSystem.save_game(get_current_save_dict())
		return true
	if upgrade_id == "wood_walnut" and owned_woods.has("dark_walnut"):
		active_wood_finish = "dark_walnut" if active_wood_finish != "dark_walnut" else "honey_oak"
		AudioManager.play_ui_click()
		upgrades_changed.emit()
		SaveSystem.save_game(get_current_save_dict())
		return true
		
	if money < cost:
		return false
	match upgrade_id:
		"dual_griddle":
			if grill_capacity >= GRILL_PLACES[1]: return false
			grill_capacity = GRILL_PLACES[1]
		"heat_plate":
			if grill_heat_speed >= 1.3: return false
			grill_heat_speed = 1.3
		"ergo_dispensers":
			if has_ergonomic_dispensers: return false
			has_ergonomic_dispensers = true
		"lanterns":
			if has_lanterns: return false
			has_lanterns = true
		"awning_mint":
			if not owned_awnings.has("mint_pastel"):
				owned_awnings.append("mint_pastel")
			active_awning_skin = "mint_pastel"
		"wood_walnut":
			if not owned_woods.has("dark_walnut"):
				owned_woods.append("dark_walnut")
			active_wood_finish = "dark_walnut"
		_:
			return false
	_pay(cost)
	return true

func get_current_save_dict() -> Dictionary:
	return {
		"save_version": SaveSystem.VERSION,
		"meta": {
			"day_number": current_day,
			"total_playtime_seconds": snappedf(total_playtime_seconds, 0.1)
		},
		"today": {"part": day_part, "served": daily_served_count, "earned": snappedf(daily_earnings, 0.01),
			"event": current_modifier["id"] if is_day_active else ""}, # tomorrow's is still a surprise
		"chef": temper.to_save(),
		"guests": guests.to_save(),
		"economy": {
			"wallet_balance": snappedf(money, 0.01),
			"lifetime_earnings": snappedf(lifetime_earnings, 0.01),
			"total_customers_served": total_customers_served
		},
		"menu": menu,
		"upgrades": {
			"grill_capacity": grill_capacity,
			"grill_heat_speed": grill_heat_speed,
			"has_ergonomic_dispensers": has_ergonomic_dispensers,
			"active_awning_skin": active_awning_skin,
			"active_wood_finish": active_wood_finish,
			"has_lanterns": has_lanterns,
			"owned_awnings": owned_awnings,
			"owned_woods": owned_woods
		}
	}

func apply_loaded_data(data: Dictionary) -> void:
	var today: Dictionary = data.get("today", {})
	day_part = clampi(int(today.get("part", 0)), 0, DAY_PARTS.size() - 1)
	daily_served_count = int(today.get("served", 0))
	daily_earnings = float(today.get("earned", 0.0))
	_saved_event = String(today.get("event", ""))
	temper.from_save(data.get("chef", {}))
	guests.from_save(data.get("guests", {}))
	if data.has("meta"):
		current_day = int(data["meta"].get("day_number", 1))
		total_playtime_seconds = float(data["meta"].get("total_playtime_seconds", 0.0))
	else:
		current_day = int(data.get("current_day", 1))
	
	if data.has("economy"):
		money = float(data["economy"].get("wallet_balance", 50.0))
		lifetime_earnings = float(data["economy"].get("lifetime_earnings", 0.0))
		total_customers_served = int(data["economy"].get("total_customers_served", 0))
	else:
		money = float(data.get("money", 50.0))
	
	menu = Food.starting_menu() # things that became free since the save are there, too
	for kind: String in data.get("menu", {}):
		for id: String in data["menu"][kind]:
			if Food.table(kind).has(id):
				Food.learn(menu, kind, id)
	
	if data.has("upgrades"):
		var up: Dictionary = data["upgrades"]
		grill_capacity = maxi(GRILL_PLACES[0], int(up.get("grill_capacity", 0)))
		grill_heat_speed = float(up.get("grill_heat_speed", 1.0))
		has_ergonomic_dispensers = bool(up.get("has_ergonomic_dispensers", false))
		active_awning_skin = String(up.get("active_awning_skin", "coral_stripe"))
		active_wood_finish = String(up.get("active_wood_finish", "honey_oak"))
		has_lanterns = bool(up.get("has_lanterns", false))
		owned_awnings = Array(up.get("owned_awnings", ["coral_stripe"]))
		owned_woods = Array(up.get("owned_woods", ["honey_oak"]))
