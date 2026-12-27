extends Node3D
## Assembles the street from the Blender models (assets/models, sources in art/) and drives the
## few things that move: customers, passers-by and clouds. Geometry, layout and static
## colliders all live in town.blend / cart.blend.

const ModelLibrary = preload("res://scripts/world/model_library.gd")
const CharacterRig = preload("res://scripts/world/character_rig.gd")

const CHEF_SPOT := Vector3(-0.12, 0.0, -1.32)
const CAM_POS := Vector3(3.05, 2.30, 4.85)
const CAM_TARGET := Vector3(-0.42, 1.30, -0.30)

const AWNING_COLORS := {"coral_stripe": "#E5533D", "mint_pastel": "#5B9E7D"}
const WOOD_COLORS := {"honey_oak": "#E2A05C", "dark_walnut": "#6E4630"}

var lantern_root: Node3D = null
var awning_material: BaseMaterial3D = null
var counter_material: BaseMaterial3D = null
var cloud_nodes: Array[Node3D] = []
var strolling_pedestrians: Array[Dictionary] = []
var diorama_cam: Camera3D = null
var sway_time: float = 0.0

func _ready() -> void:
	setup_lighting()
	setup_diorama_camera()
	build_town()
	build_cozy_cart()
	build_ambient_pedestrians()
	GameManager.upgrades_changed.connect(_on_upgrades_changed)
	GameManager.state_changed.connect(_on_game_state_changed)
	_on_upgrades_changed()
	_on_game_state_changed(GameManager.current_state)
	spawn_customer()

func _process(delta: float) -> void:
	sway_time += delta
	for i in cloud_nodes.size():
		var cl := cloud_nodes[i]
		cl.position.x += delta * (0.18 + float(i % 3) * 0.06)
		if cl.position.x > 38.0:
			cl.position.x = -38.0
	for ped in strolling_pedestrians:
		_stroll(ped, delta)
	if diorama_cam and GameManager.current_state == GameManager.GameState.MAIN_MENU:
		diorama_cam.position = CAM_POS + Vector3(sin(sway_time * 0.35) * 0.06, cos(sway_time * 0.25) * 0.03, 0.0)
		diorama_cam.look_at(CAM_TARGET, Vector3.UP)

func _stroll(ped: Dictionary, delta: float) -> void:
	var node: Node3D = ped["node"]
	var axis: int = ped["axis"]
	node.position[axis] += float(ped["dir"]) * float(ped["speed"]) * delta
	if node.position[axis] > float(ped["max_b"]):
		ped["dir"] = -1.0
	elif node.position[axis] < float(ped["min_b"]):
		ped["dir"] = 1.0
	var heading := Vector3.ZERO
	heading[axis] = ped["dir"]
	node.rotation.y = lerp_angle(node.rotation.y, atan2(heading.x, heading.z), minf(1.0, delta * 6.0))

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

func setup_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, 22.0, 0.0)
	sun.light_color = Color.from_string("#FFE8C6", Color.WHITE)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	# The whole square is ~20 m across: spend the shadow map there, not on 100 m of nothing.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 24.0
	sun.directional_shadow_split_1 = 0.28
	add_child(sun)

func build_town() -> void:
	var town := ModelLibrary.instantiate("town")
	town.name = "Town"
	add_child(town)
	for mi: MeshInstance3D in town.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("Cloud"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cloud_nodes.append(mi)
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

func build_ambient_pedestrians() -> void:
	for cfg in [
		{"model": "ped_man", "pos": Vector3(-1.8, 0.0, 8.08), "axis": Vector3.AXIS_X, "dir": 1.0, "speed": 0.75, "min_b": -2.7, "max_b": 3.9},
		{"model": "ped_woman", "pos": Vector3(-2.66, 0.0, -5.0), "axis": Vector3.AXIS_Z, "dir": 1.0, "speed": 0.70, "min_b": -7.9, "max_b": 3.7}
	]:
		var node := Node3D.new()
		node.position = cfg["pos"]
		add_child(node)
		var rig := CharacterRig.create(node, cfg["model"])
		rig.walking = true
		rig.walk_speed = cfg["speed"]
		cfg["node"] = node
		strolling_pedestrians.append(cfg)

func _on_upgrades_changed() -> void:
	if lantern_root:
		lantern_root.visible = GameManager.has_lanterns
	if awning_material:
		awning_material.albedo_color = Color(String(AWNING_COLORS.get(GameManager.active_awning_skin, AWNING_COLORS["coral_stripe"])))
	if counter_material:
		counter_material.albedo_color = Color(String(WOOD_COLORS.get(GameManager.active_wood_finish, WOOD_COLORS["honey_oak"])))

func spawn_customer() -> void:
	var customer_scene := load("res://scenes/customer.tscn") as PackedScene
	if customer_scene:
		add_child(customer_scene.instantiate())
