extends Node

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
signal order_created(order: Dictionary)
signal order_served(is_correct: bool, tip: float, quality_label: String)
signal upgrades_changed()

var current_state: GameState = GameState.MAIN_MENU

var current_day: int = 1
var total_playtime_seconds: float = 0.0
var money: float = 50.0
var lifetime_earnings: float = 0.0
var total_customers_served: int = 0
var mouse_sensitivity_scale: float = 1.0

# Unlocked Ingredients (GDD 5.2)
var unlocked_sauces: Array = ["mustard", "ketchup"]
var unlocked_garnishes: Array = ["pickles"]
var unlocked_buns: Array = ["classic"]
var unlocked_proteins: Array = ["beef_frank"]

# Equipment & Cosmetics (GDD 5.5)
var grill_capacity: int = 3
var grill_heat_speed: float = 1.0
var has_ergonomic_dispensers: bool = false
var active_awning_skin: String = "coral_stripe"
var active_wood_finish: String = "honey_oak"
var has_lanterns: bool = false
var owned_awnings: Array = ["coral_stripe"]
var owned_woods: Array = ["honey_oak"]

# Zero-stress Day Loop: 120 seconds of relaxed service
var day_duration: float = 120.0
var time_elapsed: float = 0.0
var is_day_active: bool = false

# Daily Statistics
var daily_served_count: int = 0
var daily_earnings: float = 0.0

var current_modifier: Dictionary = {
	"id": "sunny_festival",
	"title": "☀️ Güneşli Festival (+%20 Bahşiş)",
	"tip_bonus": 0.20,
	"bun_bonus": 0.0,
	"shop_discount": 0.0
}

var current_customer_order: Dictionary = {}
var is_cooking_station_active: bool = false

func _ready() -> void:
	randomize()
	var loaded_data := SaveSystem.load_game()
	apply_loaded_data(loaded_data)
	_roll_daily_modifier()
	# Start in MAIN_MENU over the live 3D street corner diorama
	change_state(GameState.MAIN_MENU)

func _process(delta: float) -> void:
	if current_state == GameState.GAMEPLAY_ROAM or current_state == GameState.GAMEPLAY_COOKING:
		total_playtime_seconds += delta
		if is_day_active:
			time_elapsed += delta
			day_time_updated.emit(time_elapsed, day_duration)
			if time_elapsed >= day_duration:
				end_day()

func change_state(new_state: GameState) -> void:
	current_state = new_state
	state_changed.emit(new_state)

func start_new_game() -> void:
	var defaults := SaveSystem.get_default_data()
	apply_loaded_data(defaults)
	SaveSystem.save_game(get_current_save_dict())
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
	time_elapsed = 0.0
	daily_served_count = 0
	daily_earnings = 0.0
	is_day_active = true
	_roll_daily_modifier()
	change_state(GameState.GAMEPLAY_ROAM)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	day_started.emit(current_day, current_modifier)
	print("[GameManager] Gün %d Başladı! Etkinlik: %s" % [current_day, current_modifier["title"]])

func _roll_daily_modifier() -> void:
	var modifiers := [
		{
			"id": "sunny_festival",
			"title": "☀️ Güneşli Sokak Festivali (+%20 Bahşiş)",
			"tip_bonus": 0.20,
			"bun_bonus": 0.0,
			"shop_discount": 0.0
		},
		{
			"id": "cozy_rain",
			"title": "🌧️ Huzurlu Yağmur (+$3 Sıcak Ekmek Bonusu)",
			"tip_bonus": 0.15,
			"bun_bonus": 3.0,
			"shop_discount": 0.0
		},
		{
			"id": "wholesale_discount",
			"title": "🏷️ Toptancı Pazarı (%25 Geliştirme İndirimi)",
			"tip_bonus": 0.05,
			"bun_bonus": 0.0,
			"shop_discount": 0.25
		}
	]
	current_modifier = modifiers[randi() % modifiers.size()]

func end_day() -> void:
	is_day_active = false
	is_cooking_station_active = false
	AudioManager.set_sizzle_active(false)
	change_state(GameState.DAY_SUMMARY)
	var summary := {
		"day": current_day,
		"event": current_modifier["title"],
		"customers_served": daily_served_count,
		"total_earned": daily_earnings,
		"total_money": money
	}
	current_day += 1
	SaveSystem.save_game(get_current_save_dict())
	day_ended.emit(summary)

func register_order(order: Dictionary) -> void:
	current_customer_order = order
	order_created.emit(order)

func deliver_sandwich(assembled: Dictionary) -> void:
	if current_customer_order.is_empty():
		return
	
	var sausage_doneness: float = assembled.get("sausage_doneness", 0.0)
	var has_bun: bool = assembled.get("has_bun", false)
	var bun_type: String = assembled.get("bun_type", "classic")
	var protein_type: String = assembled.get("protein_type", "beef_frank")
	var sauces: Array = assembled.get("sauces", [])
	var garnishes: Array = assembled.get("garnishes", [])
	
	# Reject if raw (< 0.50) or missing bun
	if not has_bun or sausage_doneness < 0.50:
		order_served.emit(false, 0.0, "Çiğ / Eksik!")
		current_customer_order = {}
		return
	
	var base_price: float = 12.0 + float(current_modifier.get("bun_bonus", 0.0))
	if bun_type == "sesame":
		base_price += 2.0
	if protein_type == "smoked_artisan":
		base_price += 3.0
	if not garnishes.is_empty():
		base_price += 1.5 * float(garnishes.size())
	if has_ergonomic_dispensers and not sauces.is_empty():
		base_price += 1.0 * float(sauces.size())
	
	# Doneness Quality Multiplier (GDD 5.3)
	var q_doneness: float = 1.0
	var quality_label: String = "İyi Pişmiş"
	if sausage_doneness >= 0.85 and sausage_doneness <= 1.15:
		q_doneness = 1.5
		quality_label = "✨ Altın Karamelize (Mükemmel!)"
		AudioManager.play_golden_chime()
	elif sausage_doneness < 0.85:
		q_doneness = 0.8
		quality_label = "Az Pişmiş"
	elif sausage_doneness <= 1.80:
		q_doneness = 1.0
		quality_label = "İyi Pişmiş"
	else:
		q_doneness = 0.7
		quality_label = "Fazla Pişmiş"
	
	# Recipe match check
	var req_sauces: Array = current_customer_order.get("sauces", ["mustard"])
	var req_garnishes: Array = current_customer_order.get("garnishes", [])
	var recipe_match_bonus: float = 1.0
	for s in req_sauces:
		if not sauces.has(s):
			recipe_match_bonus -= 0.15
	for g in req_garnishes:
		if not garnishes.has(g):
			recipe_match_bonus -= 0.10
	recipe_match_bonus = clampf(recipe_match_bonus, 0.65, 1.15)
	
	var archetype_mult: float = float(current_customer_order.get("archetype_multiplier", 1.0))
	var mod_bonus: float = base_price * float(current_modifier.get("tip_bonus", 0.0))
	var final_payout: float = (base_price * q_doneness * archetype_mult * recipe_match_bonus) + mod_bonus
	var tip: float = maxf(0.0, final_payout - base_price)
	
	money += final_payout
	lifetime_earnings += final_payout
	daily_earnings += final_payout
	daily_served_count += 1
	total_customers_served += 1
	
	AudioManager.play_coin_register()
	money_changed.emit(money)
	order_served.emit(true, tip, quality_label)
	current_customer_order = {}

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
			if grill_capacity >= 4: return false
			grill_capacity = 4
		"heat_plate":
			if grill_heat_speed >= 1.3: return false
			grill_heat_speed = 1.3
		"ergo_dispensers":
			if has_ergonomic_dispensers: return false
			has_ergonomic_dispensers = true
		"gourmet_ingredients":
			if unlocked_sauces.has("mayo"): return false
			for s in ["mayo", "bbq"]:
				if not unlocked_sauces.has(s): unlocked_sauces.append(s)
			for g in ["caramelized_onion", "crispy_shallots"]:
				if not unlocked_garnishes.has(g): unlocked_garnishes.append(g)
			if not unlocked_buns.has("sesame"): unlocked_buns.append("sesame")
			if not unlocked_proteins.has("smoked_artisan"): unlocked_proteins.append("smoked_artisan")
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
	money -= cost
	AudioManager.play_coin_register()
	money_changed.emit(money)
	upgrades_changed.emit()
	SaveSystem.save_game(get_current_save_dict())
	return true

func get_current_save_dict() -> Dictionary:
	return {
		"save_version": "1.0.0",
		"meta": {
			"day_number": current_day,
			"total_playtime_seconds": snappedf(total_playtime_seconds, 0.1)
		},
		"economy": {
			"wallet_balance": snappedf(money, 0.01),
			"lifetime_earnings": snappedf(lifetime_earnings, 0.01),
			"total_customers_served": total_customers_served
		},
		"unlocked_ingredients": {
			"sauces": unlocked_sauces,
			"garnishes": unlocked_garnishes,
			"buns": unlocked_buns,
			"proteins": unlocked_proteins
		},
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
	
	if data.has("unlocked_ingredients"):
		var ui: Dictionary = data["unlocked_ingredients"]
		unlocked_sauces = Array(ui.get("sauces", ["mustard", "ketchup"]))
		unlocked_garnishes = Array(ui.get("garnishes", ["pickles"]))
		unlocked_buns = Array(ui.get("buns", ["classic"]))
		unlocked_proteins = Array(ui.get("proteins", ["beef_frank"]))
	
	if data.has("upgrades"):
		var up: Dictionary = data["upgrades"]
		grill_capacity = maxi(3, int(up.get("grill_capacity", 3)))
		grill_heat_speed = float(up.get("grill_heat_speed", 1.0))
		has_ergonomic_dispensers = bool(up.get("has_ergonomic_dispensers", false))
		active_awning_skin = String(up.get("active_awning_skin", "coral_stripe"))
		active_wood_finish = String(up.get("active_wood_finish", "honey_oak"))
		has_lanterns = bool(up.get("has_lanterns", false))
		owned_awnings = Array(up.get("owned_awnings", ["coral_stripe"]))
		owned_woods = Array(up.get("owned_woods", ["honey_oak"]))
