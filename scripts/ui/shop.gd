extends VBoxContainer
## The evening shop: the next few things to learn of every kind, and improvements for the stand.

const Food = preload("res://scripts/core/food.gd")
const FoodButton = preload("res://scripts/ui/food_button.gd")
const TILE := Vector2(96, 92)
const OFFERS := 3 ## of each kind at a time
const ROWS := [["dishes", "mains", "breads"], ["drinks", "sauces", "toppings"]]
const STAND := [["grill", "dual_griddle", 75.0], ["heat", "heat_plate", 120.0], ["ergo", "ergo_dispensers", 90.0], ["lanterns", "lanterns", 85.0], ["awning", "awning_mint", 40.0], ["wood", "wood_walnut", 60.0]]

var _shelves: Dictionary = {} ## kind -> HBoxContainer
var _stand: Dictionary = {}   ## text id -> Button

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	for kinds: Array in ROWS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		add_child(row)
		for kind: String in kinds:
			var column := VBoxContainer.new()
			column.add_theme_constant_override("separation", 2)
			column.custom_minimum_size.x = TILE.x * OFFERS + 8.0
			row.add_child(column)
			var heading := Label.new()
			heading.text = "shop." + kind
			heading.add_theme_font_size_override("font_size", 14)
			heading.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5))
			column.add_child(heading)
			var shelf := HBoxContainer.new()
			shelf.custom_minimum_size.y = TILE.y
			shelf.add_theme_constant_override("separation", 4)
			column.add_child(shelf)
			_shelves[kind] = shelf
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	add_child(grid)
	for offer: Array in STAND:
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.add_theme_font_size_override("font_size", 13)
		button.pressed.connect(func() -> void: GameManager.buy_upgrade(offer[1], offer[2]))
		grid.add_child(button)
		_stand[offer[0]] = button

func refresh() -> void:
	for kind: String in _shelves:
		var shelf: HBoxContainer = _shelves[kind]
		for old in shelf.get_children():
			shelf.remove_child(old)
			old.queue_free()
		var offers := GameManager.offers(kind, OFFERS)
		for id: String in offers:
			var cost := GameManager.get_discounted_cost(float(Food.table(kind)[id]["cost"]))
			var button := FoodButton.new(kind, id, TILE, 54.0)
			button.set_note("$%.0f" % cost, GameManager.money >= cost)
			button.pressed.connect(func() -> void: GameManager.buy_food(kind, id))
			shelf.add_child(button)
		if offers.is_empty():
			var all := Label.new()
			all.text = "shop.all"
			all.add_theme_font_size_override("font_size", 13)
			shelf.add_child(all)
	var gm := GameManager
	var owned := {"grill": gm.grill_capacity >= gm.GRILL_PLACES[1], "heat": gm.grill_heat_speed >= 1.3, "ergo": gm.has_ergonomic_dispensers, "lanterns": gm.has_lanterns,
		"awning": gm.owned_awnings.has("mint_pastel"), "wood": gm.owned_woods.has("dark_walnut")}
	var styles := {"awning": gm.active_awning_skin, "wood": gm.active_wood_finish} # owned looks stay clickable, to switch between them
	for offer: Array in STAND:
		var id: String = offer[0]
		var button: Button = _stand[id]
		var cost := gm.get_discounted_cost(offer[2])
		if owned[id]:
			button.disabled = not styles.has(id)
			button.text = tr("upgrade.%s.owned" % id).format({"active": tr("style." + styles[id]) if styles.has(id) else ""})
		else:
			button.disabled = gm.money < cost
			button.text = tr("upgrade." + id).format({"cost": "%.0f" % cost})
