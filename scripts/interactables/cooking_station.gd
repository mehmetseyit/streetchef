extends StaticBody3D

const ProceduralAssets = preload("res://scripts/world/procedural_assets.gd")
const ModelLibrary = preload("res://scripts/world/model_library.gd")

# Countertop layout (station space, counter surface at y = 1.075). Nothing here overlaps;
# click targets are derived from these same nodes in _get_dynamic_candidates().
const COUNTER_Y := 1.0755
const GRILL_POS := Vector3(-0.385, 1.118, 0.02)
const GRILL_SAUSAGE_Y := 1.205
const BOARD_POS := Vector3(0.21, 1.0915, 0.02)
const BUN_SLOT_Y := 1.147
const BUN_TRAY_POS := Vector3(0.58, COUNTER_Y, 0.02)
const SAUSAGE_PACK_POS := Vector3(-0.62, COUNTER_Y, -0.37)
const PICKLE_POS := Vector3(0.80, COUNTER_Y, 0.225)
const ONION_POS := Vector3(0.80, COUNTER_Y, -0.02)
const WARMER_POS := Vector3(0.50, COUNTER_Y, -0.267)
const WARMER_TOP := 0.108 ## a bun resting on it
const TOAST_SECONDS := 2.5
const PLATE_POS := Vector3(0.0, 1.084, 0.42)
const BOTTLE_POS := {
	"ketchup": Vector3(0.56, COUNTER_Y, 0.36),
	"mustard": Vector3(0.42, COUNTER_Y, 0.38),
	"mayo": Vector3(-0.60, COUNTER_Y, 0.36),
	"bbq": Vector3(-0.74, COUNTER_Y, 0.34)
}

signal cooking_state_updated(state: Dictionary)
signal hover_changed(caption: String, screen_pos: Vector2) # empty caption = nothing hovered

const MAX_BUN_SLOTS: int = 3
const TOASTED := Color(0.80, 0.62, 0.46) ## tint of a toasted bun
const STATION_FOV := 62.0 # vertical, at 16:9

@onready var station_camera: Camera3D = $StationCamera
@onready var grill_mesh: MeshInstance3D = $GrillMesh
@onready var board_mesh: MeshInstance3D = $CuttingBoardMesh
@onready var prompt_label: Label3D = $PromptLabel
@onready var grill_slots_root: Node3D = $GrillSlots
@onready var steam_particles: CPUParticles3D = $SteamParticles
@onready var bun_slot: Node3D = $BunSlot

var current_player: Node3D = null
var is_active: bool = false
var default_cam_transform: Transform3D

# 4 Griddle Slots
var grill_slots: Array[Dictionary] = []
var grill_sausages: Array[Dictionary] = []

# 3 Open Bun Assembly Slots on the Spacious Wooden Board + Active Selection Index
var bun_slots: Array[Dictionary] = []
var selected_bun_index: int = -1
var active_bun_selector: Dictionary = {}

# Customer Serving Plate right in front of the customer (+Z edge of counter)
var served_plate_slot: Dictionary = {}
var serving_plate_root: Node3D = null

# Tactile 3D Source Props on the Countertop
var bread_basket_node: Node3D = null
var sausage_pack_node: Node3D = null
var pickle_bowl_node: Node3D = null
var onion_bowl_node: Node3D = null
var warmer_node: Node3D = null ## only on the counter when customers ask for toasted buns
var bottle_nodes: Dictionary = {}

# First-Person Chef Forearms, Hands & Slotted Spatula
var fp_hands: Dictionary = {}

var hovered_action: Dictionary = {}

var status_feedback_msg: String = ""
var _plates_served: int = 0
var anim_time: float = 0.0

func _ready() -> void:
	prompt_label.text = "station.enter"
	prompt_label.pixel_size = 0.0032
	prompt_label.font_size = 22
	prompt_label.outline_size = 5
	prompt_label.position = Vector3(0.0, 1.38, -0.45)
	
	# Spacious, wide-angle First-Person Chef Camera looking across the open 2.56m counter
	station_camera.position = Vector3(0.0, 1.62, -0.82)
	_fit_camera_to_screen()
	get_viewport().size_changed.connect(_fit_camera_to_screen)
	station_camera.look_at(Vector3(0.0, 1.18, 0.30), Vector3.UP)
	default_cam_transform = station_camera.transform
	
	_setup_soft_steam()
	_build_spacious_countertop_layout()
	_build_grill_slot_meshes()
	_build_assembly_slots()
	_build_serving_plate()
	_build_fp_hands()
	fp_hands["root"].visible = false
	
	reset_station()
	
	GameManager.day_ended.connect(func(_s): exit_station())
	GameManager.state_changed.connect(_on_game_state_changed)
	GameManager.tickets_changed.connect(_emit_state)
	GameManager.day_started.connect(func(_day: int, _modifier: Dictionary) -> void: reset_station())
	GameManager.day_started.connect(func(_day: int, modifier: Dictionary) -> void: warmer_node.visible = modifier.has("toast_bonus"))
	_on_game_state_changed(GameManager.current_state)

func _fit_camera_to_screen() -> void:
	# On screens narrower than 16:9 keep the full counter width in view instead of cropping the sides
	var view := get_viewport().get_visible_rect().size
	if view.x / view.y < 16.0 / 9.0 - 0.01:
		station_camera.keep_aspect = Camera3D.KEEP_WIDTH
		station_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(STATION_FOV * 0.5)) * 16.0 / 9.0))
	else:
		station_camera.keep_aspect = Camera3D.KEEP_HEIGHT
		station_camera.fov = STATION_FOV

func _setup_soft_steam() -> void:
	if steam_particles:
		steam_particles.position = GRILL_POS + Vector3(0.0, 0.10, 0.02)
		var qm := QuadMesh.new()
		qm.size = Vector2(0.24, 0.24)
		qm.material = ProceduralAssets.create_soft_steam_material()
		steam_particles.mesh = qm

func _build_spacious_countertop_layout() -> void:
	grill_mesh.position = GRILL_POS
	grill_mesh.mesh = ModelLibrary.mesh("kitchen", "Grill")
	grill_slots_root.position = Vector3(GRILL_POS.x, GRILL_SAUSAGE_Y, GRILL_POS.z)
	board_mesh.position = BOARD_POS
	board_mesh.mesh = ModelLibrary.mesh("kitchen", "Board")
	bun_slot.position = Vector3(BOARD_POS.x, BUN_SLOT_Y, BOARD_POS.z)
	
	bread_basket_node = ModelLibrary.prop(self, "kitchen", "BunTray", BUN_TRAY_POS)
	sausage_pack_node = ModelLibrary.prop(self, "kitchen", "SausagePack", SAUSAGE_PACK_POS, Vector3(0.0, 196.0, 0.0))
	pickle_bowl_node = ModelLibrary.prop(self, "kitchen", "PicklePan", PICKLE_POS)
	onion_bowl_node = ModelLibrary.prop(self, "kitchen", "OnionPan", ONION_POS)
	warmer_node = ModelLibrary.prop(self, "events", "Warmer", WARMER_POS, Vector3(0.0, 180.0, 0.0))
	warmer_node.scale = Vector3.ONE * 0.86
	warmer_node.visible = false
	for sauce_id in BOTTLE_POS:
		bottle_nodes[sauce_id] = ModelLibrary.prop(self, "kitchen", "Bottle_" + sauce_id, BOTTLE_POS[sauce_id])

func _build_fp_hands() -> void:
	var root := Node3D.new()
	add_child(root)
	var left := ModelLibrary.prop(root, "kitchen", "HandL", Vector3(0.24, 1.18, -0.32), Vector3(10.0, -14.0, 6.0), false)
	var right := ModelLibrary.prop(root, "kitchen", "HandR", Vector3(-0.22, 1.235, -0.30), Vector3(-2.0, 10.0, -4.0), false)
	fp_hands = {"root": root, "left_hand": left, "right_hand": right, "left_rest": left.position, "right_rest": right.position}
	root.visible = false

## A sausage with its own material copy, so each one browns at its own pace.
func _create_sausage(parent: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: float = 1.0) -> Dictionary:
	var mi := ModelLibrary.prop(parent, "kitchen", "Sausage", pos, rot_deg)
	mi.scale = Vector3.ONE * scl
	var mat := ModelLibrary.material("Sausage").duplicate() as ShaderMaterial
	mi.material_override = mat
	mi.visible = false
	return {"root": mi, "shader_mat": mat}

func _create_hotdog_slot_rig(parent: Node3D, pos: Vector3, slot_scale: Vector3, rot_y: float = 90.0) -> Dictionary:
	var slot_root := Node3D.new()
	slot_root.position = pos
	slot_root.rotation_degrees = Vector3(0.0, rot_y, 0.0)
	slot_root.scale = slot_scale
	parent.add_child(slot_root)
	
	var bun := ModelLibrary.prop(slot_root, "kitchen", "Bun")
	var seeds := ModelLibrary.prop(bun, "kitchen", "BunSeeds", Vector3.ZERO, Vector3.ZERO, false)
	bun.visible = false
	var toppings := {}
	for part in ["Sauce_mustard", "Sauce_ketchup", "Sauce_mayo", "Sauce_bbq", "Pickles", "Onions"]:
		toppings[part] = ModelLibrary.prop(slot_root, "kitchen", part, Vector3.ZERO, Vector3.ZERO, false)
		toppings[part].visible = false
	
	return {
		"root": slot_root,
		"base_pos": pos,
		"bun_rig": {"root": bun, "seeds_root": seeds},
		"sausage_rig": _create_sausage(slot_root, Vector3(0.0, 0.025, 0.0)),
		"mustard_wave": toppings["Sauce_mustard"],
		"ketchup_wave": toppings["Sauce_ketchup"],
		"mayo_wave": toppings["Sauce_mayo"],
		"bbq_wave": toppings["Sauce_bbq"],
		"pickles_rig": toppings["Pickles"],
		"onions_rig": toppings["Onions"],
		"has_bun": false,
		"toasted": false,
		"toasting": 0.0, # seconds left on the warmer
		"bun_type": "classic",
		"sausage_doneness": -1.0,
		"protein_type": "beef_frank",
		"sauces": [],
		"garnishes": []
	}

func _build_assembly_slots() -> void:
	bun_slots.clear()
	# 3 buns side by side on the board, 0.15 m apart
	var x_offsets := [0.15, 0.0, -0.15]
	for i in range(MAX_BUN_SLOTS):
		bun_slots.append(_create_hotdog_slot_rig(bun_slot, Vector3(x_offsets[i], 0.0, 0.0), Vector3(0.80, 0.82, 0.72), 90.0))
	
	# Glowing frame + bobbing arrow around the hot dog being worked on
	var sel := Node3D.new()
	bun_slot.add_child(sel)
	ModelLibrary.prop(sel, "kitchen", "SelectorFrame", Vector3(0.0, -0.049, 0.0), Vector3.ZERO, false)
	var arrow := ModelLibrary.prop(sel, "kitchen", "SelectorArrow", Vector3(0.0, 0.10, 0.0), Vector3.ZERO, false)
	active_bun_selector = {"root": sel, "arrow": arrow}
	sel.visible = false

func _build_grill_slot_meshes() -> void:
	grill_slots.clear()
	grill_sausages.clear()
	# 4 well-spaced parallel grill slots so each sausage is easy to click individually
	for x in [0.21, 0.07, -0.07, -0.21]:
		grill_sausages.append(_create_sausage(grill_slots_root, Vector3(x, 0.0, 0.0), Vector3(0.0, 90.0, 0.0), 0.90))
		grill_slots.append({
			"active": false,
			"progress": 0.0,
			"protein_type": "beef_frank",
			"chime_played": false
		})

func _build_serving_plate() -> void:
	# Customer serving plate on the front-center counter (click to serve the selected hot dog)
	serving_plate_root = Node3D.new()
	serving_plate_root.position = PLATE_POS
	add_child(serving_plate_root)
	ModelLibrary.prop(serving_plate_root, "kitchen", "Plate")
	served_plate_slot = _create_hotdog_slot_rig(serving_plate_root, Vector3(0.0, 0.042, 0.0), Vector3(0.86, 0.86, 0.82), 0.0)

func clear_served_plate() -> void:
	_clear_single_slot(served_plate_slot)

func _on_game_state_changed(new_state: GameManager.GameState) -> void:
	if new_state == GameManager.GameState.MAIN_MENU:
		prompt_label.visible = false
		warmer_node.visible = false
		hover_changed.emit("", Vector2.ZERO)
		if not active_bun_selector.is_empty():
			active_bun_selector["root"].visible = false
		if not fp_hands.is_empty():
			fp_hands["root"].visible = false
		for i in range(grill_sausages.size()):
			grill_sausages[i]["root"].visible = (i < 3)
			_update_sausage_visual(grill_sausages[i], 0.92, "beef_frank")
		for i in range(bun_slots.size()):
			bun_slots[i]["bun_rig"]["root"].visible = (i < 2)
			bun_slots[i]["sausage_rig"]["root"].visible = (i == 0)
			if i == 0:
				_update_sausage_visual(bun_slots[i]["sausage_rig"], 0.95, "beef_frank")
				bun_slots[i]["mustard_wave"].visible = true
		if steam_particles:
			steam_particles.emitting = true
	elif new_state == GameManager.GameState.GAMEPLAY_ROAM and not is_active:
		prompt_label.visible = true
		hover_changed.emit("", Vector2.ZERO)
		if not active_bun_selector.is_empty():
			active_bun_selector["root"].visible = false
		if not fp_hands.is_empty():
			fp_hands["root"].visible = false
		var any_active := false
		for i in range(grill_slots.size()):
			grill_sausages[i]["root"].visible = grill_slots[i]["active"]
			if grill_slots[i]["active"]:
				any_active = true
		for slot in bun_slots:
			_refresh_slot_visuals(slot)
		_refresh_slot_visuals(served_plate_slot)
		if steam_particles:
			steam_particles.emitting = any_active

func interact(player: Node3D) -> void:
	if is_active or GameManager.current_state != GameManager.GameState.GAMEPLAY_ROAM:
		return
	current_player = player
	enter_station()

func enter_station() -> void:
	is_active = true
	prompt_label.visible = false
	current_player.set_interacting_state(true)
	
	station_camera.transform = default_cam_transform
	var target_global := station_camera.global_transform
	var player_cam: Camera3D = current_player.spring_arm.get_node("Camera3D")
	station_camera.global_transform = player_cam.global_transform
	station_camera.make_current()
	var tween := create_tween()
	tween.tween_property(station_camera, "global_transform", target_global, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	
	if not fp_hands.is_empty():
		fp_hands["root"].visible = true
	_update_selected_bun_visual()
	
	GameManager.is_cooking_station_active = true
	GameManager.change_state(GameManager.GameState.GAMEPLAY_COOKING)
	_emit_state()

## Out of the picture while the chef is seen from outside, and back again.
func leave_stage(gone: bool) -> void:
	fp_hands["root"].visible = not gone and is_active
	hover_changed.emit("", Vector2.ZERO)
	_update_selected_bun_visual()
	if not gone and is_active:
		station_camera.make_current()

func toast(text: String) -> void:
	status_feedback_msg = text
	_emit_state()

func exit_station() -> void:
	if not is_active:
		return
	GameManager.leave_counter()
	is_active = false
	prompt_label.visible = true
	hover_changed.emit("", Vector2.ZERO)
	if not active_bun_selector.is_empty():
		active_bun_selector["root"].visible = false
	if not fp_hands.is_empty():
		fp_hands["root"].visible = false
	station_camera.transform = default_cam_transform
	if current_player:
		current_player.spring_arm.get_node("Camera3D").make_current()
		current_player.set_interacting_state(false)
		current_player = null
	GameManager.is_cooking_station_active = false
	if GameManager.current_state == GameManager.GameState.GAMEPLAY_COOKING:
		GameManager.change_state(GameManager.GameState.GAMEPLAY_ROAM)

func _unhandled_input(event: InputEvent) -> void:
	if not is_active or GameManager.show_running or GameManager.current_state != GameManager.GameState.GAMEPLAY_COOKING:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_update_hovered_object()
		if not hovered_action.is_empty():
			_execute_hovered_action(hovered_action)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F:
			_animate_hand_to(false, Vector3(0.0, 1.15, 0.48))
			ui_serve_order()
		elif event.keycode == KEY_TAB:
			_cycle_selected_bun()

func _cycle_selected_bun() -> void:
	var active_indices: Array[int] = []
	for i in range(bun_slots.size()):
		if bun_slots[i]["has_bun"]:
			active_indices.append(i)
	if active_indices.is_empty():
		selected_bun_index = -1
	else:
		var pos_in_list := active_indices.find(selected_bun_index)
		selected_bun_index = active_indices[(pos_in_list + 1) % active_indices.size()]
		AudioManager.play_ui_click()
	_update_selected_bun_visual()
	_emit_state()

func _ensure_valid_selected_bun() -> void:
	if selected_bun_index >= 0 and selected_bun_index < bun_slots.size() and bun_slots[selected_bun_index]["has_bun"]:
		return
	selected_bun_index = -1
	for i in range(bun_slots.size()):
		if bun_slots[i]["has_bun"]:
			selected_bun_index = i
			return

func _update_selected_bun_visual() -> void:
	_ensure_valid_selected_bun()
	for i in range(bun_slots.size()):
		var slot: Dictionary = bun_slots[i]
		var base_p: Vector3 = slot["base_pos"]
		if i == selected_bun_index and slot["has_bun"]:
			slot["root"].position = base_p + Vector3(0.0, 0.006, 0.0)
			slot["root"].scale = Vector3(0.84, 0.86, 0.76)
		else:
			slot["root"].position = base_p
			slot["root"].scale = Vector3(0.80, 0.82, 0.72)
		slot["root"].rotation_degrees.y = 90.0
		if slot["toasting"] > 0.0:
			slot["root"].position = WARMER_POS + Vector3(0.0, WARMER_TOP, 0.0) - bun_slot.position
			slot["root"].rotation_degrees.y = 0.0
			
	if not active_bun_selector.is_empty():
		if is_active and selected_bun_index >= 0 and selected_bun_index < bun_slots.size() and bun_slots[selected_bun_index]["has_bun"]:
			active_bun_selector["root"].visible = true
			var b_pos: Vector3 = bun_slots[selected_bun_index]["base_pos"]
			active_bun_selector["root"].position = b_pos
		else:
			active_bun_selector["root"].visible = false

func _get_dynamic_candidates() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	# 1. Sleek Bakery Bun Tray (Left of Cutting Board)
	list.append({
		"type": "basket",
		"pos": BUN_TRAY_POS + Vector3(0.0, 0.06, 0.0),
		"node": bread_basket_node,
		"label": tr("hover.bun_tray")
	})
	# 2. Compact Butcher Sausage Pack (Near-Right empty counter corner close to Chef!)
	list.append({
		"type": "sausage_pack",
		"pos": SAUSAGE_PACK_POS + Vector3(0.0, 0.05, 0.0),
		"node": sausage_pack_node,
		"label": tr("hover.sausage_pack")
	})
	# 3. Individual Sausages on the Grill (or Empty Grill if none active)
	var any_grill_sausage := false
	for i in range(grill_slots.size()):
		if grill_slots[i]["active"]:
			any_grill_sausage = true
			var p: float = float(grill_slots[i]["progress"])
			var s_node: Node3D = grill_sausages[i]["root"]
			var s_world_local: Vector3 = grill_slots_root.position + s_node.position
			var status_txt := tr("hover.sausage_ready" if p >= 0.50 else "hover.sausage_cooking").format({"percent": roundi(p * 100.0)})
			list.append({
				"type": "grill_sausage",
				"index": i,
				"pos": s_world_local,
				"node": s_node,
				"label": status_txt
			})
	if not any_grill_sausage:
		list.append({
			"type": "sausage_pack",
			"pos": GRILL_POS + Vector3(0.0, 0.06, 0.0),
			"node": null,
			"label": tr("hover.grill")
		})
	# 4. Individual Buns on the Center Wooden Prep Board (Click to select which hot dog you're working on!)
	for i in range(bun_slots.size()):
		if bun_slots[i]["has_bun"]:
			var b_node: Node3D = bun_slots[i]["root"]
			var b_local: Vector3 = bun_slot.position + (b_node.position if bun_slots[i]["toasting"] > 0.0 else bun_slots[i]["base_pos"] as Vector3)
			var is_sel := (i == selected_bun_index)
			var lbl := tr("hover.bun_selected" if is_sel else "hover.bun_select").format({"number": i + 1})
			list.append({
				"type": "select_bun",
				"index": i,
				"pos": b_local + Vector3(0.0, 0.04, 0.0),
				"node": b_node,
				"label": lbl
			})
	if warmer_node.visible and _toasting_index() == -1:
		list.append({
			"type": "warmer",
			"pos": WARMER_POS + Vector3(0.0, 0.06, 0.0), "node": warmer_node,
			"label": tr("hover.warmer")
		})
	# 5. Squeeze Bottles on the Counter (Left: Ketchup & Mustard | Right: Mayo & BBQ)
	list.append({
		"type": "sauce", "sauce_id": "ketchup",
		"pos": BOTTLE_POS["ketchup"] + Vector3(0.0, 0.12, 0.0), "node": bottle_nodes.get("ketchup"),
		"label": tr("hover.ketchup")
	})
	list.append({
		"type": "sauce", "sauce_id": "mustard",
		"pos": BOTTLE_POS["mustard"] + Vector3(0.0, 0.12, 0.0), "node": bottle_nodes.get("mustard"),
		"label": tr("hover.mustard")
	})
	list.append({
		"type": "sauce", "sauce_id": "mayo",
		"pos": BOTTLE_POS["mayo"] + Vector3(0.0, 0.12, 0.0), "node": bottle_nodes.get("mayo"),
		"label": tr("hover.mayo")
	})
	list.append({
		"type": "sauce", "sauce_id": "bbq",
		"pos": BOTTLE_POS["bbq"] + Vector3(0.0, 0.12, 0.0), "node": bottle_nodes.get("bbq"),
		"label": tr("hover.bbq")
	})
	# 6. Close, Tilted Pickle & Onion Prep Containers on the Left Side
	list.append({
		"type": "garnish", "garnish_id": "pickles",
		"pos": PICKLE_POS + Vector3(0.0, 0.06, 0.0), "node": pickle_bowl_node,
		"label": tr("hover.pickles")
	})
	list.append({
		"type": "garnish", "garnish_id": "caramelized_onion",
		"pos": ONION_POS + Vector3(0.0, 0.06, 0.0), "node": onion_bowl_node,
		"label": tr("hover.caramelized_onion")
	})
	# 7. Customer Serving Plate at Front-Center (Clear View of Customer!)
	list.append({
		"type": "serve_plate",
		"pos": PLATE_POS + Vector3(0.0, 0.04, 0.0), "node": serving_plate_root,
		"label": tr("hover.plate")
	})
	return list

func _update_hovered_object() -> void:
	if not is_active or not station_camera or get_viewport().gui_get_hovered_control() != null: # answering a customer
		hovered_action = {}
		hover_changed.emit("", Vector2.ZERO)
		return
		
	var mouse_pos := get_viewport().get_mouse_position()
	var candidates := _get_dynamic_candidates()
	var best_cand: Dictionary = {}
	var best_dist := 95.0
	
	for c in candidates:
		var w_pos: Vector3 = to_global(c["pos"])
		if not station_camera.is_position_behind(w_pos):
			var screen_pt := station_camera.unproject_position(w_pos)
			var d := mouse_pos.distance_to(screen_pt)
			if d < best_dist:
				best_dist = d
				best_cand = c
				
	hovered_action = best_cand
	if hovered_action.is_empty():
		hover_changed.emit("", Vector2.ZERO)
	else:
		var anchor := to_global((hovered_action["pos"] as Vector3) + Vector3(0.0, 0.14, 0.0))
		hover_changed.emit(String(hovered_action["label"]), station_camera.unproject_position(anchor))

func _execute_hovered_action(act: Dictionary) -> void:
	var t := String(act.get("type", ""))
	var p: Vector3 = act.get("pos", Vector3.ZERO)
	match t:
		"basket":
			_animate_hand_to(false, p)
			var b_type := "sesame" if (GameManager.unlocked_buns.has("sesame") and Input.is_key_pressed(KEY_SHIFT)) else "classic"
			ui_take_bun(b_type)
		"sausage_pack":
			_animate_hand_to(true, p)
			var p_type := "smoked_artisan" if GameManager.unlocked_proteins.has("smoked_artisan") else "beef_frank"
			ui_place_sausage(p_type)
		"grill_sausage":
			_animate_hand_to(true, p)
			var g_idx: int = int(act.get("index", 0))
			_transfer_specific_grill_sausage(g_idx)
		"warmer":
			_animate_hand_to(false, p)
			ui_toast_bun()
		"select_bun":
			_animate_hand_to(false, p)
			var b_idx: int = int(act.get("index", 0))
			if selected_bun_index == b_idx and float(bun_slots[b_idx]["sausage_doneness"]) < 0.0:
				# If clicking the already-selected empty bun, transfer best cooked sausage from grill if ready!
				_try_transfer_cooked_sausage_to_selected(0.50)
			else:
				selected_bun_index = b_idx
				AudioManager.play_ui_click()
				_update_selected_bun_visual()
				_emit_state()
		"sauce":
			var s_id := String(act.get("sauce_id", "mustard"))
			_animate_hand_to(s_id == "mayo" or s_id == "bbq", p)
			_animate_bottle_squirt(s_id)
			ui_add_sauce(s_id)
		"garnish":
			var g_id := String(act.get("garnish_id", "pickles"))
			_animate_hand_to(false, p)
			ui_add_garnish(g_id)
		"serve_plate":
			_animate_hand_to(false, p)
			ui_serve_order()

func _animate_hand_to(is_right_hand: bool, target_local_pos: Vector3) -> void:
	if fp_hands.is_empty():
		return
	var hand: Node3D = fp_hands["right_hand"] if is_right_hand else fp_hands["left_hand"]
	var rest_pos: Vector3 = fp_hands["right_rest"] if is_right_hand else fp_hands["left_rest"]
	var reach_pos := rest_pos.lerp(target_local_pos + Vector3(0.0, -0.02, -0.14), 0.55)
	var tw := create_tween()
	tw.tween_property(hand, "position", reach_pos, 0.11).set_trans(Tween.TRANS_SINE)
	tw.tween_property(hand, "position", rest_pos, 0.16).set_trans(Tween.TRANS_SINE)

## A little twirl of the spatula after a perfect one.
func _flourish() -> void:
	var hand: Node3D = fp_hands["right_hand"]
	var tw := create_tween()
	tw.tween_property(hand, "rotation_degrees:z", -364.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: hand.rotation_degrees.z = -4.0)

func _animate_bottle_squirt(sauce_id: String) -> void:
	if not bottle_nodes.has(sauce_id):
		return
	var b_node: Node3D = bottle_nodes[sauce_id]
	var orig_pos := b_node.position
	var tw := create_tween()
	tw.tween_property(b_node, "position", orig_pos + Vector3(0.0, 0.12, -0.14), 0.12)
	tw.parallel().tween_property(b_node, "rotation_degrees:x", -55.0, 0.12)
	tw.tween_property(b_node, "position", orig_pos, 0.16)
	tw.parallel().tween_property(b_node, "rotation_degrees:x", 0.0, 0.16)

func _process(delta: float) -> void:
	if GameManager.show_running: # the grill waits for the chef
		return
	if is_active:
		_update_hovered_object()
		if not active_bun_selector.is_empty() and active_bun_selector["root"].visible:
			var arrow: MeshInstance3D = active_bun_selector["arrow"]
			arrow.position.y = 0.10 + sin(anim_time * 6.0) * 0.012
		
	var any_sizzling := false
	var highest_prog := 0.0
	var heat_rate: float = 0.16 * GameManager.grill_heat_speed
	
	for i in range(grill_slots.size()):
		var slot: Dictionary = grill_slots[i]
		if slot["active"]:
			any_sizzling = true
			var prog: float = minf(2.0, float(slot["progress"]) + delta * heat_rate)
			if prog > 1.8 and float(slot["progress"]) <= 1.8 and GameManager.is_day_active: # burnt, and he knows it
				GameManager.temper.annoy(0.10)
			slot["progress"] = prog
			highest_prog = maxf(highest_prog, prog)
			_update_sausage_visual(grill_sausages[i], prog, String(slot["protein_type"]))
			if prog >= 0.85 and not slot["chime_played"]:
				slot["chime_played"] = true
				AudioManager.play_golden_chime()
				
	_toast(delta)
	anim_time += delta
	if GameManager.current_state != GameManager.GameState.MAIN_MENU:
		if steam_particles:
			steam_particles.emitting = any_sizzling
			
	if any_sizzling and GameManager.is_day_active:
		AudioManager.set_sizzle_active(true, 0.9 + highest_prog * 0.25)
		if is_active:
			_emit_state()
	else:
		AudioManager.set_sizzle_active(false)
	
	if is_active and Input.is_action_just_pressed("cancel"):
		exit_station()

func _update_sausage_visual(s_rig: Dictionary, progress: float, p_type: String) -> void:
	if s_rig.is_empty():
		return
	var raw_col := Color(0.88, 0.42, 0.38) if p_type == "beef_frank" else Color(0.76, 0.32, 0.26)
	var peak_col := Color(0.68, 0.24, 0.12) if p_type == "beef_frank" else Color(0.52, 0.16, 0.08)
	var over_col := Color(0.22, 0.09, 0.05)
	var cur_col: Color
	if progress < 1.0:
		cur_col = raw_col.lerp(peak_col, progress)
	else:
		cur_col = peak_col.lerp(over_col, clampf((progress - 1.0) * 0.65, 0.0, 1.0))
	var sear_alpha := clampf((progress - 0.25) / 0.70, 0.0, 0.95)
	
	var shader_mat := s_rig.get("shader_mat") as ShaderMaterial
	if shader_mat:
		shader_mat.set_shader_parameter("body_color", cur_col)
		shader_mat.set_shader_parameter("sear_amount", sear_alpha)

func _refresh_slot_visuals(slot: Dictionary) -> void:
	if slot.is_empty():
		return
	var has_b: bool = bool(slot["has_bun"])
	var b_type: String = String(slot["bun_type"])
	slot["bun_rig"]["root"].visible = has_b
	slot["bun_rig"]["root"].material_override = ModelLibrary.tinted("Gloss", TOASTED) if slot["toasted"] else null
	if has_b:
		slot["bun_rig"]["seeds_root"].visible = (b_type == "sesame")
	
	var has_s: bool = has_b and float(slot["sausage_doneness"]) >= 0.0
	slot["sausage_rig"]["root"].visible = has_s
	if has_s:
		_update_sausage_visual(slot["sausage_rig"], float(slot["sausage_doneness"]), String(slot["protein_type"]))
	
	var sauces: Array = slot["sauces"]
	var garnishes: Array = slot["garnishes"]
	slot["mustard_wave"].visible = has_b and sauces.has("mustard")
	slot["ketchup_wave"].visible = has_b and sauces.has("ketchup")
	slot["mayo_wave"].visible = has_b and sauces.has("mayo")
	slot["bbq_wave"].visible = has_b and sauces.has("bbq")
	slot["pickles_rig"].visible = has_b and garnishes.has("pickles")
	slot["onions_rig"].visible = has_b and (garnishes.has("caramelized_onion") or garnishes.has("crispy_shallots"))

func _copy_slot_state(src: Dictionary, dst: Dictionary) -> void:
	dst["has_bun"] = src["has_bun"]
	dst["bun_type"] = src["bun_type"]
	dst["toasted"] = src["toasted"]
	dst["toasting"] = src["toasting"]
	dst["sausage_doneness"] = src["sausage_doneness"]
	dst["protein_type"] = src["protein_type"]
	dst["sauces"] = (src["sauces"] as Array).duplicate()
	dst["garnishes"] = (src["garnishes"] as Array).duplicate()
	_refresh_slot_visuals(dst)

func _clear_single_slot(slot: Dictionary) -> void:
	if slot.is_empty():
		return
	slot["has_bun"] = false
	slot["toasted"] = false
	slot["toasting"] = 0.0
	slot["bun_type"] = "classic"
	slot["sausage_doneness"] = -1.0
	slot["protein_type"] = "beef_frank"
	(slot["sauces"] as Array).clear()
	(slot["garnishes"] as Array).clear()
	_refresh_slot_visuals(slot)

func ui_place_sausage(protein_type: String = "beef_frank") -> void:
	status_feedback_msg = ""
	var cap: int = GameManager.grill_capacity
	for i in range(cap):
		if not grill_slots[i]["active"]:
			grill_slots[i]["active"] = true
			grill_slots[i]["progress"] = 0.0
			grill_slots[i]["protein_type"] = protein_type
			grill_slots[i]["chime_played"] = false
			grill_sausages[i]["root"].visible = true
			_update_sausage_visual(grill_sausages[i], 0.0, protein_type)
			AudioManager.play_ui_click()
			_emit_state()
			return
	status_feedback_msg = tr("feedback.grill_full").format({"count": cap})
	_emit_state()

func ui_take_bun(type: String = "classic") -> void:
	status_feedback_msg = ""
	for i in range(bun_slots.size()):
		if not bun_slots[i]["has_bun"]:
			bun_slots[i]["has_bun"] = true
			bun_slots[i]["bun_type"] = type
			bun_slots[i]["sausage_doneness"] = -1.0
			bun_slots[i]["protein_type"] = "beef_frank"
			(bun_slots[i]["sauces"] as Array).clear()
			(bun_slots[i]["garnishes"] as Array).clear()
			_refresh_slot_visuals(bun_slots[i])
			selected_bun_index = i
			_update_selected_bun_visual()
			AudioManager.play_bun_open()
			_emit_state()
			return
	_cycle_selected_bun()
	status_feedback_msg = tr("feedback.board_full").format({"number": selected_bun_index + 1})
	_emit_state()

func _toasting_index() -> int:
	return bun_slots.find_custom(func(slot: Dictionary) -> bool: return slot["toasting"] > 0.0)

## Warms the selected bun, or else the first one that has not been toasted. It cannot burn.
func ui_toast_bun() -> void:
	status_feedback_msg = ""
	_ensure_valid_selected_bun()
	if _toasting_index() != -1:
		return
	var order: Array = [selected_bun_index] + range(bun_slots.size())
	for i: int in order:
		if i != -1 and bun_slots[i]["has_bun"] and not bun_slots[i]["toasted"]:
			bun_slots[i]["toasting"] = TOAST_SECONDS
			selected_bun_index = i
			_update_selected_bun_visual()
			AudioManager.play_bun_open()
			_emit_state()
			return
	status_feedback_msg = tr("feedback.no_bun" if selected_bun_index == -1 else "feedback.bun_toasted")
	_emit_state()

func _toast(delta: float) -> void:
	var i := _toasting_index()
	if i == -1 or GameManager.current_state == GameManager.GameState.PAUSED:
		return
	bun_slots[i]["toasting"] = maxf(0.0, bun_slots[i]["toasting"] - delta)
	if bun_slots[i]["toasting"] == 0.0:
		bun_slots[i]["toasted"] = true
		_refresh_slot_visuals(bun_slots[i])
		_update_selected_bun_visual()
		AudioManager.play_golden_chime()
		_emit_state()

func _transfer_specific_grill_sausage(g_idx: int) -> void:
	if g_idx < 0 or g_idx >= grill_slots.size() or not grill_slots[g_idx]["active"]:
		return
	var prog: float = float(grill_slots[g_idx]["progress"])
	if prog < 0.50:
		status_feedback_msg = tr("feedback.raw").format({"percent": roundi(prog * 100.0)})
		_emit_state()
		return
	_ensure_valid_selected_bun()
	if selected_bun_index == -1:
		status_feedback_msg = tr("feedback.no_bun")
		_emit_state()
		return
	# If the currently selected bun already has a sausage, find another empty bun on the board if available
	var target_bun := selected_bun_index
	if float(bun_slots[target_bun]["sausage_doneness"]) >= 0.0:
		for i in range(bun_slots.size()):
			if bun_slots[i]["has_bun"] and float(bun_slots[i]["sausage_doneness"]) < 0.0:
				target_bun = i
				selected_bun_index = i
				break
	if float(bun_slots[target_bun]["sausage_doneness"]) >= 0.0:
		status_feedback_msg = tr("feedback.bun_has_sausage")
		_emit_state()
		return
	bun_slots[target_bun]["sausage_doneness"] = prog
	bun_slots[target_bun]["protein_type"] = String(grill_slots[g_idx]["protein_type"])
	grill_slots[g_idx]["active"] = false
	grill_slots[g_idx]["progress"] = 0.0
	grill_sausages[g_idx]["root"].visible = false
	_refresh_slot_visuals(bun_slots[target_bun])
	_update_selected_bun_visual()
	AudioManager.play_bun_open()
	status_feedback_msg = ""
	_emit_state()

func _try_transfer_cooked_sausage_to_selected(min_progress: float = 0.50) -> void:
	_ensure_valid_selected_bun()
	if selected_bun_index == -1:
		return
	if float(bun_slots[selected_bun_index]["sausage_doneness"]) >= 0.0:
		return
	var best_grill := _find_best_grill_slot(min_progress)
	if best_grill != -1:
		_transfer_specific_grill_sausage(best_grill)

func _find_best_grill_slot(min_progress: float = 0.50) -> int:
	var best_idx := -1
	var best_score := -1.0
	for i in range(grill_slots.size()):
		if grill_slots[i]["active"]:
			var p: float = float(grill_slots[i]["progress"])
			if p < min_progress:
				continue
			var score := p
			if p >= 0.85 and p <= 1.15:
				score += 10.0
			elif p >= 0.50:
				score += 5.0
			if score > best_score:
				best_score = score
				best_idx = i
	return best_idx

func ui_add_sauce(sauce_id: String) -> void:
	status_feedback_msg = ""
	_ensure_valid_selected_bun()
	if selected_bun_index == -1:
		status_feedback_msg = tr("feedback.no_bun")
		_emit_state()
		return
	# If the selected bun doesn't have a sausage yet and a cooked sausage is ready on the grill, auto-transfer it!
	if float(bun_slots[selected_bun_index]["sausage_doneness"]) < 0.0:
		_try_transfer_cooked_sausage_to_selected(0.50)
	var sauces: Array = bun_slots[selected_bun_index]["sauces"]
	if not sauces.has(sauce_id):
		sauces.append(sauce_id)
	_refresh_slot_visuals(bun_slots[selected_bun_index])
	AudioManager.play_sauce_squirt()
	_emit_state()

func ui_add_garnish(garnish_id: String) -> void:
	status_feedback_msg = ""
	_ensure_valid_selected_bun()
	if selected_bun_index == -1:
		status_feedback_msg = tr("feedback.no_bun")
		_emit_state()
		return
	if float(bun_slots[selected_bun_index]["sausage_doneness"]) < 0.0:
		_try_transfer_cooked_sausage_to_selected(0.50)
	var garnishes: Array = bun_slots[selected_bun_index]["garnishes"]
	if not garnishes.has(garnish_id):
		garnishes.append(garnish_id)
	_refresh_slot_visuals(bun_slots[selected_bun_index])
	AudioManager.play_bun_open()
	_emit_state()

func ui_serve_order() -> void:
	status_feedback_msg = ""
	if GameManager.tickets.is_empty():
		status_feedback_msg = tr("feedback.no_order")
		_emit_state()
		return
	
	_ensure_valid_selected_bun()
	if selected_bun_index != -1 and float(bun_slots[selected_bun_index]["sausage_doneness"]) < 0.0:
		_try_transfer_cooked_sausage_to_selected(0.50)
	
	# Prefer serving the currently selected bun if it has a cooked sausage; otherwise serve any ready bun
	var serve_idx := -1
	if selected_bun_index != -1 and bun_slots[selected_bun_index]["has_bun"] and float(bun_slots[selected_bun_index]["sausage_doneness"]) >= 0.50:
		serve_idx = selected_bun_index
	else:
		for i in range(bun_slots.size()):
			if bun_slots[i]["has_bun"] and float(bun_slots[i]["sausage_doneness"]) >= 0.50:
				serve_idx = i
				break
			
	if serve_idx == -1:
		if selected_bun_index == -1:
			status_feedback_msg = tr("feedback.no_bun")
		elif _find_best_grill_slot(0.0) != -1:
			status_feedback_msg = tr("feedback.sausage_not_ready")
		else:
			status_feedback_msg = tr("feedback.no_sausage")
		_emit_state()
		return
	
	var served_slot: Dictionary = bun_slots[serve_idx]
	if served_slot["toasting"] > 0.0:
		status_feedback_msg = tr("feedback.bun_toasting")
		_emit_state()
		return
	_copy_slot_state(served_slot, served_plate_slot)
	
	if GameManager.deliver_sandwich(_build_of(served_slot)).get("quality", "") == "golden":
		_flourish()
	# The customer takes the plate a moment later, unless another hot dog has been served meanwhile
	_plates_served += 1
	var plate := _plates_served
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		if plate == _plates_served:
			clear_served_plate())
	
	_clear_single_slot(bun_slots[serve_idx])
	_compact_bun_slots()
	_update_selected_bun_visual()
	_emit_state()

func _build_of(slot: Dictionary) -> Dictionary:
	return {
		"bun_type": slot["bun_type"],
		"toasted": slot["toasted"],
		"protein_type": slot["protein_type"],
		"sausage_doneness": slot["sausage_doneness"],
		"sauces": slot["sauces"].duplicate(),
		"garnishes": slot["garnishes"].duplicate()
	}

func _compact_bun_slots() -> void:
	for i in range(bun_slots.size() - 1):
		if not bun_slots[i]["has_bun"] and bun_slots[i + 1]["has_bun"]:
			_copy_slot_state(bun_slots[i + 1], bun_slots[i])
			_clear_single_slot(bun_slots[i + 1])

func reset_station() -> void:
	for i in range(grill_slots.size()):
		grill_slots[i]["active"] = false
		grill_slots[i]["progress"] = 0.0
		grill_slots[i]["chime_played"] = false
		if i < grill_sausages.size() and not grill_sausages[i].is_empty():
			grill_sausages[i]["root"].visible = false
	AudioManager.set_sizzle_active(false)
	for slot in bun_slots:
		_clear_single_slot(slot)
	_clear_single_slot(served_plate_slot)
	selected_bun_index = -1
	_update_selected_bun_visual()
	status_feedback_msg = ""
	_emit_state()

func _emit_state() -> void:
	var active_grill_count := 0
	var primary_prog := 0.0
	for s in grill_slots:
		if s["active"]:
			active_grill_count += 1
			primary_prog = maxf(primary_prog, float(s["progress"]))
			
	var buns: Array[Dictionary] = []
	for i in range(bun_slots.size()):
		var b: Dictionary = bun_slots[i]
		if b["has_bun"]:
			buns.append({
				"slot": i,
				"type": b["bun_type"],
				"toasted": b["toasted"],
				"has_sausage": float(b["sausage_doneness"]) >= 0.0,
				"extras": b["sauces"] + b["garnishes"],
				"selected": i == selected_bun_index
			})
	
	# Point out which open order the selected hot dog suits best
	var suits := -1
	if selected_bun_index != -1 and not (bun_slots[selected_bun_index]["sauces"] + bun_slots[selected_bun_index]["garnishes"]).is_empty():
		suits = int(GameManager.best_match(_build_of(bun_slots[selected_bun_index])).get("ticket", {}).get("id", -1))
	
	cooking_state_updated.emit({
		"active_grill_count": active_grill_count,
		"grill_capacity": GameManager.grill_capacity,
		"cooking_progress": primary_prog,
		"max_buns": MAX_BUN_SLOTS,
		"buns": buns,
		"feedback_msg": status_feedback_msg,
		"suits_ticket": suits
	})
