extends Node

const SAVE_PATH: String = "user://street_chef_save.json"
const VERSION := "2.0.0"

func has_save_file() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func save_game(data: Dictionary) -> bool:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if not file:
		printerr("[SaveSystem] Cannot open the save file: ", FileAccess.get_open_error())
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true

func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return get_default_data()
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return get_default_data()
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		printerr("[SaveSystem] Unreadable save file, using a fresh profile.")
		return get_default_data()
	return upgrade(json.data)

## Brings saves from older versions up to date without losing progress.
func upgrade(data: Dictionary) -> Dictionary:
	if String(data.get("save_version", "1.0.0")).begins_with("1."):
		if not data.has("today"): # 1.x had no parts of the day: resume at the start of the saved day
			data["today"] = {"part": 0, "served": 0, "earned": 0.0}
		data["save_version"] = VERSION
	return data

func get_default_data() -> Dictionary:
	return {
		"save_version": VERSION,
		"meta": {
			"day_number": 1,
			"total_playtime_seconds": 0.0
		},
		"today": {"part": 0, "served": 0, "earned": 0.0},
		"economy": {
			"wallet_balance": 50.0,
			"lifetime_earnings": 0.0,
			"total_customers_served": 0
		},
		"unlocked_ingredients": {
			"sauces": ["mustard", "ketchup"],
			"garnishes": ["pickles"],
			"buns": ["classic"],
			"proteins": ["beef_frank"]
		},
		"upgrades": {
			"grill_capacity": 3,
			"grill_heat_speed": 1.0,
			"has_ergonomic_dispensers": false,
			"active_awning_skin": "coral_stripe",
			"active_wood_finish": "honey_oak",
			"has_lanterns": false,
			"owned_awnings": ["coral_stripe"],
			"owned_woods": ["honey_oak"]
		}
	}
