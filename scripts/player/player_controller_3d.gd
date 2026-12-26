extends CharacterBody3D

const ProceduralAssets = preload("res://scripts/world/procedural_assets.gd")

@export var speed: float = 4.5
@export var acceleration: float = 12.0
@export var mouse_sensitivity: float = 0.0025

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D
@onready var interaction_ray: RayCast3D = $InteractionRay

var is_interacting: bool = false
var rig_parts: Dictionary = {}
var anim_time: float = 0.0
var chef_visual: Node3D = null

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	# The chef body is only shown in the main-menu diorama; gameplay is first-person.
	chef_visual = Node3D.new()
	chef_visual.name = "ChefVisual"
	add_child(chef_visual)
	rig_parts = ProceduralAssets.build_stylized_character(chef_visual, {
		"is_chef": true,
		"has_beard": true,
		"skin": "#EA9E70",
		"hair": "#3B2516",
		"shirt": "#247A73",
		"outer": "#FAF6EE",
		"pants": "#3D352E",
		"shoes": "#261E1A"
	})
	_pose_chef_at_counter(true)
	GameManager.state_changed.connect(_on_state_changed)
	_on_state_changed(GameManager.current_state)

func _on_state_changed(new_state: GameManager.GameState) -> void:
	if chef_visual:
		chef_visual.visible = (new_state == GameManager.GameState.MAIN_MENU)
	if new_state == GameManager.GameState.GAMEPLAY_ROAM:
		spring_arm.rotation = Vector3.ZERO

func _pose_chef_at_counter(at_counter: bool) -> void:
	if rig_parts.is_empty():
		return
	var l_arm: Node3D = rig_parts["left_arm"]
	var r_arm: Node3D = rig_parts["right_arm"]
	if at_counter:
		l_arm.rotation_degrees = Vector3(-42.0, 15.0, 12.0)
		r_arm.rotation_degrees = Vector3(-48.0, -18.0, -12.0)
	else:
		l_arm.rotation_degrees = Vector3.ZERO
		r_arm.rotation_degrees = Vector3.ZERO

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
		_pose_chef_at_counter(true)
		if not rig_parts.is_empty():
			anim_time += delta
			rig_parts["head"].rotation.y = sin(anim_time * 1.5) * 0.12
			rig_parts["right_arm"].rotation_degrees.x = -48.0 + sin(anim_time * 4.0) * 6.0
		return
		
	if is_interacting or GameManager.current_state != GameManager.GameState.GAMEPLAY_ROAM:
		velocity = Vector3.ZERO
		move_and_slide()
		_pose_chef_at_counter(true)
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
		anim_time += delta * 9.0
		if not rig_parts.is_empty():
			rig_parts["left_leg"].rotation.x = sin(anim_time) * 0.45
			rig_parts["right_leg"].rotation.x = -sin(anim_time) * 0.45
			rig_parts["left_arm"].rotation.x = -sin(anim_time) * 0.35
			rig_parts["right_arm"].rotation.x = sin(anim_time) * 0.35
	else:
		velocity.x = lerpf(velocity.x, 0.0, acceleration * delta)
		velocity.z = lerpf(velocity.z, 0.0, acceleration * delta)
		if not rig_parts.is_empty():
			rig_parts["left_leg"].rotation.x = lerpf(rig_parts["left_leg"].rotation.x, 0.0, 10.0 * delta)
			rig_parts["right_leg"].rotation.x = lerpf(rig_parts["right_leg"].rotation.x, 0.0, 10.0 * delta)
			_pose_chef_at_counter(false)
	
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
