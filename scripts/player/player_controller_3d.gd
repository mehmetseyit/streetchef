extends CharacterBody3D

const CharacterRig = preload("res://scripts/world/character_rig.gd")
const Wardrobe = preload("res://scripts/world/wardrobe.gd")

@export var speed: float = 4.5
@export var acceleration: float = 12.0
@export var mouse_sensitivity: float = 0.0025

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D
@onready var interaction_ray: RayCast3D = $InteractionRay

var is_interacting: bool = false
var chef_visual: Node3D = null

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	# The chef body is only shown in the main-menu diorama; gameplay is first-person.
	chef_visual = Node3D.new()
	chef_visual.name = "ChefVisual"
	add_child(chef_visual)
	CharacterRig.create(chef_visual, _chef_look()).cooking = true
	GameManager.state_changed.connect(_on_state_changed)
	_on_state_changed(GameManager.current_state)

func _chef_look() -> Dictionary:
	var look: Dictionary = Wardrobe.dress({"style": "chef", "beard": "moustache", "hair": {"m": "short"}, "bodies": "average"}, "m")["look"]
	# Always the same face: broad, friendly, a proud nose
	look["shape"] = {"male": 1.0, "m_soft": 0.4, "m_belly": 0.45, "nose_long": 0.3, "nose_hump": 0.4, "jaw_wide": 0.3, "face_fat": 0.25, "eyes_big": 0.3, "cheekbones": 0.2}
	look["parts"] = Array(look["parts"]).map(func(part: String) -> String: return "hair_short_hat" if part.begins_with("hair_") else part)
	look["colors"]["skin"] = "#DDA683"
	look["colors"]["hair"] = "#2E2019"
	look["height"] = 1.0
	look["eye_color"] = "#5A3820"
	look["face"] = {"lips": 0.05, "liner": 0.1, "blush": 0.4, "brows": 1.0, "stubble": 0.3, "age": 0.35}
	look["moves"] = {"walk": "walk_neutral", "idle": "idle_neutral", "talk": ["talk_a"], "cheer": 0.6}
	return look

func _on_state_changed(new_state: GameManager.GameState) -> void:
	if chef_visual:
		chef_visual.visible = (new_state == GameManager.GameState.MAIN_MENU)
	if new_state == GameManager.GameState.GAMEPLAY_ROAM:
		spring_arm.rotation = Vector3.ZERO

func _unhandled_input(event: InputEvent) -> void:
	if GameManager.current_state == GameManager.GameState.GAMEPLAY_ROAM or GameManager.current_state == GameManager.GameState.PAUSED:
		if event.is_action_pressed("cancel") and not is_interacting:
			GameManager.toggle_pause()
			return
	
	if is_interacting or GameManager.current_state != GameManager.GameState.GAMEPLAY_ROAM:
		return
		
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var sens := mouse_sensitivity * GameManager.mouse_sensitivity_scale
		rotate_y(-event.relative.x * sens)
		spring_arm.rotate_x(-event.relative.y * sens)
		spring_arm.rotation.x = clampf(spring_arm.rotation.x, deg_to_rad(-80.0), deg_to_rad(80.0))
	elif event is InputEventMouseButton and event.pressed and not is_interacting:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _physics_process(delta: float) -> void:
	if GameManager.current_state == GameManager.GameState.MAIN_MENU:
		return
		
	if is_interacting or GameManager.current_state != GameManager.GameState.GAMEPLAY_ROAM:
		velocity = Vector3.ZERO # at the grill nobody moves the chef
		return
	
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	
	var input_dir := Vector2.ZERO
	if Input.is_action_pressed("move_forward"): input_dir.y -= 1.0
	if Input.is_action_pressed("move_backward"): input_dir.y += 1.0
	if Input.is_action_pressed("move_left"): input_dir.x -= 1.0
	if Input.is_action_pressed("move_right"): input_dir.x += 1.0
	input_dir = input_dir.normalized()
	
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	if direction != Vector3.ZERO:
		velocity.x = lerpf(velocity.x, direction.x * speed, acceleration * delta)
		velocity.z = lerpf(velocity.z, direction.z * speed, acceleration * delta)
	else:
		velocity.x = lerpf(velocity.x, 0.0, acceleration * delta)
		velocity.z = lerpf(velocity.z, 0.0, acceleration * delta)
	
	move_and_slide()
	
	if Input.is_action_just_pressed("interact"):
		try_interact()

func try_interact() -> void:
	if interaction_ray.is_colliding():
		var target := interaction_ray.get_collider()
		if target and target.has_method("interact"):
			target.interact(self)
			return
	var station := get_tree().get_first_node_in_group("CookingStation") as Node3D
	if station and global_position.distance_to(station.global_position) <= 3.2:
		if station.has_method("interact"):
			station.interact(self)

func set_interacting_state(state: bool) -> void:
	is_interacting = state
	if is_interacting:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif GameManager.current_state == GameManager.GameState.GAMEPLAY_ROAM:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
