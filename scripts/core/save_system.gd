extends Node

const SAVE_PATH: String = "user://street_chef_save.json"

func has_save_file() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func save_game(data: Dictionary) -> bool:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if not file:
		printerr("[SaveSystem] Kayıt dosyası açılamadı: ", FileAccess.get_open_error())
		return false
	var json_str := JSON.stringify(data, "\t")
	file.store_string(json_str)
	file.close()
	print("[SaveSystem] İlerleme JSON şemasına uygun kaydedildi.")
	return true

func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return get_default_data()
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return get_default_data()
	var json_str := file.get_as_text()
	file.close()
	var json := JSON.new()
	var error := json.parse(json_str)
	if error != OK or typeof(json.data) != TYPE_DICTIONARY:
		printerr("[SaveSystem] JSON Okuma Hatası. Varsayılan profile dönülüyor.")
		return get_default_data()
	return json.data

func get_default_data() -> Dictionary:
	return {
		"save_version": "1.0.0",
		"meta": {
			"day_number": 1,
			"total_playtime_seconds": 0.0
		},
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
