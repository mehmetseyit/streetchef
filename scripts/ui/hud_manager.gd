extends CanvasLayer

@onready var top_bar: HBoxContainer = $TopBar
@onready var money_label: Label = $TopBar/MoneyLabel
@onready var modifier_label: Label = $TopBar/ModifierLabel
@onready var time_label: Label = $TopBar/TimeLabel

@onready var station_ui: Control = $StationUI
@onready var ticket_list: VBoxContainer = $StationUI/Tickets
@onready var grill_heading: Label = $StationUI/CookingPanel/VBox/GrillHeading
@onready var status_label: Label = $StationUI/CookingPanel/VBox/StatusLabel
@onready var doneness_bar: ProgressBar = $StationUI/CookingPanel/VBox/DonenessBar
@onready var bun_heading: Label = $StationUI/CookingPanel/VBox/BunHeading
@onready var bun_rows: Array[Label] = [
	$StationUI/CookingPanel/VBox/BunRow1,
	$StationUI/CookingPanel/VBox/BunRow2,
	$StationUI/CookingPanel/VBox/BunRow3
]
@onready var feedback_label: Label = $StationUI/FeedbackLabel
@onready var hover_label: Label = $StationUI/HoverLabel

@onready var day_summary_panel: Panel = $DaySummaryPanel
@onready var main_menu_panel: Panel = $MainMenuPanel
@onready var pause_menu_panel: Panel = $PauseMenuPanel
@onready var options_panel: Panel = $OptionsPanel

const Person = preload("res://scripts/ai/person.gd")
const ChatPanel = preload("res://scripts/ui/chat_panel.gd")
const SELECTED_COLOR := Color(1.0, 0.86, 0.5)

var doneness_fill := StyleBoxFlat.new()
const TICKET_LINES := 3    ## of recipes on one card
const TICKET_LETTERS := 31 ## that surely fit on one line

var ticket_cards: Array[Dictionary] = [] ## one per place at the counter: {panel, style, title, recipe}
var _last_state: Dictionary = {}
var _last_summary: Dictionary = {}

var chat: Control
var chef_heading: Label
var anger_bar: ProgressBar
var anger_fill := StyleBoxFlat.new()

func _ready() -> void:
	_add_chef_meter()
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
	GameManager.upgrades_changed.connect(_refresh_upgrade_buttons)
	
	var station := get_tree().get_first_node_in_group("CookingStation")
	if station and station.has_signal("cooking_state_updated"):
		station.connect("cooking_state_updated", _on_cooking_state_updated)
		station.connect("hover_changed", _on_hover_changed)
	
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
	_refresh_upgrade_buttons()

func _setup_settings_panel() -> void:
	var picker: OptionButton = $OptionsPanel/VBox/LanguagePicker
	for code: String in Loc.languages:
		picker.add_item(Loc.languages[code])
		picker.set_item_metadata(-1, code)
	$OptionsPanel/VBox/MusicSlider.set_value_no_signal(Settings.values["music"])
	$OptionsPanel/VBox/SFXSlider.set_value_no_signal(Settings.values["sfx"])
	$OptionsPanel/VBox/SensSlider.set_value_no_signal(Settings.values["mouse"])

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
	doneness_fill.set_corner_radius_all(4)
	doneness_bar.add_theme_stylebox_override("background", bar_bg)
	doneness_bar.add_theme_stylebox_override("fill", doneness_fill)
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
		_refresh_upgrade_buttons()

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
	_update_grill_status(state)
	_update_bun_rows(state.get("buns", []), int(state.get("max_buns", 3)))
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
	for ticket in GameManager.tickets:
		var card: Dictionary = ticket_cards[ticket["slot"]]
		card["ticket_id"] = ticket["id"]
		card["panel"].visible = true
		card["title"].text = "%d  %s  %s" % [ticket["slot"] + 1, tr(ticket["title"]), _ticket_sign(ticket)]
		var orders := {} # recipe text -> how many; what has been served disappears
		for item: Dictionary in ticket["items"]:
			if not item["done"]:
				var recipe := Loc.list("ingredient", item["sauces"] + item["garnishes"], " + ")
				if item["bun"] != "classic":
					recipe = "%s: %s" % [tr("bun." + item["bun"]), recipe]
				if item.get("toasted", false):
					recipe = tr("ticket.toasted").format({"recipe": recipe})
				orders[recipe] = orders.get(recipe, 0) + 1
		var lines: Array[String] = []
		var room := TICKET_LINES if orders.keys().reduce(func(sum: int, r: String) -> int: return sum + ceili(float(r.length()) / TICKET_LETTERS), 0) <= TICKET_LINES else TICKET_LINES - 1
		for recipe: String in orders:
			var count := "%d× " % orders[recipe] if orders[recipe] > 1 else ("• " if orders.size() > 1 else "")
			# Big groups: the next recipes first, the others appear as these are served
			room -= ceili(float(recipe.length()) / TICKET_LETTERS)
			if not lines.is_empty() and room < 0:
				lines.append(tr("ticket.more").format({"count": orders.size() - lines.size()}))
				break
			lines.append(count + recipe)
		card["recipe"].text = "\n".join(lines)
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

func _update_grill_status(state: Dictionary) -> void:
	var count: int = int(state.get("active_grill_count", 0))
	grill_heading.text = tr("grill.heading").format({"count": count, "capacity": int(state.get("grill_capacity", 3))})
	doneness_bar.visible = count > 0
	if count == 0:
		status_label.text = tr("grill.empty")
		return
	
	# The bar and the text both follow the most cooked sausage on the grill
	var prog: float = float(state.get("cooking_progress", 0.0))
	var stage := "overdone"
	var color := Color("#8A5A44")
	if prog < 0.50:
		stage = "raw"
		color = Color("#E07A7A")
	elif prog < 0.85:
		stage = "underdone"
		color = Color("#E89A3C")
	elif prog <= 1.15:
		stage = "golden"
		color = Color("#6FBF5B")
	elif prog <= 1.80:
		stage = "well_done"
		color = Color("#C98A2E")
	status_label.text = tr("doneness." + stage).format({"percent": roundi(prog * 100.0)})
	doneness_bar.value = prog * 100.0
	doneness_fill.bg_color = color

func _update_bun_rows(buns: Array, max_buns: int) -> void:
	bun_heading.text = tr("buns.heading").format({"count": buns.size(), "capacity": max_buns})
	for i in range(bun_rows.size()):
		var row := bun_rows[i]
		row.visible = i < buns.size()
		if not row.visible:
			continue
		var bun: Dictionary = buns[i]
		var parts: Array[String] = [tr("bun." + String(bun["type"]))]
		if bun["toasted"]:
			parts.append(tr("bun.toasted"))
		if not bun["has_sausage"]:
			parts.append(tr("buns.no_sausage"))
		if not bun["extras"].is_empty():
			parts.append(Loc.list("ingredient", bun["extras"], ", "))
		row.text = "%s%d. %s" % ["▶ " if bun["selected"] else "", int(bun["slot"]) + 1, " · ".join(parts)]
		row.add_theme_color_override("font_color", SELECTED_COLOR if bun["selected"] else Color.WHITE)

func _on_day_ended(summary: Dictionary) -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	day_summary_panel.visible = true
	_last_summary = summary
	_show_summary()
	_refresh_upgrade_buttons()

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

func _refresh_upgrade_buttons() -> void:
	var buttons := $DaySummaryPanel/VBox/UpgradeButtons
	_upgrade_button(buttons.get_node("BtnUpgradeGrill"), "grill", 75.0, GameManager.grill_capacity >= 4)
	_upgrade_button(buttons.get_node("BtnUpgradeHeat"), "heat", 120.0, GameManager.grill_heat_speed >= 1.3)
	_upgrade_button(buttons.get_node("BtnUpgradeErgo"), "ergo", 90.0, GameManager.has_ergonomic_dispensers)
	_upgrade_button(buttons.get_node("BtnUpgradeGourmet"), "gourmet", 65.0, GameManager.unlocked_sauces.has("mayo"))
	_upgrade_button(buttons.get_node("BtnUpgradeLanterns"), "lanterns", 85.0, GameManager.has_lanterns)
	_upgrade_button(buttons.get_node("BtnUpgradeAwning"), "awning", 40.0, GameManager.owned_awnings.has("mint_pastel"), GameManager.active_awning_skin)
	_upgrade_button(buttons.get_node("BtnUpgradeWood"), "wood", 60.0, GameManager.owned_woods.has("dark_walnut"), GameManager.active_wood_finish)

## Owned looks (style is set) stay clickable, to switch between them.
func _upgrade_button(button: Button, id: String, base_cost: float, owned: bool, style: String = "") -> void:
	var cost := GameManager.get_discounted_cost(base_cost)
	if owned:
		button.disabled = style.is_empty()
		button.text = tr("upgrade.%s.owned" % id).format({"active": tr("style." + style) if style else ""})
	else:
		button.disabled = GameManager.money < cost
		button.text = tr("upgrade." + id).format({"cost": "%.0f" % cost})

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

func _on_language_selected(index: int) -> void:
	Settings.change("language", $OptionsPanel/VBox/LanguagePicker.get_item_metadata(index))

func _on_btn_close_options_pressed() -> void:
	AudioManager.play_ui_click()
	options_panel.visible = false

# Upgrade Callbacks
func _on_btn_upgrade_grill_pressed() -> void:
	GameManager.buy_upgrade("dual_griddle", 75.0)

func _on_btn_upgrade_heat_pressed() -> void:
	GameManager.buy_upgrade("heat_plate", 120.0)

func _on_btn_upgrade_ergo_pressed() -> void:
	GameManager.buy_upgrade("ergo_dispensers", 90.0)

func _on_btn_upgrade_gourmet_pressed() -> void:
	GameManager.buy_upgrade("gourmet_ingredients", 65.0)

func _on_btn_upgrade_lanterns_pressed() -> void:
	GameManager.buy_upgrade("lanterns", 85.0)

func _on_btn_upgrade_awning_pressed() -> void:
	GameManager.buy_upgrade("awning_mint", 40.0)

func _on_btn_upgrade_wood_pressed() -> void:
	GameManager.buy_upgrade("wood_walnut", 60.0)

func _on_btn_next_day_pressed() -> void:
	AudioManager.play_ui_click()
	GameManager.start_day()
