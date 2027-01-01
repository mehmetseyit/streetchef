extends StaticBody3D
## The chef's counter in first person: a grill with a warm zone, a toaster, a board to put dishes together, everything
## that goes on them, and the drinks. Only what is on the menu stands here. What food is and how it cooks: food.gd.
## Left click does the next sensible thing; right click moves food to the warm zone or throws it away.

const Food = preload("res://scripts/core/food.gd")
const FoodArt = preload("res://scripts/world/food_art.gd")
const ProceduralAssets = preload("res://scripts/world/procedural_assets.gd")
const ModelLibrary = preload("res://scripts/world/model_library.gd")
const DIAL := preload("res://assets/materials/dial.gdshader")

# Countertop layout (station space, counter surface at y = 1.0755). +X is the chef's left.
const COUNTER_Y := 1.0755
const ITEM := 0.68                 ## food on the counter, compared with the models
const PAN := 0.55                  ## pans are made to fit their places
const GRILL_POS := Vector3(-0.31, 1.118, -0.01)
const FIRE_Y := 1.199              ## the middle of food lying there
const WARM_Y := 1.194
const PAN_LIFT := 0.005
const PLACE_X := [0.28, 0.168, 0.056, -0.056, -0.168, -0.28]
const WARM_X := [-0.411, -0.523, -0.635]
const ROW_Z := [-0.118, 0.118]
const COVER_X := -0.224
const BOARD_POS := Vector3(0.345, 1.0905, -0.01)
const BOARD_Y := 1.1375
const BOARD_X := [0.198, 0.066, -0.066, -0.198]
const TOASTER_POS := Vector3(0.50, COUNTER_Y, -0.355)
const TOASTER_Y := 1.184
const TOASTER_X := [0.125, 0.0, -0.125]
const CRATE_POS := {"breads": Vector3(0.90, COUNTER_Y, -0.33), "meat": Vector3(-0.86, COUNTER_Y, -0.40), "eggs": Vector3(-0.57, COUNTER_Y, -0.40)}
const CRATES := {"breads": "BreadCrate", "meat": "MeatBox", "eggs": "EggBox"}
const TOPPING_X := [0.70, 0.815, 0.93, 1.045]
const TOPPING_Z := [0.25, 0.115, -0.02]
const ONIONS := "caramelized_onion"
const ONION_SECONDS := 900.0       ## one big batch for the day
const BOTTLES_FROM := Vector3(0.29, COUNTER_Y, 0.415)
const BOTTLE_STEP := 0.094
const DRINK_X := {"tea": -0.33, "coffee": -0.53, "orange_juice": -0.73, "green_smoothie": -0.92}
const DRINK_Z := 0.415
const CUP_STEP := Vector3(0.075, 0.0, -0.085) ## where a full glass waits, from its machine
const PLATE_POS := Vector3(0.0, 1.084, 0.40)
const REACH := 62.0                ## pixels between the mouse and a thing
const STATION_FOV := 64.0          ## vertical, at 16:9
const EMPTY := {"main": "", "sides": [0.0, 0.0], "down": 0, "rang": [false, false]}

signal cooking_state_updated(state: Dictionary)
signal hover_changed(caption: String, screen_pos: Vector2) # empty caption = nothing hovered
signal picking(crate: String, kind: String, ids: Array) ## choose one of these, then call pick(); ids = [] closes it

@onready var station_camera: Camera3D = $StationCamera
@onready var grill_mesh: MeshInstance3D = $GrillMesh
@onready var board_mesh: MeshInstance3D = $CuttingBoardMesh
@onready var prompt_label: Label3D = $PromptLabel
@onready var steam_particles: CPUParticles3D = $SteamParticles

var current_player: Node3D = null
var is_active: bool = false
var default_cam_transform: Transform3D

var grill: Array[Dictionary] = []   ## EMPTY plus {pos, node, dial, sign}
var warm: Array[Dictionary] = []    ## {main, doneness, pos, node}
var toaster: Array[Dictionary] = [] ## {bread, left, pos, node, dial}
var board: Array[Dictionary] = []   ## {build, pos, node}
var machines: Dictionary = {}       ## drink -> {left, ready, pos, node, cup, dial}; left is -1 while nothing is being made
var onions: float = -1.0            ## seconds the batch has been on, -1 = not started
var selected: int = -1              ## place on the board

var fp_hands: Dictionary = {}
var hovered_action: Dictionary = {}
var status_feedback_msg: String = ""

var _targets: Array[Dictionary] = [] ## things that never move: {type, id, pos, node}
var _shelf: Node3D
var _cover: Node3D
var _selector: Node3D
var _arrow: Node3D
var _plate: Node3D
var _onion_mass: MeshInstance3D
var _onion_dial: MeshInstance3D
var _bottles: Dictionary = {}
var _plates_served: int = 0
var _clock: float = 0.0
var _next_report: float = 0.0
var _picking_for_toaster: bool = false

func _ready() -> void:
	prompt_label.text = "station.enter"
	prompt_label.pixel_size = 0.0032
	prompt_label.font_size = 22
	prompt_label.outline_size = 5
	prompt_label.position = Vector3(0.0, 1.38, -0.45)
	
	station_camera.position = Vector3(0.0, 1.86, -1.04)
	_fit_camera_to_screen()
	get_viewport().size_changed.connect(_fit_camera_to_screen)
	station_camera.look_at(to_global(Vector3(0.0, 1.28, 0.12)), Vector3.UP)
	default_cam_transform = station_camera.transform
	
	_setup_soft_steam()
	_build_places()
	_build_fp_hands()
	_stock_shelves()
	reset_station()
	
	GameManager.day_ended.connect(func(_s: Dictionary) -> void: exit_station())
	GameManager.state_changed.connect(_on_game_state_changed)
	GameManager.tickets_changed.connect(_emit_state)
	GameManager.upgrades_changed.connect(_stock_shelves)
	GameManager.day_started.connect(func(_day: int, _modifier: Dictionary) -> void:
		_stock_shelves()
		reset_station())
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
	steam_particles.position = GRILL_POS + Vector3(0.0, 0.10, 0.02)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.24, 0.24)
	qm.material = ProceduralAssets.create_soft_steam_material()
	steam_particles.mesh = qm

# --- building ---------------------------------------------------------------------------------------
func _food(object: String, pos: Vector3, size: float = 1.0, parent: Node3D = self) -> MeshInstance3D:
	var node := ModelLibrary.prop(parent, "food", object, pos)
	node.scale = Vector3.ONE * size
	return node

func _holder(pos: Vector3, size: float = ITEM, turn: float = 90.0) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	node.rotation_degrees.y = turn
	node.scale = Vector3.ONE * size
	add_child(node)
	return node

func _dial(pos: Vector3, size: float = 0.042) -> MeshInstance3D:
	var dial := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	dial.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = DIAL
	mat.render_priority = 2
	dial.material_override = mat
	dial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dial.position = pos
	dial.visible = false
	add_child(dial)
	return dial

func _build_places() -> void:
	grill_mesh.position = GRILL_POS
	grill_mesh.mesh = ModelLibrary.mesh("food", "Grill")
	_cover = _food("GrillCover", GRILL_POS + Vector3(COVER_X, 0, 0))
	board_mesh.position = BOARD_POS
	board_mesh.mesh = ModelLibrary.mesh("food", "Board")
	for column: float in PLACE_X: # the places under the cover come last
		for row: float in ROW_Z:
			var pos := Vector3(GRILL_POS.x + column, FIRE_Y, GRILL_POS.z + row)
			var sign := Label3D.new()
			sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sign.no_depth_test = true
			sign.render_priority = 4
			sign.outline_render_priority = 3
			sign.pixel_size = 0.0009
			sign.font_size = 30
			sign.position = pos + Vector3(0, 0.058, 0)
			add_child(sign)
			grill.append(EMPTY.duplicate(true).merged({"pos": pos, "node": _holder(pos), "dial": _dial(pos + Vector3(0, 0.058, 0)), "sign": sign}))
	for column: float in WARM_X:
		for row: float in ROW_Z:
			var pos := Vector3(GRILL_POS.x + column, WARM_Y, GRILL_POS.z + row)
			warm.append({"main": "", "doneness": 0.0, "pos": pos, "node": _holder(pos)})
	_food("Toaster", TOASTER_POS)
	for x: float in TOASTER_X:
		var pos := Vector3(TOASTER_POS.x + x, TOASTER_Y, TOASTER_POS.z)
		toaster.append({"bread": "", "left": 0.0, "pos": pos, "node": _holder(pos), "dial": _dial(pos + Vector3(0, 0.060, 0))})
	for x: float in BOARD_X:
		var pos := Vector3(BOARD_POS.x + x, BOARD_Y, BOARD_POS.z)
		board.append({"build": Food.new_build(), "pos": pos, "node": _holder(pos)})
	
	_selector = Node3D.new()
	add_child(_selector)
	ModelLibrary.prop(_selector, "kitchen", "SelectorFrame", Vector3(0.0, -0.028, 0.0), Vector3.ZERO, false).scale = Vector3(0.88, 1, 0.92)
	_arrow = ModelLibrary.prop(_selector, "kitchen", "SelectorArrow", Vector3(0.0, 0.10, 0.0), Vector3.ZERO, false)
	
	ModelLibrary.prop(self, "kitchen", "Plate", PLATE_POS).scale = Vector3.ONE * 0.86
	_plate = _holder(PLATE_POS + Vector3(0.0, 0.042, 0.0), ITEM, 0.0)

## Puts out what is on the menu.
func _stock_shelves() -> void:
	if _shelf:
		_shelf.queue_free()
	_shelf = Node3D.new()
	add_child(_shelf)
	_targets.clear()
	_bottles.clear()
	_cover.visible = GameManager.grill_capacity < grill.size()
	for crate: String in CRATES:
		if not _in_crate(crate).is_empty():
			_target("crate", crate, CRATE_POS[crate] + Vector3(0, 0.06, 0), _food(CRATES[crate], CRATE_POS[crate], 0.78, _shelf))
	_target("plate", "", PLATE_POS + Vector3(0, 0.03, 0))
	_target("toaster", "", TOASTER_POS + Vector3(0, 0.06, 0.15))
	var i := 0
	for id: String in Food.table("sauces"):
		if GameManager.menu["sauces"].has(id):
			var pos: Vector3 = BOTTLES_FROM + Vector3(BOTTLE_STEP * i, 0, 0)
			_bottles[id] = _food("Bottle_" + id, pos, 0.92, _shelf)
			_target("sauces", id, pos + Vector3(0, 0.09, 0))
			i += 1
	i = 0
	_onion_mass = null
	for id: String in Food.table("toppings"):
		if GameManager.menu["toppings"].has(id):
			var pos := Vector3(TOPPING_X[i % 4], COUNTER_Y, TOPPING_Z[i / 4])
			if id == ONIONS:
				_food("OnionPot", pos, ITEM, _shelf)
				_onion_mass = _food("OnionMass", pos, ITEM, _shelf)
				_onion_mass.set_instance_shader_parameter("raw_color", Color(3.0, 2.9, 2.6))
				if _onion_dial == null:
					_onion_dial = _dial(pos, 0.050)
				_onion_dial.position = pos + Vector3(0, 0.12, 0)
			else:
				_food("Box_" + id, pos, ITEM, _shelf)
			_target("toppings", id, pos + Vector3(0, 0.03, 0))
			i += 1
	for id: String in DRINK_X:
		if GameManager.menu["drinks"].has(id):
			var pos := Vector3(DRINK_X[id], COUNTER_Y, DRINK_Z)
			_food("Machine_" + id, pos, 0.90, _shelf)
			_target("drinks", id, pos + Vector3(0, 0.08, 0))
			if not machines.has(id):
				var cup := _holder(pos + CUP_STEP + Vector3(0, 0.047 * 0.72, 0), 0.72, 200.0)
				FoodArt.lay_out(cup, {"drink": id})
				cup.visible = false
				machines[id] = {"left": -1.0, "ready": false, "pos": pos, "cup": cup, "dial": _dial(pos + Vector3(0, 0.29, 0), 0.050)}
	_refresh_onions()

func _target(type: String, id: String, pos: Vector3, node: Node3D = null) -> void:
	_targets.append({"type": type, "id": id, "pos": pos, "node": node})

## What a crate holds: breads, meat, or the eggs, cheese and fruit for breakfast.
func _in_crate(crate: String) -> Array:
	if crate == "breads":
		return Food.table("breads").keys().filter(func(id: String) -> bool: return GameManager.menu["breads"].has(id))
	return Food.table("mains").keys().filter(func(id: String) -> bool: return GameManager.menu["mains"].has(id) and (Food.main(id).get("family", "") == "sausage") == (crate == "meat"))

func _build_fp_hands() -> void:
	var root := Node3D.new()
	add_child(root)
	var left := ModelLibrary.prop(root, "kitchen", "HandL", Vector3(0.14, 1.16, -0.50), Vector3(10.0, -14.0, 6.0), false)
	var right := ModelLibrary.prop(root, "kitchen", "HandR", Vector3(-0.16, 1.22, -0.44), Vector3(-2.0, 10.0, -4.0), false)
	for hand in [left, right]:
		hand.scale = Vector3.ONE * 0.86
	fp_hands = {"root": root, "left_hand": left, "right_hand": right, "left_rest": left.position, "right_rest": right.position}
	root.visible = false

# --- coming and going -------------------------------------------------------------------------------
func _on_game_state_changed(new_state: GameManager.GameState) -> void:
	if new_state == GameManager.GameState.MAIN_MENU: # a still life
		prompt_label.visible = false
		fp_hands["root"].visible = false
		hover_changed.emit("", Vector2.ZERO)
		picking.emit("", "", [])
		reset_station()
		for i in [0, 2, 4, 5]:
			_put_on_grill(i, "beef_frank", 0.95)
		for i in 2:
			board[i]["build"] = Food.new_build("classic").merged({"main": "beef_frank" if i == 0 else "", "doneness": 1.0, "sauces": ["mustard"] if i == 0 else []}, true)
			_refresh_board(i)
		steam_particles.emitting = true
	elif new_state == GameManager.GameState.GAMEPLAY_ROAM and not is_active:
		prompt_label.visible = true
		hover_changed.emit("", Vector2.ZERO)
		fp_hands["root"].visible = false
		_show_selection()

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
	
	fp_hands["root"].visible = true
	GameManager.is_cooking_station_active = true
	GameManager.change_state(GameManager.GameState.GAMEPLAY_COOKING)
	_show_selection()
	_emit_state()

## Out of the picture while the chef is seen from outside, and back again.
func leave_stage(gone: bool) -> void:
	fp_hands["root"].visible = not gone and is_active
	hover_changed.emit("", Vector2.ZERO)
	_show_selection()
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
	picking.emit("", "", [])
	fp_hands["root"].visible = false
	_show_selection()
	station_camera.transform = default_cam_transform
	if current_player:
		current_player.spring_arm.get_node("Camera3D").make_current()
		current_player.set_interacting_state(false)
		current_player = null
	GameManager.is_cooking_station_active = false
	if GameManager.current_state == GameManager.GameState.GAMEPLAY_COOKING:
		GameManager.change_state(GameManager.GameState.GAMEPLAY_ROAM)

func reset_station() -> void:
	for place in grill:
		_clear_place(place)
	for place in warm:
		place["main"] = ""
		_clear_node(place["node"])
	for place in toaster:
		place["bread"] = ""
		_clear_node(place["node"])
		place["dial"].visible = false
	for i in board.size():
		board[i]["build"] = Food.new_build()
		_refresh_board(i)
	for id: String in machines:
		machines[id]["left"] = -1.0
		machines[id]["ready"] = false
		machines[id]["cup"].visible = false
		machines[id]["dial"].visible = false
	_clear_node(_plate)
	# A day that goes on after a break: the onions were put on in the morning, and some sausages are waiting
	onions = -1.0
	if GameManager.day_part > 0 and GameManager.is_day_active:
		onions = GameManager.day_part * GameManager.PART_SECONDS
		var sausages: Array = GameManager.menu["mains"].filter(func(id: String) -> bool: return Food.main(id).get("family", "") == "sausage")
		for i in 4:
			_keep_warm(warm[i], sausages[i % sausages.size()], 1.0)
			_put_on_grill(i, sausages[(i + 4) % sausages.size()], 0.0)
			grill[i]["sides"] = [1.0, 0.25 * i]
			grill[i]["down"] = 1
			grill[i]["rang"] = [true, false]
	_refresh_onions()
	AudioManager.set_sizzle_active(false)
	selected = -1
	_picking_for_toaster = false
	status_feedback_msg = ""
	_show_selection()
	_tell_kitchen()
	_emit_state()

func _clear_node(node: Node3D) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

# --- mouse and keys ---------------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if not is_active or GameManager.show_running or GameManager.current_state != GameManager.GameState.GAMEPLAY_COOKING:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		picking.emit("", "", [])
		_update_hovered_object()
		if not hovered_action.is_empty():
			click(hovered_action, event.button_index == MOUSE_BUTTON_RIGHT)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F:
			serve()
		elif event.keycode == KEY_TAB:
			_select_next()

## Everything that can be clicked: {type, id or index, pos}
func targets() -> Array[Dictionary]:
	var list := _targets.duplicate()
	for i in GameManager.grill_capacity:
		list.append({"type": "grill", "index": i, "pos": grill[i]["pos"] + Vector3(0, 0.02, 0)})
	for i in warm.size():
		if warm[i]["main"]:
			list.append({"type": "warm", "index": i, "pos": warm[i]["pos"] + Vector3(0, 0.02, 0)})
	for i in toaster.size():
		list.append({"type": "toaster", "index": i, "pos": toaster[i]["pos"] + Vector3(0, 0.01, 0)})
	for i in board.size():
		if board[i]["build"]["bread"]:
			list.append({"type": "board", "index": i, "pos": board[i]["pos"] + Vector3(0, 0.02, 0)})
	return list

func _update_hovered_object() -> void:
	hovered_action = {}
	if not is_active or get_viewport().gui_get_hovered_control() != null: # answering a customer
		hover_changed.emit("", Vector2.ZERO)
		return
	var mouse := get_viewport().get_mouse_position()
	var nearest := REACH
	for target in targets():
		var at := to_global(target["pos"])
		if not station_camera.is_position_behind(at):
			var away := mouse.distance_to(station_camera.unproject_position(at))
			if away < nearest:
				nearest = away
				hovered_action = target
	if hovered_action.is_empty():
		hover_changed.emit("", Vector2.ZERO)
	else:
		hover_changed.emit(caption(hovered_action), station_camera.unproject_position(to_global(hovered_action["pos"] + Vector3(0.0, 0.14, 0.0))))

func _name(kind: String, id: String) -> String:
	return tr(Food.name_key(kind, id))

func caption(target: Dictionary) -> String:
	var id: String = target.get("id", "")
	var i: int = target.get("index", -1)
	match target["type"]:
		"crate": return tr("hover.crate." + id)
		"plate": return tr("hover.plate" if selected >= 0 else "hover.plate.empty")
		"sauces": return tr("hover.sauce").format({"name": _name("sauces", id)})
		"toppings":
			if id == ONIONS and onions < ONION_SECONDS:
				return tr("hover.onions") if onions < 0.0 else tr("hover.onions.cooking").format({"minutes": ceili((ONION_SECONDS - onions) / 60.0)})
			return tr("hover.topping").format({"name": _name("toppings", id)})
		"drinks":
			var machine: Dictionary = machines[id]
			return tr("hover.drink.ready" if machine["ready"] else "hover.drink.making" if machine["left"] >= 0.0 else "hover.drink").format({"name": _name("drinks", id)})
		"toaster":
			if i == -1 or toaster[i]["bread"].is_empty():
				return tr("hover.toaster")
			return tr("hover.toaster.ready" if toaster[i]["left"] <= 0.0 else "hover.toaster.busy").format({"name": _name("breads", toaster[i]["bread"]), "seconds": ceili(toaster[i]["left"])})
		"warm": return tr("hover.warm").format({"name": _name("mains", warm[i]["main"])})
		"board": return tr("hover.board.selected" if i == selected else "hover.board").format({"name": dish_name(board[i]["build"])})
		"grill":
			var place := grill[i]
			if place["main"].is_empty():
				return tr("hover.grill")
			var facts := {"name": _name("mains", place["main"]), "percent": roundi(minf(place["sides"][place["down"]], 1.0) * 100.0)}
			if _wants_flip(place):
				return tr("hover.grill.flip").format(facts)
			if place["sides"][place["down"]] < 0.85:
				return tr("hover.grill.cooking").format(facts)
			return tr("hover.grill." + Food.quality(_doneness(place))).format(facts)
	return ""

## "Sesame bun with Chicken", "Menemen" ...
func dish_name(build: Dictionary) -> String:
	if Food.bread(build["bread"]).get("plate", false):
		return _name("mains", build["main"])
	if build["main"].is_empty():
		return _name("breads", build["bread"])
	return tr("board.dish").format({"bread": _name("breads", build["bread"]), "main": _name("mains", build["main"])})

func click(target: Dictionary, right: bool = false) -> void:
	status_feedback_msg = ""
	var type: String = target["type"]
	var i: int = target.get("index", -1)
	_animate_hand_to(type in ["grill", "warm", "drinks"] or target.get("id", "") in ["meat", "eggs"], target["pos"])
	if right:
		match type:
			"grill": _set_aside(i)
			"warm": _clear_warm(i)
			"board": _throw_away(i)
	else:
		match type:
			"crate": _open_crate(target["id"])
			"grill": use_grill(i)
			"warm": use_warm(i)
			"toaster": use_toaster(i)
			"board":
				selected = i
				AudioManager.play_ui_click()
			"sauces", "toppings": add_extra(type, target["id"])
			"drinks": use_drink(target["id"])
			"plate": serve()
	_show_selection()
	_emit_state()

func _say(key: String, facts: Dictionary = {}) -> void:
	status_feedback_msg = tr(key).format(facts)

# --- crates -----------------------------------------------------------------------------------------
func _open_crate(crate: String, for_toaster: bool = false) -> void:
	_picking_for_toaster = for_toaster
	var ids := _in_crate(crate)
	if ids.size() == 1:
		pick(crate, ids[0])
	else:
		AudioManager.play_ui_click()
		picking.emit(crate, "breads" if crate == "breads" else "mains", ids)

func pick(crate: String, id: String) -> void:
	status_feedback_msg = ""
	if crate != "breads":
		take_main(id)
	elif _picking_for_toaster:
		_toast(id)
	else:
		take_bread(id)
	_show_selection()
	_emit_state()

func take_bread(id: String) -> bool:
	return _put_on_board(Food.new_build(id))

## From the crate to where it goes: the grill, or straight to the board when there is nothing to cook.
func take_main(id: String) -> bool:
	if not Food.main(id).has("seconds"):
		return _put_together(id, -1.0)
	for i in GameManager.grill_capacity:
		if grill[i]["main"].is_empty():
			_put_on_grill(i, id, 0.0)
			AudioManager.play_ui_click()
			return true
	_say("feedback.grill_full")
	return false

# --- grill and warm zone ----------------------------------------------------------------------------
func _put_on_grill(i: int, id: String, side: float) -> void:
	var place := grill[i]
	_clear_place(place)
	place["main"] = id
	place["sides"] = [side, side]
	place["rang"] = [side > 0.0, side > 0.0]
	_lay_main(place["node"], id, side, place["pos"])
	_tell_kitchen()

func _lay_main(node: Node3D, id: String, heat: float, pos: Vector3) -> void:
	_clear_node(node)
	var in_pan: bool = Food.main(id).get("pan", false)
	node.scale = Vector3.ONE * (PAN if in_pan else ITEM)
	node.position = pos + Vector3(0, PAN_LIFT if in_pan else 0.0, 0)
	node.rotation_degrees.x = 0.0
	if in_pan:
		ModelLibrary.prop(node, "food", "Bread_pan")
	FoodArt.add_main(node, id, 0.0, heat).name = "Main"

func _clear_place(place: Dictionary) -> void:
	place.merge(EMPTY.duplicate(true), true)
	_clear_node(place["node"])
	place["dial"].visible = false
	place["sign"].text = ""

func _doneness(place: Dictionary) -> float:
	return Food.doneness(place["main"], place["sides"])

func _wants_flip(place: Dictionary) -> bool:
	return Food.main(place["main"]).get("flip", false) and place["sides"][place["down"]] >= 0.85 and place["sides"][1 - place["down"]] < 0.5

func use_grill(i: int) -> void:
	var place := grill[i]
	if place["main"].is_empty(): # an empty place: what is there to cook?
		_open_crate("meat")
		return
	var id: String = place["main"]
	var down: int = place["down"]
	if place["sides"][down] < 0.5:
		_say("feedback.raw", {"name": _name("mains", id)})
	elif Food.main(id).get("flip", false) and place["sides"][1 - down] < 0.5:
		_flip(place)
	elif _put_together(id, _doneness(place), false):
		_clear_place(place)
		_tell_kitchen()
	elif _set_aside(i): # no bread waiting for it: it keeps in the warm zone
		_say("feedback.set_aside", {"name": _name("mains", id)})

func _flip(place: Dictionary) -> void:
	place["down"] = 1 - place["down"]
	# Up in the air, half a turn about its own middle, and down again
	var food: MeshInstance3D = place["node"].get_node("Main")
	var size := Basis.from_scale(FoodArt.main_scale(place["main"]))
	var middle: Vector3 = size * food.get_aabb().get_center()
	var from := 0.0 if place["down"] == 1 else PI
	food.create_tween().tween_method(func(t: float) -> void:
		var turn := Basis(Vector3.RIGHT, from + PI * t)
		food.transform = Transform3D(turn * size, middle - turn * middle + Vector3(0, sin(PI * t) * 0.13, 0)), 0.0, 1.0, 0.28)
	AudioManager.play_sauce_squirt()

## To the warm zone, or into the bin if it is burnt.
func _set_aside(i: int) -> bool:
	var place := grill[i]
	if place["main"].is_empty():
		return false
	var done := _doneness(place)
	if done > 1.8:
		_say("feedback.binned", {"name": _name("mains", place["main"])})
		_clear_place(place)
		_tell_kitchen()
		AudioManager.play_bun_open()
		return true
	if done < 0.85:
		_say("feedback.raw", {"name": _name("mains", place["main"])})
		return false
	for shelf in warm:
		if shelf["main"].is_empty():
			_keep_warm(shelf, place["main"], done)
			_clear_place(place)
			_tell_kitchen()
			AudioManager.play_bun_open()
			return true
	_say("feedback.warm_full")
	return false

func _keep_warm(shelf: Dictionary, id: String, done: float) -> void:
	shelf["main"] = id
	shelf["doneness"] = done
	_lay_main(shelf["node"], id, done, shelf["pos"])

func use_warm(i: int) -> void:
	if _put_together(warm[i]["main"], warm[i]["doneness"]):
		_clear_warm(i)

func _clear_warm(i: int) -> void:
	warm[i]["main"] = ""
	_clear_node(warm[i]["node"])
	_tell_kitchen()

## Lets customers see what there is, see crowd.gd.
func _tell_kitchen() -> void:
	var mains := {}
	for place in grill + warm:
		if place["main"]:
			mains[place["main"]] = mains.get(place["main"], 0) + 1
	GameManager.kitchen = {"mains": mains, "onions": onions >= ONION_SECONDS}

# --- toaster ----------------------------------------------------------------------------------------
func use_toaster(i: int) -> void:
	if i != -1 and toaster[i]["bread"]:
		if toaster[i]["left"] > 0.0:
			_say("feedback.toasting")
		elif _put_on_board(Food.new_build(toaster[i]["bread"]).merged({"toasted": true}, true)):
			toaster[i]["bread"] = ""
			_clear_node(toaster[i]["node"])
		return
	var build := _selected_build()
	if build.is_empty() or build["toasted"] or Food.bread(build["bread"]).get("plate", false) or build["main"] or build["sauces"] + build["toppings"]:
		_open_crate("breads", true)
	elif _toast(build["bread"]):
		_clear_board(selected)

func _toast(id: String) -> bool:
	for place in toaster:
		if place["bread"].is_empty():
			place["bread"] = id
			place["left"] = float(Food.bread(id)["seconds"])
			FoodArt.lay_out(place["node"], Food.new_build(id))
			AudioManager.play_bun_open()
			return true
	_say("feedback.toaster_full")
	return false

# --- board ------------------------------------------------------------------------------------------
func _selected_build() -> Dictionary:
	return board[selected]["build"] if selected != -1 else {}

func _put_on_board(build: Dictionary) -> bool:
	for i in board.size():
		if board[i]["build"]["bread"].is_empty():
			board[i]["build"] = build
			selected = i
			_refresh_board(i)
			_show_selection()
			AudioManager.play_bun_open()
			return true
	_say("feedback.board_full")
	return false

## Food comes on its own plate, or goes onto a bread that is waiting: one that makes an open order, the selected one, or any bun for a sausage.
func _put_together(id: String, done: float, explain: bool = true) -> bool:
	var plate: String = Food.main(id).get("on", "")
	if plate:
		return _put_on_board(Food.new_build(plate).merged({"main": id, "doneness": done}, true))
	var best := -1
	var best_value := -1.0
	for i in board.size():
		var build: Dictionary = board[i]["build"]
		if build["bread"].is_empty() or build["main"]:
			continue
		var value := float(GameManager.best_match(build.merged({"main": id, "doneness": done}, true)).get("score", 0.0))
		if value == 0.0 and not (Food.bread(build["bread"]).get("family", "") == "bun" and Food.main(id).get("family", "") == "sausage") and not (explain and i == selected):
			continue # halloumi does not go into somebody's omelette wrap, unless the chef insists
		if _meant_for_another(build, id) and not (explain and i == selected):
			continue # somebody's bun, already dressed, waiting for a different sausage
		value += 0.3 if i == selected else 0.0
		if value > best_value:
			best_value = value
			best = i
	if best == -1:
		if explain:
			_say("feedback.no_bread")
		return false
	board[best]["build"]["main"] = id
	board[best]["build"]["doneness"] = done
	selected = best
	_refresh_board(best)
	AudioManager.play_bun_open()
	return true

## Is this bread being made for an open order that wants something else in it than this?
func _meant_for_another(build: Dictionary, main: String) -> bool:
	if build["sauces"].is_empty() and build["toppings"].is_empty():
		return false
	var another := false
	for ticket in GameManager.tickets:
		for item: Dictionary in ticket["items"]:
			if item["done"] or item.get("bread", "") != build["bread"]:
				continue
			if build["sauces"].all(func(s: String) -> bool: return item["sauces"].has(s)) and build["toppings"].all(func(t: String) -> bool: return item["toppings"].has(t)):
				if item["main"] == main:
					return false
				another = true
	return another

func add_extra(kind: String, id: String) -> void:
	if id == ONIONS and onions < ONION_SECONDS:
		if onions < 0.0:
			onions = 0.0
			_refresh_onions()
			AudioManager.play_sauce_squirt()
			_say("feedback.onions_on")
		else:
			_say("feedback.onions")
		return
	if kind == "sauces":
		_animate_bottle_squirt(id)
	var build := _selected_build()
	if build.is_empty():
		_say("feedback.no_bread")
		return
	if not build[kind].has(id):
		build[kind].append(id)
	_refresh_board(selected)
	if kind == "sauces":
		AudioManager.play_sauce_squirt()
	else:
		AudioManager.play_bun_open()

func _refresh_board(i: int) -> void:
	var build: Dictionary = board[i]["build"]
	board[i]["node"].scale = Vector3.ONE * (PAN + 0.04 if build["bread"] in ["pan", "bowl", "cup"] else 0.62 if build["bread"] == "simit" else ITEM)
	FoodArt.lay_out(board[i]["node"], build)

func _clear_board(i: int) -> void:
	board[i]["build"] = Food.new_build()
	_refresh_board(i)
	if selected == i:
		selected = -1
		_select_next()

func _throw_away(i: int) -> void:
	_say("feedback.binned", {"name": dish_name(board[i]["build"])})
	_clear_board(i)
	AudioManager.play_bun_open()

func _select_next() -> void:
	for step in range(1, board.size() + 1):
		var i := posmod(selected + step, board.size())
		if board[i]["build"]["bread"]:
			selected = i
			break
	_show_selection()
	_emit_state()

func _show_selection() -> void:
	for i in board.size():
		board[i]["node"].position = board[i]["pos"] + Vector3(0, 0.006 if i == selected else 0.0, 0)
	_selector.visible = is_active and selected != -1 and not GameManager.show_running
	if selected != -1:
		_selector.position = board[selected]["pos"]

# --- onions and drinks ------------------------------------------------------------------------------
func _refresh_onions() -> void:
	if _onion_mass == null:
		if _onion_dial:
			_onion_dial.visible = false
		return
	var done := clampf(onions / ONION_SECONDS, 0.0, 1.0)
	_onion_mass.set_instance_shader_parameter("heat", done)
	_onion_dial.visible = onions >= 0.0 and done < 1.0
	_onion_dial.set_instance_shader_parameter("amount", done)

func use_drink(id: String) -> void:
	var machine: Dictionary = machines[id]
	if machine["ready"]:
		if GameManager.deliver({"drink": id})["ok"]:
			machine["ready"] = false
			machine["cup"].visible = false
		else:
			_say("feedback.no_drink", {"name": _name("drinks", id)})
	elif machine["left"] < 0.0:
		machine["left"] = float(Food.table("drinks")[id]["seconds"])
		machine["dial"].visible = true
		AudioManager.play_sauce_squirt()

# --- serving ----------------------------------------------------------------------------------------
func serve() -> void:
	status_feedback_msg = ""
	_animate_hand_to(false, PLATE_POS)
	if GameManager.tickets.is_empty():
		_say("feedback.no_order")
	elif selected == -1:
		_say("feedback.no_bread")
	else:
		var i := selected
		if GameManager.best_match(board[i]["build"]).is_empty(): # perhaps another one is ready
			for other in board.size():
				if board[other]["build"]["bread"] and float(GameManager.best_match(board[other]["build"]).get("score", 0.0)) >= 0.85:
					i = other
		var build: Dictionary = board[i]["build"]
		var result := GameManager.deliver(build)
		if result["ok"]:
			if result["quality"] == "golden":
				_flourish()
			_show_on_plate(build)
			_clear_board(i)
		elif build["main"].is_empty():
			_say("feedback.unfinished", {"name": dish_name(build)})
		else:
			_say("feedback.not_ordered", {"name": dish_name(build)})
	_show_selection()
	_emit_state()

## The customer takes the plate a moment later, unless something else has been served meanwhile.
func _show_on_plate(build: Dictionary) -> void:
	FoodArt.lay_out(_plate, build)
	_plates_served += 1
	var mine := _plates_served
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		if mine == _plates_served:
			_clear_node(_plate))

# --- hands ------------------------------------------------------------------------------------------
func _animate_hand_to(is_right_hand: bool, target: Vector3) -> void:
	var hand: Node3D = fp_hands["right_hand"] if is_right_hand else fp_hands["left_hand"]
	var rest: Vector3 = fp_hands["right_rest"] if is_right_hand else fp_hands["left_rest"]
	var tw := create_tween()
	tw.tween_property(hand, "position", rest.lerp(target + Vector3(0.0, 0.0, -0.14), 0.55), 0.11).set_trans(Tween.TRANS_SINE)
	tw.tween_property(hand, "position", rest, 0.16).set_trans(Tween.TRANS_SINE)

## A little twirl of the spatula after a perfect one.
func _flourish() -> void:
	var hand: Node3D = fp_hands["right_hand"]
	var tw := create_tween()
	tw.tween_property(hand, "rotation_degrees:z", -364.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: hand.rotation_degrees.z = -4.0)

func _animate_bottle_squirt(id: String) -> void:
	var bottle: Node3D = _bottles[id]
	var place: Vector3 = _targets.filter(func(t: Dictionary) -> bool: return t["type"] == "sauces" and t["id"] == id)[0]["pos"] - Vector3(0, 0.09, 0)
	var tw := bottle.create_tween()
	tw.tween_property(bottle, "position", place + Vector3(0.0, 0.12, -0.14), 0.12)
	tw.parallel().tween_property(bottle, "rotation_degrees:x", -55.0, 0.12)
	tw.tween_property(bottle, "position", place, 0.16)
	tw.parallel().tween_property(bottle, "rotation_degrees:x", 0.0, 0.16)

# --- time -------------------------------------------------------------------------------------------
func _process(delta: float) -> void:
	if GameManager.show_running: # the grill waits for the chef
		return
	_clock += delta
	if is_active:
		_update_hovered_object()
		_arrow.position.y = 0.10 + sin(_clock * 6.0) * 0.012
		if Input.is_action_just_pressed("cancel"):
			exit_station()
	if GameManager.is_day_active and GameManager.current_state in [GameManager.GameState.GAMEPLAY_ROAM, GameManager.GameState.GAMEPLAY_COOKING]:
		cook(delta)
	_next_report -= delta
	if is_active and _next_report <= 0.0:
		_next_report = 0.2
		_emit_state()

func cook(delta: float) -> void:
	var hottest := 0.0
	for place in grill:
		if place["main"]:
			hottest = maxf(hottest, _cook_place(place, delta))
	AudioManager.set_sizzle_active(hottest > 0.0, 0.9 + hottest * 0.25)
	steam_particles.emitting = hottest > 0.0
	for shelf in warm:
		if shelf["main"] and shelf["doneness"] < 1.5: # it dries out very slowly
			shelf["doneness"] += delta * 0.0008
	for place in toaster:
		place["dial"].visible = place["bread"] != "" and place["left"] > 0.0
		if place["bread"] and place["left"] > 0.0:
			place["left"] -= delta
			place["dial"].set_instance_shader_parameter("amount", 1.0 - place["left"] / float(Food.bread(place["bread"])["seconds"]))
			if place["left"] <= 0.0: # it keeps warm in there and cannot burn
				FoodArt.lay_out(place["node"], Food.new_build(place["bread"]).merged({"toasted": true}, true))
				AudioManager.play_golden_chime()
	for id: String in machines:
		var machine: Dictionary = machines[id]
		if machine["left"] >= 0.0:
			machine["left"] -= delta
			machine["dial"].set_instance_shader_parameter("amount", 1.0 - machine["left"] / float(Food.table("drinks")[id]["seconds"]))
			if machine["left"] < 0.0:
				machine["left"] = -1.0
				machine["ready"] = true
				machine["cup"].visible = true
				machine["dial"].visible = false
				AudioManager.play_golden_chime()
	if onions >= 0.0 and onions < ONION_SECONDS:
		onions = minf(ONION_SECONDS, onions + delta)
		_refresh_onions()
		if onions >= ONION_SECONDS:
			AudioManager.play_golden_chime()
			_tell_kitchen()

func _cook_place(place: Dictionary, delta: float) -> float:
	var id: String = place["main"]
	var down: int = place["down"]
	var before: float = place["sides"][down]
	var side := Food.cook(id, before, delta, GameManager.grill_heat_speed)
	place["sides"][down] = side
	if side > 1.8 and before <= 1.8: # burnt, and he knows it
		GameManager.temper.annoy(0.10)
	if side >= 0.85 and not place["rang"][down]:
		place["rang"][down] = true
		AudioManager.play_golden_chime()
	# What can be seen is the top: in a pan it cooks through, on the bars it is the other side
	var flips: bool = Food.main(id).get("flip", false)
	var heat: float = place["sides"][1 - down] if flips else side
	var node: MeshInstance3D = place["node"].get_node("Main")
	node.set_instance_shader_parameter("heat", maxf(heat, 0.25 * side))
	
	var dial: MeshInstance3D = place["dial"]
	dial.visible = is_active
	dial.set_instance_shader_parameter("amount", 1.0 if side >= 0.85 else side / 0.85)
	dial.set_instance_shader_parameter("tint", Color("#F2A13C") if side < 0.85 else Color("#6FCB5B") if side <= 1.15 else Color("#E8C23C") if side <= 1.5 else Color("#E5432F"))
	var mark := ""
	if is_active and side >= 0.85:
		mark = "🔄" if _wants_flip(place) else "💨" if side > 1.8 else "✓"
	place["sign"].text = mark
	return side

func _emit_state() -> void:
	var dishes: Array[Dictionary] = []
	for i in board.size():
		if board[i]["build"]["bread"]:
			dishes.append({"build": board[i]["build"], "selected": i == selected})
	# Point out which open order the selected dish suits best
	var suits := -1
	if selected != -1:
		var build := _selected_build()
		if build["main"] or build["sauces"] + build["toppings"]:
			suits = int(GameManager.best_match(build).get("ticket", {}).get("id", -1))
	var busy := grill.filter(func(place: Dictionary) -> bool: return place["main"] != "")
	cooking_state_updated.emit({
		"grill": busy.size(),
		"grill_capacity": GameManager.grill_capacity,
		"done": busy.filter(func(place: Dictionary) -> bool: return _doneness(place) >= 0.85).size(),
		"flip": busy.filter(_wants_flip).size(),
		"warm": warm.filter(func(place: Dictionary) -> bool: return place["main"] != "").size(),
		"warm_capacity": warm.size(),
		"board": dishes,
		"board_capacity": board.size(),
		"feedback_msg": status_feedback_msg,
		"suits_ticket": suits
	})
