extends RefCounted
## Loads the Blender models in assets/models and binds their surfaces to the few shared
## materials in assets/materials (matched by material name). Sharing meshes and materials is
## what lets the renderer batch the scene, so always go through this class.

const MODEL_PATH := "res://assets/models/%s.glb"
const MATERIAL_PATH := "res://assets/materials/%s.tres"

static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}

static func material(mat_name: String) -> Material:
	if not _materials.has(mat_name):
		_materials[mat_name] = load(MATERIAL_PATH % mat_name)
	return _materials[mat_name]

## A shared material in another colour; everything of that colour shares the copy, too.
static func tinted(mat_name: String, color: Color) -> Material:
	var key := mat_name + color.to_html()
	if not _materials.has(key):
		var copy: BaseMaterial3D = material(mat_name).duplicate()
		copy.albedo_color = color
		_materials[key] = copy
	return _materials[key]

## Whole model file as a node tree.
static func instantiate(model: String) -> Node3D:
	var root := (load(MODEL_PATH % model) as PackedScene).instantiate() as Node3D
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		_bind(mi.mesh)
	return root

## A single named object out of a model file (the mesh is shared between all users).
static func mesh(model: String, object: String) -> Mesh:
	if not _meshes.has(model):
		var root := instantiate(model)
		var found := {}
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			found[String(mi.name)] = mi.mesh
		_meshes[model] = found
		root.free()
	return _meshes[model].get(object)

static func prop(parent: Node3D, model: String, object: String, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = object
	mi.mesh = mesh(model, object)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _bind(m: Mesh) -> void:
	for s in m.get_surface_count():
		var current := m.surface_get_material(s)
		if current == null or current.resource_path.begins_with("res://assets/materials/"):
			continue
		var path := MATERIAL_PATH % current.resource_name
		if ResourceLoader.exists(path):
			m.surface_set_material(s, material(current.resource_name))
