extends Node3D
## A skinned Blender character animated from code: walk, idle and the chef's cooking pose.
## Characters face +Z. Every bone rests with an identity rotation (see art/scripts/characters.py),
## so a pose is a plain Euler rotation: -X swings a limb forward, +X backward.

const ModelLibrary = preload("res://scripts/world/model_library.gd")
const STRIDE := 1.05 ## metres covered by one full left+right step cycle

var walking: bool = false
var cooking: bool = false
var walk_speed: float = 1.2

var _skel: Skeleton3D
var _bones: Dictionary = {}
var _hips_rest: Vector3
var _phase: float = 0.0
var _clock: float = 0.0
var _walk: float = 0.0

static func create(parent: Node3D, model: String) -> Node3D:
	var rig: Node3D = (load("res://scripts/world/character_rig.gd") as GDScript).new()
	rig.name = "CharacterRig"
	rig._setup(model)
	parent.add_child(rig)
	return rig

func _setup(model: String) -> void:
	var body := ModelLibrary.instantiate(model)
	add_child(body)
	_skel = body.find_children("*", "Skeleton3D", true, false)[0]
	for i in _skel.get_bone_count():
		_bones[_skel.get_bone_name(i)] = i
	_hips_rest = _skel.get_bone_rest(_bones["hips"]).origin
	_clock = randf() * 10.0

func _pose(bone: String, x: float, y: float = 0.0, z: float = 0.0) -> void:
	_skel.set_bone_pose_rotation(_bones[bone], Quaternion.from_euler(Vector3(x, y, z)))

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	_walk = move_toward(_walk, 1.0 if walking else 0.0, delta * 5.0)
	_phase = fmod(_phase + delta * walk_speed / STRIDE * TAU, TAU) if _walk > 0.0 else 0.0
	var w := _walk
	var idle := 1.0 - w
	var s := sin(_phase)
	var c := cos(_phase)
	var breathe := sin(_clock * 1.9)

	_pose("leg_L", -s * 0.50 * w)
	_pose("leg_R", s * 0.50 * w)
	_pose("shin_L", (0.10 + maxf(0.0, c) * 0.85) * w)
	_pose("shin_R", (0.10 + maxf(0.0, -c) * 0.85) * w)
	_pose("hips", 0.03 * w, s * 0.07 * w)
	_pose("spine", 0.012 * breathe * idle + 0.02 * w, -s * 0.14 * w)
	_pose("head", 0.02 * breathe * idle, sin(_clock * 0.7) * 0.16 * idle + s * 0.06 * w)
	var bob := absf(c) * 0.030 * w - 0.012 * w
	_skel.set_bone_pose_position(_bones["hips"], _hips_rest + Vector3(0.0, bob, 0.0))

	if cooking:
		var chop := sin(_clock * 4.2)
		_pose("spine", 0.10, 0.0)
		_pose("arm_L", -0.72, 0.0, -0.10)
		_pose("fore_L", -1.12, -0.45)
		_pose("arm_R", -0.80 + chop * 0.05, 0.0, 0.10)
		_pose("fore_R", -1.12 + chop * 0.12, 0.45)
		_pose("head", 0.16, sin(_clock * 0.8) * 0.18)
	else:
		_pose("arm_L", s * 0.42 * w, 0.0, 0.03 + 0.012 * breathe * idle)
		_pose("arm_R", -s * 0.42 * w, 0.0, -0.03 - 0.012 * breathe * idle)
		_pose("fore_L", -0.16 - (0.22 + 0.16 * -s) * w)
		_pose("fore_R", -0.16 - (0.22 + 0.16 * s) * w)
