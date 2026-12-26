extends CharacterBody3D

const ProceduralAssets = preload("res://scripts/world/procedural_assets.gd")

@onready var order_bubble: Label3D = $OrderBubble
@export var stand_position: Vector3 = Vector3(0.0, 0.0, 1.72)

var archetype_data: Dictionary = {}
var rig_parts: Dictionary = {}
var is_walking: bool = false
var walk_time: float = 0.0
var has_ordered: bool = false
var speech_card: MeshInstance3D = null

func _ready() -> void:
	order_bubble.text = ""
	order_bubble.visible = false
	order_bubble.pixel_size = 0.0024
	order_bubble.font_size = 20
	order_bubble.outline_size = 5
	order_bubble.position = Vector3(0.34, 1.42, 0.05)
	
	# Graphical Hot Dog Speech Bubble Card (matching Reference Images 1 & 2)
	speech_card = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.46, 0.46)
	speech_card.mesh = qm
	speech_card.position = Vector3(0.34, 1.72, 0.0)
	speech_card.visible = false
	add_child(speech_card)
	
	_pick_archetype()
	GameManager.state_changed.connect(_on_game_state_changed)
	spawn_and_approach()

func _on_game_state_changed(_new_state: GameManager.GameState) -> void:
	if has_ordered:
		order_bubble.visible = true
		if speech_card:
			speech_card.visible = true

func _process(delta: float) -> void:
	if rig_parts.is_empty():
		return
	# Keep speech bubble facing the active camera smoothly
	if speech_card and speech_card.visible:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var target_pos := cam.global_position
			target_pos.y = speech_card.global_position.y
			speech_card.look_at(target_pos, Vector3.UP)
			speech_card.rotate_y(PI)
	if is_walking:
		walk_time += delta * 8.5
		rig_parts["left_leg"].rotation.x = sin(walk_time) * 0.45
		rig_parts["right_leg"].rotation.x = -sin(walk_time) * 0.45
		rig_parts["left_arm"].rotation.x = -sin(walk_time) * 0.32
		rig_parts["right_arm"].rotation.x = sin(walk_time) * 0.32
		rig_parts["rig"].position.y = absf(sin(walk_time)) * 0.035
	else:
		walk_time += delta * 2.0
		rig_parts["left_leg"].rotation.x = lerpf(rig_parts["left_leg"].rotation.x, 0.0, 8.0 * delta)
		rig_parts["right_leg"].rotation.x = lerpf(rig_parts["right_leg"].rotation.x, 0.0, 8.0 * delta)
		rig_parts["left_arm"].rotation.x = lerpf(rig_parts["left_arm"].rotation.x, 0.0, 8.0 * delta)
		rig_parts["right_arm"].rotation.x = lerpf(rig_parts["right_arm"].rotation.x, 0.0, 8.0 * delta)
		rig_parts["rig"].position.y = 0.0
		rig_parts["head"].rotation.y = sin(walk_time) * 0.08

func _pick_archetype() -> void:
	var has_gourmet := GameManager.unlocked_sauces.has("mayo")
	var archetypes := [
		{
			"name": "Sırt Çantalı Gezgin",
			"multiplier": 1.35,
			"sauces": ["mustard", "ketchup"],
			"garnishes": ["pickles"] if not has_gourmet else ["pickles", "caramelized_onion"],
			"short_tag": "Hardal + Ketçap + Turşu" if not has_gourmet else "Hardal + Ketçap + Turşu + Soğan",
			"order_text": "🎒 Gezgin: 🌭 Klasik Sosisli (Hardal + Ketçap + Turşu)",
			"char_cfg": {
				"skin": "#E6A67C",
				"hair": "#4E301B",
				"shirt": "#D97824",
				"outer": "#D97824",
				"pants": "#344E68",
				"shoes": "#5C3820",
				"has_beard": true,
				"has_jacket": false,
				"has_backpack": true,
				"has_sleeping_roll": true,
				"pack_col": "#9C6E44"
			}
		},
		{
			"name": "Meşgul İş İnsanı",
			"multiplier": 1.15,
			"sauces": ["mustard"],
			"garnishes": [],
			"short_tag": "Sadece Hardal",
			"order_text": "💼 İş İnsanı: 🌭 Klasik Sosisli (Sadece Hardal)",
			"char_cfg": {
				"skin": "#DF9B72",
				"hair": "#2E1D12",
				"shirt": "#F2EFE9",
				"outer": "#3B4254",
				"pants": "#2E3442",
				"shoes": "#261A12",
				"has_beard": true,
				"has_jacket": true,
				"has_briefcase": true
			}
		},
		{
			"name": "Cömert Turist",
			"multiplier": 1.65,
			"sauces": ["mustard", "ketchup", "mayo"] if has_gourmet else ["mustard", "ketchup"],
			"garnishes": ["pickles", "caramelized_onion"] if has_gourmet else ["pickles"],
			"short_tag": "Hardal + Ketçap + Mayo + Turşu" if has_gourmet else "Hardal + Ketçap + Turşu",
			"order_text": "📸 Cömert Turist: 🌭 Gurme Sosisli (Hardal, Ketçap, Turşu)",
			"char_cfg": {
				"skin": "#F0B490",
				"hair": "#6E4224",
				"shirt": "#E05A47",
				"outer": "#E05A47",
				"pants": "#D8B888",
				"shoes": "#7A482A",
				"has_straw_hat": true,
				"has_jacket": false
			}
		},
		{
			"name": "Üniversiteli Öğrenci",
			"multiplier": 1.25,
			"sauces": ["mustard", "bbq"] if has_gourmet else ["mustard", "ketchup"],
			"garnishes": ["pickles"],
			"short_tag": "Hardal + BBQ + Turşu" if has_gourmet else "Hardal + Ketçap + Turşu",
			"order_text": "🎒 Öğrenci: 🌭 Bol Soslu Sosisli (Hardal + Ketçap + Turşu)",
			"char_cfg": {
				"skin": "#C68658",
				"hair": "#3B2314",
				"shirt": "#EDEAE4",
				"outer": "#8C8275",
				"pants": "#35526E",
				"shoes": "#2B2B2B",
				"long_hair": true,
				"has_jacket": true,
				"has_backpack": true,
				"pack_col": "#8A5A36"
			}
		}
	]
	# First customer defaults to the iconic Backpacker from Reference Image 2!
	if GameManager.total_customers_served == 0 and GameManager.daily_served_count == 0:
		archetype_data = archetypes[0]
	else:
		archetype_data = archetypes[randi() % archetypes.size()]
	rig_parts = ProceduralAssets.build_stylized_character(self, archetype_data["char_cfg"])
	if speech_card:
		speech_card.material_override = ProceduralAssets.create_customer_speech_bubble_material(
			archetype_data["sauces"],
			archetype_data["garnishes"]
		)

func spawn_and_approach() -> void:
	global_position = Vector3(-1.35, 0.0, 5.4)
	rotation_degrees.y = 165.0
	is_walking = true
	has_ordered = false
	var tween := create_tween()
	tween.tween_property(self, "global_position", stand_position, 2.2).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(make_order)

func make_order() -> void:
	is_walking = false
	has_ordered = true
	rotation_degrees.y = 180.0 # Face the Chef & Cart (-Z)
	var order := {
		"requires_bun": true,
		"sauces": archetype_data["sauces"],
		"garnishes": archetype_data["garnishes"],
		"archetype_multiplier": archetype_data["multiplier"],
		"archetype_name": archetype_data["name"],
		"order_text": archetype_data["order_text"]
	}
	order_bubble.text = archetype_data["short_tag"]
	order_bubble.visible = true
	if speech_card:
		speech_card.visible = true
	GameManager.register_order(order)
	if not GameManager.order_served.is_connected(_on_order_served):
		GameManager.order_served.connect(_on_order_served)

func _on_order_served(is_correct: bool, tip: float, quality_label: String) -> void:
	if GameManager.order_served.is_connected(_on_order_served):
		GameManager.order_served.disconnect(_on_order_served)
	if is_correct:
		order_bubble.text = "😋 %s\n+$%.2f Bahşiş!" % [quality_label, tip]
	else:
		order_bubble.text = "😐 Sosis çiğ / eksik!"
	
	var timer := get_tree().create_timer(2.2)
	timer.timeout.connect(leave)

func leave() -> void:
	has_ordered = false
	order_bubble.visible = false
	if speech_card:
		speech_card.visible = false
	var station := get_tree().get_first_node_in_group("CookingStation")
	if station and station.has_method("clear_served_plate"):
		station.clear_served_plate()
	is_walking = true
	rotation_degrees.y = 15.0
	var tween := create_tween()
	tween.tween_property(self, "global_position", Vector3(1.45, 0.0, 6.2), 2.4)
	tween.tween_callback(func():
		var parent := get_parent()
		queue_free()
		if parent and parent.has_method("spawn_customer"):
			parent.call_deferred("spawn_customer")
	)
