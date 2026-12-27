extends CharacterBody3D

const ProceduralAssets = preload("res://scripts/world/procedural_assets.gd")
const CharacterRig = preload("res://scripts/world/character_rig.gd")

# Customers step out of the bakery and leave through the cafe (both have open doorways).
const ENTRY_DOOR := Vector3(-3.75, 0.0, 1.55)
const EXIT_DOOR := Vector3(4.95, 0.0, 1.33)

@onready var order_bubble: Label3D = $OrderBubble
@export var stand_position: Vector3 = Vector3(0.0, 0.0, 1.72)

var archetype_data: Dictionary = {}
var rig: Node3D = null
var has_ordered: bool = false
var speech_card: MeshInstance3D = null

func _ready() -> void:
	order_bubble.text = ""
	order_bubble.visible = false
	order_bubble.pixel_size = 0.0024
	order_bubble.font_size = 20
	order_bubble.outline_size = 5
	order_bubble.position = Vector3(0.95, 1.36, 0.05)
	
	# Graphical Hot Dog Speech Bubble Card (matching Reference Images 1 & 2)
	speech_card = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.46, 0.46)
	speech_card.mesh = qm
	speech_card.position = Vector3(0.90, 1.67, 0.0)
	speech_card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	speech_card.visible = false
	add_child(speech_card)
	
	_pick_archetype()
	GameManager.state_changed.connect(_on_game_state_changed)
	spawn_and_approach()

func _on_game_state_changed(new_state: GameManager.GameState) -> void:
	if has_ordered:
		order_bubble.visible = new_state != GameManager.GameState.MAIN_MENU
		if speech_card:
			speech_card.visible = true

func _process(_delta: float) -> void:
	# Keep speech bubble facing the active camera smoothly
	if speech_card and speech_card.visible:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var target_pos := cam.global_position
			target_pos.y = speech_card.global_position.y
			speech_card.look_at(target_pos, Vector3.UP)
			speech_card.rotate_y(PI)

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
			"model": "traveler"
		},
		{
			"name": "Meşgul İş İnsanı",
			"multiplier": 1.15,
			"sauces": ["mustard"],
			"garnishes": [],
			"short_tag": "Sadece Hardal",
			"order_text": "💼 İş İnsanı: 🌭 Klasik Sosisli (Sadece Hardal)",
			"model": "businessman"
		},
		{
			"name": "Cömert Turist",
			"multiplier": 1.65,
			"sauces": ["mustard", "ketchup", "mayo"] if has_gourmet else ["mustard", "ketchup"],
			"garnishes": ["pickles", "caramelized_onion"] if has_gourmet else ["pickles"],
			"short_tag": "Hardal + Ketçap + Mayo + Turşu" if has_gourmet else "Hardal + Ketçap + Turşu",
			"order_text": "📸 Cömert Turist: 🌭 Gurme Sosisli (Hardal, Ketçap, Turşu)",
			"model": "tourist"
		},
		{
			"name": "Üniversiteli Öğrenci",
			"multiplier": 1.25,
			"sauces": ["mustard", "bbq"] if has_gourmet else ["mustard", "ketchup"],
			"garnishes": ["pickles"],
			"short_tag": "Hardal + BBQ + Turşu" if has_gourmet else "Hardal + Ketçap + Turşu",
			"order_text": "🎒 Öğrenci: 🌭 Bol Soslu Sosisli (Hardal + Ketçap + Turşu)",
			"model": "student"
		}
	]
	# First customer defaults to the iconic Backpacker from Reference Image 2!
	if GameManager.total_customers_served == 0 and GameManager.daily_served_count == 0:
		archetype_data = archetypes[0]
	else:
		archetype_data = archetypes[randi() % archetypes.size()]
	rig = CharacterRig.create(self, archetype_data["model"])
	if speech_card:
		speech_card.material_override = ProceduralAssets.create_customer_speech_bubble_material(
			archetype_data["sauces"],
			archetype_data["garnishes"]
		)

func _walk_to(target: Vector3, duration: float, on_arrival: Callable) -> void:
	var path := target - global_position
	rotation.y = atan2(path.x, path.z)
	rig.walking = true
	rig.walk_speed = path.length() / duration
	var tween := create_tween()
	tween.tween_property(self, "global_position", target, duration)
	tween.tween_callback(on_arrival)

func spawn_and_approach() -> void:
	global_position = ENTRY_DOOR
	has_ordered = false
	_walk_to(stand_position, 2.2, make_order)

func make_order() -> void:
	rig.walking = false
	has_ordered = true
	create_tween().tween_property(self, "rotation:y", PI, 0.25) # Face the Chef & Cart (-Z)
	var order := {
		"requires_bun": true,
		"sauces": archetype_data["sauces"],
		"garnishes": archetype_data["garnishes"],
		"archetype_multiplier": archetype_data["multiplier"],
		"archetype_name": archetype_data["name"],
		"order_text": archetype_data["order_text"]
	}
	order_bubble.text = archetype_data["short_tag"]
	order_bubble.visible = GameManager.current_state != GameManager.GameState.MAIN_MENU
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
	_walk_to(EXIT_DOOR, 2.4, func():
		var parent := get_parent()
		queue_free()
		if parent and parent.has_method("spawn_customer"):
			parent.call_deferred("spawn_customer")
	)
