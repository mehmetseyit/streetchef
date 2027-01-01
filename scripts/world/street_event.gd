extends Node3D
## Shows the day's event (data/events.json) on the street: rain and wet paving, or the festival's and the
## market's decorations. The crowd, the prices and the orders look at GameManager themselves.

const ModelLibrary = preload("res://scripts/world/model_library.gd")
const STREAKS := 2600
const SPLASHES := 600
const CART_ROOF := Vector4(-2.4, -0.98, 1.38, 0.58)    ## x0, z0, x1, z1
const CRATES := [Vector3(1.82, 0.38, 0.45), Vector3(0.62, 0.76, 0.90)] ## middle and size

var day_cycle: Node3D
var rain: Node3D
var paving: Array[MeshInstance3D] = []
var clouds: Array[MeshInstance3D] = []
var _decorations: Dictionary = {}       ## object in events.glb -> node
var _crates: CollisionShape3D
var _shown: String = "?"

func setup(cycle: Node3D, town: Node3D) -> void:
	day_cycle = cycle
	for mi: MeshInstance3D in town.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) in ["Sidewalk", "Cobbles", "Kerbs"]:
			paving.append(mi)
		elif String(mi.name).begins_with("Cloud"):
			clouds.append(mi)
	_build_rain()
	for object: String in ["Festival", "Market"]:
		_decorations[object] = ModelLibrary.prop(self, "events", object)
	var body := StaticBody3D.new()
	_crates = CollisionShape3D.new()
	_crates.shape = BoxShape3D.new()
	_crates.shape.size = CRATES[1]
	_crates.position = CRATES[0]
	body.add_child(_crates)
	add_child(body)
	GameManager.day_started.connect(func(_day: int, _event: Dictionary) -> void: refresh())
	GameManager.state_changed.connect(func(_state: GameManager.GameState) -> void: refresh())
	refresh()

func refresh() -> void:
	var event: Dictionary = GameManager.street_event()
	if event.get("id", "") == _shown:
		return
	_shown = event.get("id", "")
	var wet: bool = event.get("rain", false)
	rain.visible = wet
	for mi in paving:
		mi.material_override = _wet_material() if wet else null
	for mi in clouds:
		mi.material_override = ModelLibrary.tinted("Clay", Color("#8C949E")) if wet else null
	for object: String in _decorations:
		_decorations[object].visible = event.get("shows", "") == object
	_crates.disabled = event.get("shows", "") != "Market"
	day_cycle.overcast = 1.0 if wet else 0.0
	day_cycle.refresh()

func _wet_material() -> ShaderMaterial:
	return load("res://assets/materials/wet.tres")

func _build_rain() -> void:
	rain = Node3D.new()
	rain.name = "Rain"
	add_child(rain)
	var streak := QuadMesh.new()
	streak.size = Vector2(0.008, 0.36)
	rain.add_child(_swarm(streak, STREAKS, "rain"))
	var ring := PlaneMesh.new()
	ring.size = Vector2(1.0, 1.0)
	rain.add_child(_swarm(ring, SPLASHES, "splash"))

## Many copies of a mesh; the shader moves them, guided by four random numbers each.
func _swarm(mesh: Mesh, count: int, shader: String) -> MultiMeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = load("res://assets/materials/%s.gdshader" % shader)
	material.set_shader_parameter("roof", CART_ROOF)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
		many.set_instance_custom_data(i, Color(randf(), randf(), randf(), randf()))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120)) # it follows the camera
	return node
