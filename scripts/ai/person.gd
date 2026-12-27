extends Node3D
## One inhabitant of the street. Holds the body, the speech bubble and a walking path;
## crowd.gd decides where to go and moves everybody in a single loop.

const ProceduralAssets = preload("res://scripts/world/procedural_assets.gd")
const CharacterRig = preload("res://scripts/world/character_rig.gd")
const SLOT_COLORS := [Color("#6FC3E8"), Color("#F5B942"), Color("#8FD46A")]

var archetype: String = ""
var info: Dictionary = {}
var rig: Node3D = null

var path: PackedVector3Array = []
var path_index: int = 0
var speed: float = 1.3
var on_arrive: Callable
var facing: float = 0.0       ## heading to turn to while standing
var stuck_time: float = 0.0
var pause: float = 0.0        ## seconds left standing before the next errand
var errands: Array = []       ## [Vector3 place, float yaw] still to visit
var indoors: bool = true      ## passing through a doorway, where walls are ignored
var role: String = "stroller" ## stroller, queueing, ordering, served, leaving
var slot: int = -1            ## place at the counter
var ticket: Dictionary = {}

var _bubble: MeshInstance3D = null
var _label: Label3D = null

static func create(parent: Node3D, archetype_id: String, data: Dictionary) -> Node3D:
	var p: Node3D = (load("res://scripts/ai/person.gd") as GDScript).new()
	p.archetype = archetype_id
	p.info = data
	p.speed = randf_range(1.05, 1.45)
	parent.add_child(p)
	p.rig = CharacterRig.create(p, data["model"])
	# Solid for the chef only (layer 2), so nobody blocks clicks or the crowd's own steering
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = 2
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.2
	capsule.height = 1.6
	shape.shape = capsule
	shape.position.y = 0.8
	body.add_child(shape)
	p.add_child(body)
	return p

func is_walking() -> bool:
	return path_index < path.size()

func show_order(items: Array) -> void:
	if _bubble == null:
		_bubble = MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.36, 0.36)
		_bubble.mesh = quad
		_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bubble.position = Vector3(0.44, 1.66, 0.24) # beside the head, on the cart side
		add_child(_bubble)
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.render_priority = 3
		_label.outline_render_priority = 2
		_label.font_size = 40
		_label.outline_size = 14
		_label.pixel_size = 0.0026
		add_child(_label)
	var item: Dictionary = items.filter(func(i: Dictionary) -> bool: return not i["done"])[0]
	_bubble.material_override = ProceduralAssets.create_customer_speech_bubble_material(item["sauces"], item["garnishes"], item["bun"])
	_bubble.visible = true
	_label.position = Vector3(0.31, 1.81, 0.27)
	_label.modulate = SLOT_COLORS[slot]
	_label.text = str(slot + 1)
	_label.visible = GameManager.current_state != GameManager.GameState.MAIN_MENU

func show_reaction(text: String) -> void:
	_bubble.visible = false
	_label.font_size = 24
	_label.outline_size = 8
	_label.position = Vector3(0.0, 1.88, 0.2)
	_label.modulate = Color.WHITE
	_label.text = text

func hide_bubble() -> void:
	if _bubble:
		_bubble.queue_free()
		_label.queue_free()
		_bubble = null
		_label = null

func face_bubble_to(camera_position: Vector3) -> void:
	if _bubble:
		_bubble.look_at(Vector3(camera_position.x, _bubble.global_position.y, camera_position.z), Vector3.UP, true)
