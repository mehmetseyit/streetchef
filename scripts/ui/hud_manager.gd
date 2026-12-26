extends CanvasLayer

@onready var top_bar: HBoxContainer = $TopBar
@onready var money_label: Label = $TopBar/MoneyLabel
@onready var modifier_label: Label = $TopBar/ModifierLabel
@onready var time_label: Label = $TopBar/TimeLabel

@onready var station_ui: Control = $StationUI
@onready var order_ticket_label: Label = $StationUI/CookingPanel/VBox/OrderTicketLabel
@onready var status_label: Label = $StationUI/CookingPanel/VBox/StatusLabel
@onready var doneness_bar: ProgressBar = $StationUI/CookingPanel/VBox/DonenessBar
@onready var recipe_label: Label = $StationUI/CookingPanel/VBox/RecipeLabel
@onready var btn_sesame_bun: Button = $StationUI/Actions/BtnSesameBun
@onready var btn_mayo: Button = $StationUI/Actions/BtnMayo
@onready var btn_bbq: Button = $StationUI/Actions/BtnBBQ
@onready var btn_onion: Button = $StationUI/Actions/BtnOnion

@onready var day_summary_panel: Panel = $DaySummaryPanel
@onready var main_menu_panel: Panel = $MainMenuPanel
@onready var pause_menu_panel: Panel = $PauseMenuPanel
@onready var options_panel: Panel = $OptionsPanel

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
	for p in [main_menu_panel, pause_menu_panel, day_summary_panel, options_panel, $StationUI/CookingPanel]:
		if p:
			p.add_theme_stylebox_override("panel", panel_sb)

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
	var order_txt: String = String(state.get("order_text", "")).replace("\n", " — ")
	if order_ticket_label:
		if not order_txt.is_empty():
			order_ticket_label.text = "📋 MÜŞTERİ SİPARİŞİ: " + order_txt
		else:
			order_ticket_label.text = "📋 SİPARİŞ: ⏳ Müşteri tezgaha yaklaşıyor... (Önden sosis ve ekmek hazırlayabilirsin)"
	
	var prog: float = float(state.get("cooking_progress", 0.0))
	doneness_bar.value = prog * 100.0
	var count: int = int(state.get("active_grill_count", 0))
	var cap: int = int(state.get("grill_capacity", 3))
	
	var s_text := "Izgara Boş (0/%d Sosis)" % cap
	if state.get("is_sausage_on_grill", false):
		if prog < 0.50:
			s_text = "🥩 Çiğ (%d/%d Sosis | Pişiyor... %.0f%%)" % [count, cap, prog * 100.0]
		elif prog < 0.85:
			s_text = "🔥 Az Pişmiş (%d/%d Sosis | %.0f%% - İdeal: 85%%-115%%)" % [count, cap, prog * 100.0]
		elif prog <= 1.15:
			s_text = "✨ ALTIN KARAMELİZE! Mükemmel Kıvam (%d/%d Sosis | %.0f%%)" % [count, cap, prog * 100.0]
		elif prog <= 1.80:
			s_text = "♨️ İyi Pişmiş (%d/%d Sosis | %.0f%%)" % [count, cap, prog * 100.0]
		else:
			s_text = "💨 Fazla Pişmiş (%d/%d Sosis | %.0f%%)" % [count, cap, prog * 100.0]
	status_label.text = s_text
	
	var fb: String = String(state.get("feedback_msg", ""))
	var bun_count: int = int(state.get("bun_count", 0))
	var max_buns: int = int(state.get("max_buns", 3))
	var summaries: Array = state.get("bun_summaries", [])
	var bun_line := "🥖 Ekmekler (0/%d): Yok" % max_buns
	if bun_count > 0:
		bun_line = "🥖 Ekmekler (%d/%d): %s" % [bun_count, max_buns, "  |  ".join(summaries)]
	if not fb.is_empty():
		recipe_label.text = fb + "   —   " + bun_line
	else:
		recipe_label.text = bun_line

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
