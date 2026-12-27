extends CanvasLayer

@onready var top_bar: HBoxContainer = $TopBar
@onready var money_label: Label = $TopBar/MoneyLabel
@onready var modifier_label: Label = $TopBar/ModifierLabel
@onready var time_label: Label = $TopBar/TimeLabel

@onready var station_ui: Control = $StationUI
@onready var customer_label: Label = $StationUI/OrderTicket/VBox/CustomerLabel
@onready var recipe_label: Label = $StationUI/OrderTicket/VBox/RecipeLabel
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
@onready var btn_sesame_bun: Button = $StationUI/Actions/BtnSesameBun
@onready var btn_mayo: Button = $StationUI/Actions/BtnMayo
@onready var btn_bbq: Button = $StationUI/Actions/BtnBBQ
@onready var btn_onion: Button = $StationUI/Actions/BtnOnion

@onready var day_summary_panel: Panel = $DaySummaryPanel
@onready var main_menu_panel: Panel = $MainMenuPanel
@onready var pause_menu_panel: Panel = $PauseMenuPanel
@onready var options_panel: Panel = $OptionsPanel

const INGREDIENT_NAMES := {
	"mustard": "Hardal",
	"ketchup": "Ketçap",
	"mayo": "Mayo",
	"bbq": "BBQ",
	"pickles": "Turşu",
	"caramelized_onion": "Soğan"
}
const SELECTED_COLOR := Color(1.0, 0.86, 0.5)

var doneness_fill := StyleBoxFlat.new()

func _ready() -> void:
	_apply_cozy_theme()
	GameManager.state_changed.connect(_on_state_changed)
	GameManager.money_changed.connect(_on_money_changed)
	GameManager.day_time_updated.connect(_on_time_updated)
	GameManager.day_started.connect(_on_day_started)
	GameManager.day_ended.connect(_on_day_ended)
	GameManager.upgrades_changed.connect(_refresh_all_ui)
	
	var station := get_tree().get_first_node_in_group("CookingStation")
	if station and station.has_signal("cooking_state_updated"):
		station.connect("cooking_state_updated", _on_cooking_state_updated)
		station.connect("hover_changed", _on_hover_changed)
	
	_on_money_changed(GameManager.money)
	modifier_label.text = String(GameManager.current_modifier.get("title", ""))
	_refresh_all_ui()
	_on_state_changed(GameManager.current_state)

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
	for card in [$StationUI/OrderTicket, $StationUI/CookingPanel]:
		card.add_theme_stylebox_override("panel", card_sb)
	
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

func _process(_delta: float) -> void:
	station_ui.visible = (GameManager.current_state == GameManager.GameState.GAMEPLAY_COOKING)
	if has_node("StationUI/Actions"):
		$StationUI/Actions.visible = false

func _on_state_changed(new_state: GameManager.GameState) -> void:
	main_menu_panel.visible = (new_state == GameManager.GameState.MAIN_MENU)
	pause_menu_panel.visible = (new_state == GameManager.GameState.PAUSED)
	day_summary_panel.visible = (new_state == GameManager.GameState.DAY_SUMMARY)
	top_bar.visible = (new_state != GameManager.GameState.MAIN_MENU)
	if new_state != GameManager.GameState.MAIN_MENU and new_state != GameManager.GameState.PAUSED:
		options_panel.visible = false
	$MainMenuPanel/VBox/BtnContinue.disabled = not SaveSystem.has_save_file()

func _on_money_changed(amount: float) -> void:
	money_label.text = "💰 Kasa: $%.2f" % amount
	if day_summary_panel.visible:
		_refresh_upgrade_buttons()

func _on_day_started(day_num: int, modifier: Dictionary) -> void:
	modifier_label.text = "Gün %d | %s" % [day_num, modifier.get("title", "")]

func _on_time_updated(current: float, total: float) -> void:
	var remaining := maxf(0.0, total - current)
	var mins := int(remaining / 60.0)
	var secs := int(remaining) % 60
	time_label.text = "🕒 Kapanışa: %02d:%02d" % [mins, secs]

func _on_cooking_state_updated(state: Dictionary) -> void:
	_update_order_ticket(state.get("order", {}))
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

func _ingredient_list(ids: Array, separator: String) -> String:
	var names: Array[String] = []
	for id in ids:
		names.append(String(INGREDIENT_NAMES.get(id, id)))
	return separator.join(names)

func _update_order_ticket(order: Dictionary) -> void:
	if order.is_empty():
		customer_label.text = "⏳ Müşteri bekleniyor"
		recipe_label.text = "Önden sosis ve ekmek hazırlayabilirsin."
		return
	customer_label.text = String(order.get("archetype_name", ""))
	recipe_label.text = _ingredient_list(order.get("sauces", []) + order.get("garnishes", []), " + ")

func _update_grill_status(state: Dictionary) -> void:
	var count: int = int(state.get("active_grill_count", 0))
	grill_heading.text = "🔥 IZGARA  %d/%d" % [count, int(state.get("grill_capacity", 3))]
	doneness_bar.visible = count > 0
	if count == 0:
		status_label.text = "Izgara boş"
		return
	
	# The bar and the text both follow the most cooked sausage on the grill
	var prog: float = float(state.get("cooking_progress", 0.0))
	var stage := "💨 Fazla pişmiş"
	var color := Color("#8A5A44")
	if prog < 0.50:
		stage = "🥩 Çiğ"
		color = Color("#E07A7A")
	elif prog < 0.85:
		stage = "🔥 Az pişmiş"
		color = Color("#E89A3C")
	elif prog <= 1.15:
		stage = "✨ Altın karamelize"
		color = Color("#6FBF5B")
	elif prog <= 1.80:
		stage = "♨️ İyi pişmiş"
		color = Color("#C98A2E")
	status_label.text = "%s  %%%.0f" % [stage, prog * 100.0]
	doneness_bar.value = prog * 100.0
	doneness_fill.bg_color = color

func _update_bun_rows(buns: Array, max_buns: int) -> void:
	bun_heading.text = "🥖 EKMEKLER  %d/%d" % [buns.size(), max_buns]
	for i in range(bun_rows.size()):
		var row := bun_rows[i]
		row.visible = i < buns.size()
		if not row.visible:
			continue
		var bun: Dictionary = buns[i]
		var parts: Array[String] = ["Susamlı" if bun["type"] == "sesame" else "Klasik"]
		if not bun["has_sausage"]:
			parts.append("sosis yok")
		if not bun["extras"].is_empty():
			parts.append(_ingredient_list(bun["extras"], ", "))
		row.text = "%s%d. %s" % ["▶ " if bun["selected"] else "", int(bun["slot"]) + 1, " · ".join(parts)]
		row.add_theme_color_override("font_color", SELECTED_COLOR if bun["selected"] else Color.WHITE)

func _on_day_ended(summary: Dictionary) -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	day_summary_panel.visible = true
	$DaySummaryPanel/VBox/Title.text = "📒 %d. GÜN SONU DEFTERİ" % summary["day"]
	$DaySummaryPanel/VBox/Stats.text = "Etkinlik: %s\nServis Edilen Müşteri: %d  |  Bugünkü Kazanç: $%.2f  |  Toplam Kasa: $%.2f" % [
		summary["event"],
		summary["customers_served"],
		summary["total_earned"],
		summary["total_money"]
	]
	_refresh_upgrade_buttons()

func _refresh_all_ui() -> void:
	var has_gourmet := GameManager.unlocked_sauces.has("mayo")
	if btn_sesame_bun: btn_sesame_bun.visible = has_gourmet
	if btn_mayo: btn_mayo.visible = has_gourmet
	if btn_bbq: btn_bbq.visible = has_gourmet
	if btn_onion: btn_onion.visible = has_gourmet
	_refresh_upgrade_buttons()

func _refresh_upgrade_buttons() -> void:
	var btn_grill: Button = $DaySummaryPanel/VBox/UpgradeButtons/BtnUpgradeGrill
	var btn_heat: Button = $DaySummaryPanel/VBox/UpgradeButtons/BtnUpgradeHeat
	var btn_ergo: Button = $DaySummaryPanel/VBox/UpgradeButtons/BtnUpgradeErgo
	var btn_gourmet: Button = $DaySummaryPanel/VBox/UpgradeButtons/BtnUpgradeGourmet
	var btn_lanterns: Button = $DaySummaryPanel/VBox/UpgradeButtons/BtnUpgradeLanterns
	var btn_awning: Button = $DaySummaryPanel/VBox/UpgradeButtons/BtnUpgradeAwning
	var btn_wood: Button = $DaySummaryPanel/VBox/UpgradeButtons/BtnUpgradeWood
	
	var c_grill := GameManager.get_discounted_cost(75.0)
	if GameManager.grill_capacity >= 4:
		btn_grill.disabled = true
		btn_grill.text = "✓ Çiftli Izgara Kapasitesi Açıldı (4 Sosis)"
	else:
		btn_grill.disabled = GameManager.money < c_grill
		btn_grill.text = "Çiftli Izgara Kapasitesi ($%.0f)" % c_grill
		
	var c_heat := GameManager.get_discounted_cost(120.0)
	if GameManager.grill_heat_speed >= 1.3:
		btn_heat.disabled = true
		btn_heat.text = "✓ Yüksek İletken Plaka Açıldı (+%30 Hız)"
	else:
		btn_heat.disabled = GameManager.money < c_heat
		btn_heat.text = "Yüksek İletken Plaka +30%% Hız ($%.0f)" % c_heat

	var c_ergo := GameManager.get_discounted_cost(90.0)
	if GameManager.has_ergonomic_dispensers:
		btn_ergo.disabled = true
		btn_ergo.text = "✓ Ergonomik Sos Şişeleri Açıldı (+$1 Sos Bonusu)"
	else:
		btn_ergo.disabled = GameManager.money < c_ergo
		btn_ergo.text = "Ergonomik Sos Şişeleri ($%.0f)" % c_ergo

	var c_gourmet := GameManager.get_discounted_cost(65.0)
	if GameManager.unlocked_sauces.has("mayo"):
		btn_gourmet.disabled = true
		btn_gourmet.text = "✓ Gurme Paket Açıldı (Susamlı Ekmek, Mayonez, BBQ, Soğan)"
	else:
		btn_gourmet.disabled = GameManager.money < c_gourmet
		btn_gourmet.text = "Gurme Malzeme Paketi ($%.0f)" % c_gourmet
		
	var c_lantern := GameManager.get_discounted_cost(85.0)
	if GameManager.has_lanterns:
		btn_lanterns.disabled = true
		btn_lanterns.text = "✓ Peri Led Lambalar Takıldı"
	else:
		btn_lanterns.disabled = GameManager.money < c_lantern
		btn_lanterns.text = "Peri Led Lambalar - Dekor ($%.0f)" % c_lantern

	var c_awning := GameManager.get_discounted_cost(40.0)
	if GameManager.owned_awnings.has("mint_pastel"):
		btn_awning.disabled = false
		btn_awning.text = "🎨 Tente Değiştir (Aktif: %s)" % ("Nane Yeşili" if GameManager.active_awning_skin == "mint_pastel" else "Mercan Kırmızı")
	else:
		btn_awning.disabled = GameManager.money < c_awning
		btn_awning.text = "Nane Yeşili Tente Deseni ($%.0f)" % c_awning

	var c_wood := GameManager.get_discounted_cost(60.0)
	if GameManager.owned_woods.has("dark_walnut"):
		btn_wood.disabled = false
		btn_wood.text = "🪵 Ahşap Değiştir (Aktif: %s)" % ("Koyu Ceviz" if GameManager.active_wood_finish == "dark_walnut" else "Bal Meşe")
	else:
		btn_wood.disabled = GameManager.money < c_wood
		btn_wood.text = "Koyu Ceviz Tezgah Kaplaması ($%.0f)" % c_wood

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
	AudioManager.set_bus_volume_percent("Music", value)

func _on_sfx_slider_changed(value: float) -> void:
	AudioManager.set_bus_volume_percent("SFX", value)

func _on_sens_slider_changed(value: float) -> void:
	GameManager.mouse_sensitivity_scale = value / 100.0

func _on_btn_close_options_pressed() -> void:
	AudioManager.play_ui_click()
	options_panel.visible = false

# Station Action Callbacks
func _on_btn_place_sausage_pressed() -> void:
	var p_type := "smoked_artisan" if GameManager.unlocked_proteins.has("smoked_artisan") else "beef_frank"
	get_tree().get_first_node_in_group("CookingStation").ui_place_sausage(p_type)

func _on_btn_take_bun_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_take_bun("classic")

func _on_btn_sesame_bun_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_take_bun("sesame")

func _on_btn_add_mustard_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_add_sauce("mustard")

func _on_btn_add_ketchup_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_add_sauce("ketchup")

func _on_btn_add_mayo_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_add_sauce("mayo")

func _on_btn_add_bbq_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_add_sauce("bbq")

func _on_btn_add_pickles_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_add_garnish("pickles")

func _on_btn_add_onion_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_add_garnish("caramelized_onion")

func _on_btn_serve_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_serve_order()

func _on_btn_exit_station_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").exit_station()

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
