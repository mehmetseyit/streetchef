extends Node3D
## Assembles the street from the Blender models (assets/models, sources in art/) and drives the
## crowd, the time of day, the day's event and the clouds. Geometry, layout and static colliders all live in
## town.blend / cart.blend.

const ModelLibrary = preload("res://scripts/world/model_library.gd")
const Crowd = preload("res://scripts/ai/crowd.gd")
const DayCycle = preload("res://scripts/world/day_cycle.gd")
const Show = preload("res://scripts/world/show.gd")
const StreetEvent = preload("res://scripts/world/street_event.gd")

const CHEF_SPOT := Vector3(-0.12, 0.0, -1.32)
const CAM_POS := Vector3(3.05, 2.30, 4.85)
const CAM_TARGET := Vector3(-0.42, 1.30, -0.30)

const AWNING_COLORS := {"coral_stripe": "#E5533D", "mint_pastel": "#5B9E7D"}
const WOOD_COLORS := {"honey_oak": "#E2A05C", "dark_walnut": "#6E4630"}

var lantern_root: Node3D = null
var awning_material: BaseMaterial3D = null
var counter_material: BaseMaterial3D = null
var cloud_nodes: Array[Node3D] = []
var crowd: Node3D = null
var day_cycle: Node3D = null
var diorama_cam: Camera3D = null
var sway_time: float = 0.0

func _ready() -> void:
	day_cycle = DayCycle.new()
	add_child(day_cycle)
	setup_diorama_camera()
	build_town()
	build_cozy_cart()
	crowd = Crowd.new()
	crowd.name = "Crowd"
	add_child(crowd)
	crowd.build_navigation(self)
	var street_event := StreetEvent.new() # after the paths: the market's crates stand where nobody walks
	street_event.name = "StreetEvent"
	add_child(street_event)
	street_event.setup(day_cycle, get_node("Town"))
	var show := Show.new()
	show.name = "Show"
	add_child(show)
	if has_node("Player") and has_node("CookingStation"):
		show.setup(crowd, get_node("CookingStation"), get_node("Player"))
	GameManager.upgrades_changed.connect(_on_upgrades_changed)
	GameManager.state_changed.connect(_on_game_state_changed)
	_on_upgrades_changed()
	_on_game_state_changed(GameManager.current_state)
	crowd._on_state_changed(GameManager.current_state)

func _process(delta: float) -> void:
	sway_time += delta
	for i in cloud_nodes.size():
		var cl := cloud_nodes[i]
		cl.position.x += delta * (0.18 + float(i % 3) * 0.06)
		if cl.position.x > 38.0:
			cl.position.x = -38.0
	if diorama_cam and GameManager.current_state == GameManager.GameState.MAIN_MENU:
		diorama_cam.position = CAM_POS + Vector3(sin(sway_time * 0.35) * 0.06, cos(sway_time * 0.25) * 0.03, 0.0)
		diorama_cam.look_at(CAM_TARGET, Vector3.UP)

func setup_diorama_camera() -> void:
	diorama_cam = Camera3D.new()
	diorama_cam.name = "DioramaCamera"
	diorama_cam.fov = 40.0
	diorama_cam.far = 80.0
	diorama_cam.position = CAM_POS
	add_child(diorama_cam)
	diorama_cam.look_at(CAM_TARGET, Vector3.UP)

func _on_game_state_changed(new_state: GameManager.GameState) -> void:
	if not diorama_cam:
		return
	var player_node := get_node_or_null("Player") as Node3D
	if new_state == GameManager.GameState.MAIN_MENU:
		diorama_cam.make_current()
		if player_node:
			player_node.global_position = CHEF_SPOT
			player_node.rotation_degrees = Vector3(0.0, 8.0, 0.0)
	elif new_state == GameManager.GameState.GAMEPLAY_ROAM and not GameManager.is_cooking_station_active:
		if player_node:
			if player_node.global_position.distance_to(CHEF_SPOT) < 0.5:
				player_node.global_position = Vector3(0.0, 0.05, -1.55)
				player_node.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			if player_node.has_node("SpringArm3D/Camera3D"):
				var p_cam: Camera3D = player_node.get_node("SpringArm3D/Camera3D")
				p_cam.make_current()

func build_town() -> void:
	var town := ModelLibrary.instantiate("town")
	town.name = "Town"
	add_child(town)
	for mi: MeshInstance3D in town.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("Cloud"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cloud_nodes.append(mi)
		elif n.begins_with("Lamp"):
			day_cycle.add_lamp(mi.global_position + Vector3(0.0, 2.95, 0.0))
		elif n in ["Sidewalk", "Cobbles", "Kerbs"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func build_cozy_cart() -> void:
	var cart := ModelLibrary.instantiate("cart")
	cart.name = "CozyCartVisuals"
	cart.position = Vector3(0.0, 0.0, -0.2)
	add_child(cart)

	# Upgradable parts get their own material copy so only they change colour.
	awning_material = ModelLibrary.material("TintA").duplicate()
	(cart.find_child("AwningStripes") as MeshInstance3D).material_override = awning_material
	counter_material = ModelLibrary.material("TintWood").duplicate()
	(cart.find_child("Counter") as MeshInstance3D).material_override = counter_material
	lantern_root = cart.find_child("Lanterns")

	var cart_light := OmniLight3D.new()
	cart_light.position = Vector3(0.0, 2.0, 0.05)
	cart_light.light_color = Color.from_string("#FFDDA8", Color.WHEAT)
	cart_light.light_energy = 0.9
	cart_light.light_specular = 0.0
	cart_light.omni_range = 2.8
	cart.add_child(cart_light)
	day_cycle.add_lamp(Vector3(0.0, 2.35, 0.75), 1.6, 3.2)

func _on_upgrades_changed() -> void:
	if lantern_root:
		lantern_root.visible = GameManager.has_lanterns
	if awning_material:
		awning_material.albedo_color = Color(String(AWNING_COLORS.get(GameManager.active_awning_skin, AWNING_COLORS["coral_stripe"])))
	if counter_material:
		counter_material.albedo_color = Color(String(WOOD_COLORS.get(GameManager.active_wood_finish, WOOD_COLORS["honey_oak"])))
