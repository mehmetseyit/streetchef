extends CanvasLayer

@onready var top_bar: HBoxContainer = $TopBar
@onready var money_label: Label = $TopBar/MoneyLabel
@onready var modifier_label: Label = $TopBar/ModifierLabel
@onready var time_label: Label = $TopBar/TimeLabel

@onready var station_ui: Control = $StationUI
@onready var ticket_list: VBoxContainer = $StationUI/Tickets
@onready var grill_heading: Label = $StationUI/CookingPanel/VBox/GrillHeading
@onready var feedback_label: Label = $StationUI/FeedbackLabel
@onready var hover_label: Label = $StationUI/HoverLabel

@onready var day_summary_panel: Panel = $DaySummaryPanel
@onready var main_menu_panel: Panel = $MainMenuPanel
@onready var pause_menu_panel: Panel = $PauseMenuPanel
@onready var options_panel: Panel = $OptionsPanel

const Person = preload("res://scripts/ai/person.gd")
const ChatPanel = preload("res://scripts/ui/chat_panel.gd")
const FoodPicker = preload("res://scripts/ui/food_picker.gd")
const Shop = preload("res://scripts/ui/shop.gd")
const Food = preload("res://scripts/core/food.gd")
const FoodArt = preload("res://scripts/world/food_art.gd")
const SELECTED_COLOR := Color(1.0, 0.86, 0.5)

const TICKET_LINES := 3    ## of recipes on one card
const TICKET_LETTERS := 31 ## that surely fit on one line

var ticket_cards: Array[Dictionary] = [] ## one per place at the counter: {panel, style, title, recipe}
var _last_state: Dictionary = {}
var _last_summary: Dictionary = {}

var chat: Control
var picker: PanelContainer
var shop: VBoxContainer
var board_tiles: Array[Dictionary] = [] ## {panel, style, picture}, one per place on the board
var board_label: Label ## what is in the selected dish
var chef_heading: Label
var anger_bar: ProgressBar
var anger_fill := StyleBoxFlat.new()

func _ready() -> void:
	_add_chef_meter()
	_add_board_tiles()
	shop = Shop.new()
	$DaySummaryPanel/VBox.add_child(shop)
	$DaySummaryPanel/VBox.move_child(shop, 2)
	picker = FoodPicker.new()
	station_ui.add_child(picker)
	chat = ChatPanel.new()
	chat.name = "Chat"
	add_child(chat)
	move_child(chat, station_ui.get_index() + 1)
	_apply_cozy_theme()
	GameManager.state_changed.connect(_on_state_changed)
	GameManager.money_changed.connect(_on_money_changed)
	GameManager.day_time_updated.connect(_on_time_updated)
	GameManager.day_started.connect(_on_day_started)
	GameManager.day_ended.connect(_on_day_ended)
	GameManager.upgrades_changed.connect(shop.refresh)
	
	var station := get_tree().get_first_node_in_group("CookingStation")
	if station and station.has_signal("cooking_state_updated"):
		station.connect("cooking_state_updated", _on_cooking_state_updated)
		station.connect("hover_changed", _on_hover_changed)
		picker.station = station
		station.connect("picking", picker.open)
	
	GameManager.said.connect(func(_who: Node3D, _text: String, _seconds: float) -> void: _highlight_ticket(int(_last_state.get("suits_ticket", -1))))
	GameManager.tickets_changed.connect(_refresh_tickets)
	GameManager.temper.changed.connect(_refresh_chef_meter)
	_setup_settings_panel()
	_refresh_texts()
	_on_state_changed(GameManager.current_state)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()

## Everything whose text is put together in code; plain labels and buttons translate themselves.
func _refresh_texts() -> void:
	$OptionsPanel/VBox/LanguagePicker.select(Loc.languages.keys().find(Loc.current()))
	_on_money_changed(GameManager.money)
	_on_day_started(GameManager.current_day, GameManager.current_modifier)
	_on_time_updated(GameManager.time_elapsed, GameManager.day_duration)
	_refresh_tickets()
	_refresh_chef_meter()
	if not _last_state.is_empty():
		_on_cooking_state_updated(_last_state)
	if not _last_summary.is_empty():
		_show_summary()
	shop.refresh()

func _setup_settings_panel() -> void:
	var picker: OptionButton = $OptionsPanel/VBox/LanguagePicker
	for code: String in Loc.languages:
		picker.add_item(Loc.languages[code])
		picker.set_item_metadata(-1, code)
	$OptionsPanel/VBox/MusicSlider.set_value_no_signal(Settings.values["music"])
	$OptionsPanel/VBox/SFXSlider.set_value_no_signal(Settings.values["sfx"])
	$OptionsPanel/VBox/SensSlider.set_value_no_signal(Settings.values["mouse"])
	$OptionsPanel/VBox/FullscreenCheck.set_pressed_no_signal(Settings.values["fullscreen"])
	Settings.fullscreen_changed.connect($OptionsPanel/VBox/FullscreenCheck.set_pressed_no_signal)

func _apply_cozy_theme() -> void:
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.13, 0.19, 0.22, 0.90)
	panel_sb.border_color = Color.from_string("#E08228", Color.ORANGE)
	panel_sb.set_border_width_all(3)
	panel_sb.set_corner_radius_all(14)
	panel_sb.shadow_color = Color(0, 0, 0, 0.35)
	panel_sb.shadow_size = 8
	for p in [main_menu_panel, pause_menu_panel, day_summary_panel, options_panel]:
		if p:
			p.add_theme_stylebox_override("panel", panel_sb)
	
	# Station cards: same look, thinner border, and padding so text never touches the edge
	var card_sb: StyleBoxFlat = panel_sb.duplicate()
	card_sb.set_border_width_all(2)
	card_sb.set_corner_radius_all(10)
	card_sb.shadow_size = 4
	card_sb.content_margin_left = 14
	card_sb.content_margin_right = 14
	card_sb.content_margin_top = 8
	card_sb.content_margin_bottom = 10
	$StationUI/CookingPanel.add_theme_stylebox_override("panel", card_sb)
	picker.add_theme_stylebox_override("panel", card_sb)
	for slot in 3:
		_add_ticket_card(slot, card_sb.duplicate())
	
	# Dark pills keep white text readable against the sky and pale walls
	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = Color(0.13, 0.19, 0.22, 0.85)
	pill_sb.set_corner_radius_all(10)
	pill_sb.content_margin_left = 14
	pill_sb.content_margin_right = 14
	pill_sb.content_margin_top = 5
	pill_sb.content_margin_bottom = 5
	for pill in [money_label, modifier_label, time_label, feedback_label, hover_label]:
		pill.add_theme_stylebox_override("normal", pill_sb)
	
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0, 0, 0, 0.45)
	bar_bg.set_corner_radius_all(4)
	anger_fill.set_corner_radius_all(4)
	anger_bar.add_theme_stylebox_override("background", bar_bg)
	anger_bar.add_theme_stylebox_override("fill", anger_fill)

## How the chef is doing, on top of the grill panel.
func _add_chef_meter() -> void:
	var box: VBoxContainer = $StationUI/CookingPanel/VBox
	chef_heading = Label.new()
	chef_heading.add_theme_font_size_override("font_size", 15)
	box.add_child(chef_heading)
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = "hud.anger"
	label.add_theme_font_size_override("font_size", 13)
	row.add_child(label)
	anger_bar = ProgressBar.new()
	anger_bar.show_percentage = false
	anger_bar.max_value = 1.0
	anger_bar.step = 0.0
	anger_bar.custom_minimum_size.y = 10
	anger_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	anger_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(anger_bar)
	box.move_child(chef_heading, 0)
	box.move_child(row, 1)

## The dishes on the board, as pictures, and the recipe of the selected one.
func _add_board_tiles() -> void:
	var box: VBoxContainer = $StationUI/CookingPanel/VBox
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for i in 4:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(57, 50)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(6)
		style.border_color = SELECTED_COLOR
		panel.add_theme_stylebox_override("panel", style)
		var picture := TextureRect.new()
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		panel.add_child(picture)
		row.add_child(panel)
		board_tiles.append({"panel": panel, "style": style, "picture": picture})
	board_label = Label.new()
	board_label.add_theme_font_size_override("font_size", 14)
	board_label.add_theme_constant_override("line_spacing", -2)
	board_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	board_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	box.add_child(board_label)

func _refresh_chef_meter() -> void:
	var temper: Node = GameManager.temper
	chef_heading.text = tr("mood." + temper.mood_name())
	if temper.streak >= 2:
		chef_heading.text += "  ·  " + tr("hud.streak").format({"count": temper.streak})

func _process(_delta: float) -> void:
	station_ui.visible = GameManager.current_state == GameManager.GameState.GAMEPLAY_COOKING and not GameManager.show_running
	if not station_ui.visible:
		return
	anger_bar.value = lerpf(anger_bar.value, GameManager.temper.anger, 0.15)
	anger_fill.bg_color = Color("#6FBF5B").lerp(Color("#E0503C"), smoothstep(0.2, 0.9, anger_bar.value))
	# The chat panel takes the bottom of the screen; messages move up while it is open
	var lift: float = chat.panel.size.y + 10.0 if chat.panel.visible else 0.0
	feedback_label.offset_bottom = -20.0 - lift
	feedback_label.offset_top = -58.0 - lift

func _on_state_changed(new_state: GameManager.GameState) -> void:
	main_menu_panel.visible = (new_state == GameManager.GameState.MAIN_MENU)
	pause_menu_panel.visible = (new_state == GameManager.GameState.PAUSED)
	day_summary_panel.visible = (new_state == GameManager.GameState.DAY_SUMMARY)
	top_bar.visible = (new_state != GameManager.GameState.MAIN_MENU)
	if new_state != GameManager.GameState.MAIN_MENU and new_state != GameManager.GameState.PAUSED:
		options_panel.visible = false
	$MainMenuPanel/VBox/BtnContinue.disabled = not SaveSystem.has_save_file()

func _on_money_changed(amount: float) -> void:
	money_label.text = tr("hud.money").format({"amount": "%.2f" % amount})
	if day_summary_panel.visible:
		shop.refresh()

func _on_day_started(day_num: int, modifier: Dictionary) -> void:
	modifier_label.text = tr("hud.day").format({"day": day_num, "event": tr("event." + String(modifier["id"]))})

func _on_time_updated(_current: float, _total: float) -> void:
	var minutes := int(GameManager.clock_hours() * 60.0) / 5 * 5 # the clock ticks in steps of five minutes
	time_label.text = tr("hud.clock").format({
		"part": tr("part." + GameManager.DAY_PARTS[GameManager.day_part]),
		"time": "%02d:%02d" % [minutes / 60, minutes % 60]
	})

func _on_cooking_state_updated(state: Dictionary) -> void:
	_last_state = state
	_highlight_ticket(int(state.get("suits_ticket", -1)))
	grill_heading.text = tr("grill.heading").format(state)
	_update_board(state["board"])
	if picker.visible:
		picker.refresh()
	feedback_label.text = String(state.get("feedback_msg", ""))
	feedback_label.visible = not feedback_label.text.is_empty()

func _on_hover_changed(caption: String, screen_pos: Vector2) -> void:
	hover_label.visible = not caption.is_empty()
	if caption.is_empty():
		return
	hover_label.text = caption
	hover_label.size = hover_label.get_minimum_size()
	# Centre it above the item, but never let it run off the screen
	var margin := Vector2(12, 12)
	var limit := station_ui.size - hover_label.size - margin
	hover_label.position = (screen_pos - hover_label.size * 0.5).clamp(margin, limit)

func _add_ticket_card(slot: int, style: StyleBoxFlat) -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size.x = 280.0
	style.border_color = Person.SLOT_COLORS[slot]
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	panel.add_child(box)
	var labels: Array[Label] = []
	for font_size in [16, 15]:
		var label := Label.new()
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_constant_override("line_spacing", -1)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(label)
		labels.append(label)
	labels[0].add_theme_color_override("font_color", Person.SLOT_COLORS[slot])
	ticket_list.add_child(panel)
	ticket_cards.append({"panel": panel, "style": style, "title": labels[0], "recipe": labels[1], "ticket_id": -1})

## Cards keep the left-to-right order of the customers, so 1 is always the one on the left.
func _refresh_tickets() -> void:
	for slot in ticket_cards.size():
		ticket_cards[slot]["ticket_id"] = -1
		ticket_cards[slot]["panel"].visible = false
	var all_lines := 0
	for ticket in GameManager.tickets:
		var card: Dictionary = ticket_cards[ticket["slot"]]
		card["ticket_id"] = ticket["id"]
		card["panel"].visible = true
		card["title"].text = "%d  %s  %s" % [ticket["slot"] + 1, tr(ticket["title"]), _ticket_sign(ticket)]
		var orders := {} # recipe text -> how many; what has been served disappears
		for item: Dictionary in ticket["items"]:
			if not item["done"]:
				var recipe := recipe_text(item)
				orders[recipe] = orders.get(recipe, 0) + 1
		var lines: Array[String] = []
		var written := 0
		var room := TICKET_LINES if orders.keys().reduce(func(sum: int, r: String) -> int: return sum + ceili(float(r.length()) / TICKET_LETTERS), 0) <= TICKET_LINES else TICKET_LINES - 1
		for recipe: String in orders:
			var count := "%d× " % orders[recipe] if orders[recipe] > 1 else ("• " if orders.size() > 1 else "")
			# Big groups: the next recipes first, the others appear as these are served
			room -= ceili(float(recipe.length()) / TICKET_LETTERS)
			if not lines.is_empty() and room < 0:
				lines.append(tr("ticket.more").format({"count": orders.size() - lines.size()}))
				break
			lines.append(count + recipe)
			written += ceili(float(recipe.length()) / TICKET_LETTERS)
		card["recipe"].text = "\n".join(lines)
		all_lines += written
	# When everybody is hungry the print gets smaller
	var print_size := 15 if all_lines <= 9 else 12
	for card in ticket_cards:
		card["recipe"].add_theme_font_size_override("font_size", print_size)
	if GameManager.tickets.is_empty():
		ticket_cards[0]["panel"].visible = true
		ticket_cards[0]["title"].text = tr("ticket.waiting")
		ticket_cards[0]["recipe"].text = tr("ticket.waiting_hint")

## How the customer feels about waiting, at a glance.
func _ticket_sign(ticket: Dictionary) -> String:
	if ticket["treat"]:
		return "🎁"
	if is_instance_valid(ticket["person"]) and ticket["person"].get("role") == "troll":
		return "👹"
	var mood: float = ticket["mood"]
	return "😄" if mood > 0.75 else "🙂" if mood > 0.45 else "😐" if mood > 0.25 else "😠"

## The order that suits the selected hot dog best lights up.
func _highlight_ticket(ticket_id: int) -> void:
	for card in ticket_cards:
		var suits: bool = ticket_id != -1 and card["ticket_id"] == ticket_id
		card["style"].bg_color = Color(0.20, 0.34, 0.30, 0.95) if suits else Color(0.13, 0.19, 0.22, 0.90)
		card["style"].border_width_left = 8 if suits else 2
		# The card of whoever is talking lights up in the colour of the outline around them
		var talker = GameManager.talker
		var talks: bool = is_instance_valid(talker) and card["ticket_id"] != -1 and talker.party.ticket.get("id", -2) == card["ticket_id"]
		card["style"].set_expand_margin_all(4.0 if talks else 0.0)
		if talks:
			card["style"].bg_color = card["style"].bg_color.lerp(card["style"].border_color, 0.28)
			card["style"].border_width_left = 8

func _update_board(dishes: Array) -> void:
	board_label.text = tr("board.empty")
	for i in board_tiles.size():
		var tile := board_tiles[i]
		var there := i < dishes.size()
		tile["picture"].texture = _picture_of(dishes[i]["build"]) if there else null
		var chosen: bool = there and dishes[i]["selected"]
		tile["style"].bg_color = Color(0.25, 0.34, 0.38) if there else Color(0, 0, 0, 0.25)
		tile["style"].set_border_width_all(2 if chosen else 0)
		if chosen:
			board_label.text = recipe_text(dishes[i]["build"])

func _picture_of(build: Dictionary) -> Texture2D:
	var bread := Food.bread(build["bread"])
	if build["main"] and bread.get("plate", false):
		return Food.icon("mains", build["main"])
	if bread.get("family", "") == "bun" and (build["main"].is_empty() or Food.main(build["main"]).get("family", "") == "sausage"):
		return FoodArt.picture(build)
	for id: String in Food.table("dishes"): # a toast or simit that is well on its way
		var item := Food.dish_item(id)
		if item["bread"] == build["bread"] and item["main"] == build["main"] and (build["main"] or build["toppings"] + build["sauces"]):
			return Food.icon("dishes", id)
	return Food.icon("breads", build["bread"])

## Name of an order or of something on the board, and what is on it.
func recipe_text(food: Dictionary) -> String:
	if food.has("drink"):
		return tr(Food.name_key("drinks", food["drink"]))
	var extras := Loc.list("ingredient", food["sauces"] + food["toppings"], " + ")
	var name := ""
	if food.get("dish", "hot_dog") != "hot_dog":
		return tr(Food.name_key("dishes", food["dish"])) # everybody knows what goes in, and the picture shows it
	if Food.bread(food["bread"]).get("plate", false):
		name = tr(Food.name_key("mains", food["main"]))
	else:
		var parts: Array[String] = []
		if food["bread"] != "classic" or food["main"].is_empty():
			parts.append(tr(Food.name_key("breads", food["bread"])))
		if food["main"]:
			parts.append(tr(Food.name_key("mains", food["main"])))
		name = ", ".join(parts)
	if food.get("toasted", false):
		name = tr("ticket.toasted").format({"recipe": name})
	return "%s: %s" % [name, extras] if extras else name

func _on_day_ended(summary: Dictionary) -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	day_summary_panel.visible = true
	_last_summary = summary
	_show_summary()
	shop.refresh()

func _show_summary() -> void:
	$DaySummaryPanel/VBox/Title.text = tr("summary.title").format({"day": _last_summary["day"]})
	$DaySummaryPanel/VBox/Stats.text = tr("summary.stats").format({
		"event": tr("event." + String(_last_summary["event"])),
		"served": _last_summary["customers_served"],
		"earned": "%.2f" % _last_summary["total_earned"],
		"money": "%.2f" % _last_summary["total_money"]
	})
	if _last_summary.has("chats"):
		$DaySummaryPanel/VBox/Stats.text += "\n" + tr("summary.chef").format({"chats": _last_summary["chats"], "streak": _last_summary["streak"], "thrown": _last_summary["thrown"], "kicked": _last_summary["kicked"]})

# Main Menu & Pause Callbacks
func _on_btn_new_game_pressed() -> void:
	AudioManager.play_ui_click()
	GameManager.start_new_game()

func _on_btn_continue_pressed() -> void:
	AudioManager.play_ui_click()
	GameManager.continue_game()

func _on_btn_options_pressed() -> void:
	AudioManager.play_ui_click()
	options_panel.visible = not options_panel.visible

func _on_btn_quit_pressed() -> void:
	get_tree().quit()

func _on_btn_resume_pressed() -> void:
	AudioManager.play_ui_click()
	GameManager.toggle_pause()

func _on_btn_main_menu_pressed() -> void:
	AudioManager.play_ui_click()
	SaveSystem.save_game(GameManager.get_current_save_dict())
	GameManager.is_day_active = false
	GameManager.change_state(GameManager.GameState.MAIN_MENU)

# Options Callbacks
func _on_music_slider_changed(value: float) -> void:
	Settings.change("music", value)

func _on_sfx_slider_changed(value: float) -> void:
	Settings.change("sfx", value)

func _on_sens_slider_changed(value: float) -> void:
	Settings.change("mouse", value)

func _on_fullscreen_toggled(on: bool) -> void:
	Settings.change("fullscreen", on)

func _on_language_selected(index: int) -> void:
	Settings.change("language", $OptionsPanel/VBox/LanguagePicker.get_item_metadata(index))

func _on_btn_close_options_pressed() -> void:
	AudioManager.play_ui_click()
	options_panel.visible = false

func _on_btn_next_day_pressed() -> void:
	AudioManager.play_ui_click()
	GameManager.start_day()
