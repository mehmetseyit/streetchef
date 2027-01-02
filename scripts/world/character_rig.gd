extends Node3D
## The body of a person. Whole-body movement is motion capture (see art/scripts/motions.py) played by an
## AnimationPlayer; on top of that this script turns the head, moves face and fingers, seats people, and
## lets the hands reach for things. Characters face +Z and every bone rests with an identity rotation.

const Builder = preload("res://scripts/world/person_builder.gd")
const ModelLibrary = preload("res://scripts/world/model_library.gd")
const FINGERS := ["thumb", "index", "middle", "ring"]
## How far each finger is bent (thumb, index, middle, ring and little): 0 = straight, 1 = fist
const HANDS := {"loose": [0.15, 0.22, 0.30, 0.36], "hold": [0.45, 0.52, 0.56, 0.60], "phone": [0.35, 0.30, 0.46, 0.55], "flat": [0.05, 0.04, 0.05, 0.08], "open": [0.0, 0.0, 0.04, 0.06],
	"peace": [0.95, 0.0, 0.0, 1.0], "horns": [0.95, 0.0, 1.0, 0.0], "point": [0.8, 0.0, 0.95, 1.0], "thumb": [-0.25, 1.0, 1.0, 1.0], "fist": [0.8, 0.95, 1.0, 1.0], "heart": [0.3, 0.62, 0.72, 0.8], "grip": [0.75, 0.80, 0.85, 0.90]}
## Dark and bright cloths, as seen on a rainy street
const UMBRELLAS := ["#23272E", "#23272E", "#2C3E63", "#7A2630", "#2F5D4A", "#D8412F", "#F0B93A", "#3F8FB5", "#E8DFCF", "#8A5AA8"]
const PHONES := ["phone", "photo", "selfie", "stream"]
## Gestures played from a recording: [clip, seconds to blend in]
const ACTS := {"flex": ["flex", 0.35], "shrug": ["shrug", 0.35], "stretch": ["stretch", 0.35], "throw": ["throw", 0.15], "kick": ["kick", 0.0], "duck": ["duck", 0.15], "bow": ["bow", 0.35],
	"upset": ["upset", 0.20], "get_up": ["get_up", 0.0], "drum": ["drum", 0.25],
	"strut": ["strut", 0.25], "dance_street": ["dance_street", 0.0], "dance_bolly": ["dance_bolly", 0.0], "dance_pop": ["dance_pop", 0.0], "dance_swing": ["dance_swing", 0.0]}

var walking: bool = false
var walk_speed: float = 1.2
var cooking: bool = false
var sit_height: float = 0.0      ## height of the seat, 0 = standing
var talking: bool = false
var eating: bool = false
var bite: float = 0.0            ## 0 = food at the chest, 1 = at the mouth
var cup: bool = false            ## what they hold is a drink
var broad: bool = false          ## wide food, like a toast: its edge goes to the mouth
var fork: bool = false           ## they eat with a fork out of a dish in the other hand
var laughing: float = 0.0        ## seconds left
var gesture: String = ""         ## wave, phone, photo, selfie, stream, clap, dance, point, think, horns, peace, thumb, flex, shrug, stretch, cuddle
var gesture_time: float = 0.0    ## seconds left
var free_hand: String = ""       ## what the other hand does during a selfie: peace, horns, wave, heart, thumb
var hug: Node3D = null           ## friend to put an arm round
var lean: float = 0.0            ## leans over to a friend for a picture, in radians
var look: Vector2 = Vector2.ZERO ## extra head turn (yaw, pitch)
var walk_clip: String = "walk_neutral"
var idle_clip: String = "idle_neutral"
var talk_clips: Array = ["talk_a", "talk_b"]
var umbrella_up: bool = false    ## only with carry_umbrella()
var cheer: float = 0.0           ## how much they smile without a reason
var sour: float = 0.0            ## 0 = no reason to frown, 1 = furious
var juggling: Array = [Vector3.ZERO, Vector3.ZERO] ## where the palms are wanted for the gesture "juggle"
var juggling_shape: Array = ["open", "open"]       ## what the fingers do meanwhile: open, hold or grip
var juggling_handles: bool = false                 ## knives and spatulas rather than something round

var _body: MeshInstance3D = null
var _outlined: Array = [] ## [color] while there is a line around the body
var _skel: Skeleton3D
var _player: AnimationPlayer
var _bone: Dictionary = {}       ## name -> index
var _rest: Dictionary = {}       ## joint name -> resting place
var _clip: String = ""
var _talk_clip: String = ""
var _clock: float = 0.0
var _skipped: float = 0.0
var _sit: float = 0.0
var _blink: float = randf_range(0.3, 4.5)
var _mouth: float = 0.0
var _smile: float = 0.0
var _brow: float = 0.0
var _head := Vector2.ZERO
var _aside: float = 0.0          ## arms swing clear of wide hips
var _front: float = 0.12
var _height: float = 1.0
var _heel: float = 0.0
var _lift: float = 0.0
var _hips_offset: Vector3
var _palm: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   ## resting palm direction, left and right
var _curl: Array = [{}, {}]                                ## finger bone -> axis
var _fingers: Array[String] = ["", ""]
var _bent: Array = [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
var _hand: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   ## smoothed targets, left and right
var _turned: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _grip: Array[float] = [0.0, 0.0]                       ## how much each hand follows its target
var _hand_at: Array[Transform3D] = [Transform3D(), Transform3D()]
var _held: MeshInstance3D = null
var _beside: MeshInstance3D = null ## in the left hand
var _beside_open: bool = false     ## a dish on the palm rather than a glass in the fist
var _tool: bool = false                                    ## held by a handle in the fist
var _stuck: MeshInstance3D = null                          ## something on the face
var _carries_bag: bool = false                             ## the left hand is taken
var _umbrella: MeshInstance3D = null                       ## open, above the head
var _closed_umbrella: MeshInstance3D = null                ## hanging from the left hand
var _up: float = 1.0                                       ## 0 = closed, 1 = open
var _task: int = -1
var _prepared: Dictionary = {}

## immediate: build now; otherwise on a worker thread, and the body appears a few frames later.
static func create(parent: Node3D, person_look: Dictionary, immediate: bool = true) -> Node3D:
	var rig: Node3D = (load("res://scripts/world/character_rig.gd") as GDScript).new()
	rig.name = "CharacterRig"
	rig._clock = randf() * 10.0
	for bag in ["bag_briefcase", "bag_handbag", "bag_shopping", "bag_skateboard"]:
		rig._carries_bag = rig._carries_bag or person_look["parts"].has(bag)
	var moves: Dictionary = person_look.get("moves", {})
	rig.walk_clip = moves.get("walk", rig.walk_clip)
	rig.idle_clip = moves.get("idle", rig.idle_clip)
	rig.talk_clips = moves.get("talk", rig.talk_clips)
	rig.cheer = moves.get("cheer", 0.15)
	parent.add_child(rig)
	Builder.load_parts()
	if immediate:
		rig._prepared = Builder.prepare(person_look)
		rig._assemble()
	else:
		rig.prepare_later(person_look)
	return rig

func prepare_later(person_look: Dictionary) -> void:
	_task = WorkerThreadPool.add_task(func() -> void: _prepared = Builder.prepare(person_look))

## Waits for a body that is still being built.
func ready_now() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_assemble()

func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

## Metres per second at which this person's walk looks natural.
static func natural_speed(clip: String) -> float:
	Builder.load_parts()
	return Builder.data.motion_info.get(clip, {}).get("speed", 1.0) * 0.86

func _assemble() -> void:
	_rest = _prepared["rest"]
	_front = _prepared["front"]
	_height = _prepared["height"]
	_aside = clampf((_prepared["wide"] - 0.165) * 1.5, 0.0, 0.32)
	_heel = _prepared["heel"]
	scale = Vector3.ONE * _height
	_skel = Skeleton3D.new()
	_skel.name = "Skeleton3D"
	var skin := Skin.new()
	var names: PackedStringArray = Builder.data.cage["bone_names"]
	var parents: PackedInt32Array = Builder.data.cage["parents"]
	for i in names.size():
		_skel.add_bone(names[i])
		_bone[names[i]] = i
		_skel.set_bone_parent(i, parents[i])
		var offset: Vector3 = _rest[names[i]] - (_rest[names[parents[i]]] if parents[i] >= 0 else Vector3.ZERO)
		_skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, offset))
		_skel.set_bone_pose_position(i, offset)
		skin.add_bind(i, Transform3D(Basis.IDENTITY, -_rest[names[i]]))
	add_child(_skel)
	var body := MeshInstance3D.new()
	_body = body
	body.mesh = Builder.finish(_prepared)
	body.skin = skin
	Builder.paint(body, _prepared)
	_skel.add_child(body)
	body.skeleton = body.get_path_to(_skel)
	if not _outlined.is_empty():
		outline(true, _outlined[0])

	# The recordings give the hips in leg lengths above the ankle
	var leg: float = _rest["thigh_L"].distance_to(_rest["shin_L"]) + _rest["shin_L"].distance_to(_rest["foot_L"])
	_skel.motion_scale = leg
	if _heel > 0.0: # on tiptoe: the ankle rises as the foot tips over the ball
		var foot: Vector3 = _rest["foot_L"] - _rest["toes_L"]
		_lift = foot.rotated(Vector3.RIGHT, _heel).y - foot.y
	_hips_offset = Vector3(0.0, _rest["foot_L"].y + _rest["hips"].y - _rest["thigh_L"].y + _lift - 0.006, _rest["hips"].z)
	for side in 2:
		var s: String = "LR"[side]
		var along: Vector3 = (_rest["middle_" + s] - _rest["hand_" + s]).normalized()
		var across: Vector3 = _rest["index_" + s] - _rest["ring_" + s]
		_palm[side] = along.cross(across).normalized()
		if _palm[side].y > 0.0: # the palm looks down in the resting pose
			_palm[side] = -_palm[side]
		for finger: String in FINGERS:
			for joint: String in ["", "2"]:
				var bone := finger + joint + "_" + s
				if finger == "thumb":
					var way: Vector3 = (_rest["thumb2_" + s] - _rest["thumb_" + s]).normalized()
					_curl[side][_bone[bone]] = way.cross((_rest["middle_" + s] - _rest["thumb2_" + s]).normalized()).normalized()
				else:
					_curl[side][_bone[bone]] = (_rest[finger + "2_" + s] - _rest[finger + "_" + s]).normalized().cross(_palm[side]).normalized()
	_player = AnimationPlayer.new()
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_player.add_animation_library("", Builder.data.motions)
	add_child(_player)
	_play("idle", 0.0)
	_player.advance(0.0)
	_prepared = {}
	_animate(0.0)

func is_ready() -> bool:
	return _skel != null

## A coloured line around the body, for the one who is talking.
func outline(on: bool, color: Color = Color.WHITE) -> void:
	_outlined = [color] if on else []
	if _body == null: # still being dressed: _assemble() calls again
		return
	if not on:
		_body.material_overlay = null
		return
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://scripts/world/outline.gdshader")
	paint.set_shader_parameter("color", color)
	_body.material_overlay = paint

## The middle of the face, in the world.
func face() -> Vector3:
	if _skel == null:
		return global_position + Vector3(0, 1.6, 0)
	return _skel.global_transform * (_skel.get_bone_global_pose(_bone["head"]) * Vector3(0, 0.09, 0.04))

## Height of the top of the head, for bubbles.
func top() -> float:
	return (_rest["crown"].y + _lift if not _rest.is_empty() else 1.72) * _height + (0.40 if umbrella_up else 0.03)

func start_gesture(what: String, seconds: float) -> void:
	if umbrella_up and what in ["clap", "stretch", "flex"]: # takes two hands
		what = "thumb"
	if not what in PHONES:
		_put_phone_away()
	gesture = what
	gesture_time = seconds
	free_hand = ""
	hug = null
	lean = 0.0

func _put_phone_away() -> void:
	if gesture in PHONES and not eating:
		hold(null)

func laugh(seconds: float = 1.6) -> void:
	laughing = seconds

## Seconds from the start of a throw or kick to the moment it is all about.
static func moment(act: String) -> float:
	return Builder.data.motion_info[ACTS[act][0]]["moment"]

static func length(act: String) -> float:
	return Builder.data.motion_info[ACTS[act][0]]["length"]

## Seconds per beat of a dance.
static func beat(act: String) -> float:
	return Builder.data.motion_info[ACTS[act][0]]["beat"]

## How far this body gets during a recording that goes somewhere, in metres along its own +Z.
func travel(act: String) -> float:
	return float(Builder.data.motion_info[ACTS[act][0]]["travel"]) * _skel.motion_scale * _height

## Where the middle of the body is, in the street: recordings move it away from this node.
func middle() -> Vector3:
	return _skel.global_transform * _skel.get_bone_global_pose(_bone["hips"]).origin

func foot_position(side: String) -> Vector3:
	return _skel.global_transform * _skel.get_bone_global_pose(_bone["foot_" + side]).origin

## From sitting or flying to standing without easing into it.
func stand_up_now() -> void:
	sit_height = 0.0
	_sit = 0.0

## Where the right hand is, in the street.
func hand_position() -> Vector3:
	return _skel.global_transform * (_skel.get_bone_global_pose(_bone["hand_R"]) * ((_rest["middle_R"] - _rest["hand_R"]) * 0.9))

func face_position() -> Vector3:
	return _skel.global_transform * (_skel.get_bone_global_pose(_bone["head"]) * (_rest["mouth"] - _rest["head"] + Vector3(0, 0.035, 0.11)))

## Sticks a prop on the face, where it stays; null wipes it off.
func stick(mesh: Mesh) -> void:
	if _stuck:
		_stuck.queue_free()
		_stuck = null
	if mesh:
		_stuck = MeshInstance3D.new()
		_stuck.mesh = mesh
		_skel.add_child(_stuck)
		_place_stuck()

func _place_stuck() -> void:
	if _stuck:
		_stuck.transform = _skel.get_bone_global_pose(_bone["head"]) * Transform3D(Basis.IDENTITY, _rest["mouth"] - _rest["head"] + Vector3(0.0, 0.042, 0.100))

## Puts a small prop in the right hand; null empties it. as_tool: gripped by its handle.
func hold(mesh: Mesh, as_tool: bool = false) -> void:
	_tool = as_tool
	if _held:
		_held.queue_free()
		_held = null
	if mesh:
		_held = MeshInstance3D.new()
		_held.mesh = mesh
		add_child(_held)

## Something in the left hand: a dish on the open palm, or a drink. False if that hand is taken.
func hold_beside(mesh: Mesh, open: bool) -> bool:
	if _beside:
		_beside.queue_free()
		_beside = null
	if mesh == null or _carries_bag or _umbrella:
		return false
	_beside_open = open
	_beside = MeshInstance3D.new()
	_beside.mesh = mesh
	add_child(_beside)
	return true

## Takes an umbrella in the left hand; false if that hand is taken.
func carry_umbrella() -> bool:
	if _carries_bag:
		return false
	var color := Color(String(UMBRELLAS.pick_random()))
	_umbrella = _umbrella_mesh("Umbrella", color)
	_closed_umbrella = _umbrella_mesh("UmbrellaClosed", color)
	return true

func has_umbrella() -> bool:
	return _umbrella != null

func _umbrella_mesh(object: String, color: Color) -> MeshInstance3D:
	var mi := ModelLibrary.prop(self, "events", object)
	mi.visible = false
	for i in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(i) == ModelLibrary.material("TintA"):
			mi.set_surface_override_material(i, ModelLibrary.tinted("TintA", color))
	return mi

func shrink_held(left: float) -> void:
	if _held:
		_held.set_meta("left", left)

# --- every frame ----------------------------------------------------------------------------
func _process(delta: float) -> void:
	if _skel == null:
		if _task != -1 and WorkerThreadPool.is_task_completed(_task):
			ready_now()
		else:
			return
	if not is_visible_in_tree():
		return
	_skipped += delta
	var camera := get_viewport().get_camera_3d()
	if camera: # far away or out of sight a few poses per second will do
		var to := global_position + Vector3(0, 1, 0) - camera.global_position
		var pause := 0.0 if to.length() < 9.0 else 0.03 if to.length() < 16.0 else 0.06
		if to.dot(-camera.global_basis.z) < -1.0:
			pause = 0.12
		if _skipped < pause:
			return
	_animate(_skipped)
	_skipped = 0.0

## Starts the recording that suits what the person is doing.
func _choose_clip() -> void:
	if walking:
		_play(walk_clip, 0.30)
		var info: Dictionary = Builder.data.motion_info[walk_clip]
		_player.speed_scale = clampf(walk_speed / (info["speed"] * _skel.motion_scale * _height), 0.5, 1.9)
		return
	_player.speed_scale = 1.0
	if gesture in ACTS:
		_play(ACTS[gesture][0], ACTS[gesture][1])
	elif cooking or gesture == "juggle":
		_play("idle_neutral", 0.3)
	elif gesture == "flail":
		_play("idle_neutral", 0.1)
	elif gesture == "dance":
		if not _clip.begins_with("dance"):
			_play(["dance_twist", "dance_charleston", "dance_macarena"].pick_random(), 0.35)
	elif laughing > 0.0 and not eating:
		if not _clip.begins_with("laugh"):
			_play(["laugh_b", "laugh_c", "laugh_d"].pick_random(), 0.35)
	elif talking and gesture.is_empty():
		if _talk_clip.is_empty():
			_talk_clip = talk_clips.pick_random()
		_play(_talk_clip, 0.45)
	else:
		_play(idle_clip, 0.45)
	if not talking:
		_talk_clip = ""

func _play(clip: String, blend: float) -> void:
	if clip == _clip or not Builder.data.motion_info.has(clip):
		if clip != "idle":
			return
		clip = idle_clip
	_clip = clip
	_player.play(clip, blend)
	if clip.begins_with("idle") or clip.begins_with("talk"):
		_player.seek(randf() * _player.current_animation_length) # nobody moves in step

func _animate(delta: float) -> void:
	_clock += delta
	gesture_time = maxf(0.0, gesture_time - delta)
	if gesture_time == 0.0 and not gesture.is_empty():
		_put_phone_away()
		gesture = ""
		hug = null
	laughing = maxf(0.0, laughing - delta)
	_choose_clip()
	_player.advance(delta)
	rotation.z = lerpf(rotation.z, lean if gesture_time > 0.0 and not walking else 0.0, 1.0 - exp(-delta * 4.0))
	var hips: Vector3 = _skel.get_bone_pose_position(_bone["hips"]) + _hips_offset
	_sit = move_toward(_sit, 1.0 if sit_height > 0.0 and not walking else 0.0, delta * 1.8)
	if _sit > 0.0:
		hips = _seat(hips)
	_skel.set_bone_pose_position(_bone["hips"], hips)
	if _heel > 0.0:
		for s: String in ["L", "R"]:
			_add("foot_" + s, Quaternion(Vector3.RIGHT, _heel))
			_add("toes_" + s, Quaternion(Vector3.RIGHT, -_heel))
	if _aside > 0.0:
		_before("arm_L", Quaternion(Vector3.BACK, _aside))
		_before("arm_R", Quaternion(Vector3.BACK, -_aside))
	_move_head(delta)
	_move_face(delta)
	if gesture == "strut" or gesture.begins_with("dance_"):
		_keep_hands_out()
	_use_hands(delta)
	_place_held()
	_place_stuck()
	if _umbrella:
		_place_umbrella(delta)

## Turns a bone further: in its own directions, or (before) in those of its parent.
func _add(bone: String, turn: Quaternion) -> void:
	_skel.set_bone_pose_rotation(_bone[bone], _skel.get_bone_pose_rotation(_bone[bone]) * turn)

func _before(bone: String, turn: Quaternion) -> void:
	_skel.set_bone_pose_rotation(_bone[bone], turn * _skel.get_bone_pose_rotation(_bone[bone]))

func _seat(standing: Vector3) -> Vector3:
	var t := smoothstep(0.0, 1.0, _sit)
	for s: String in ["L", "R"]:
		var way := 1.0 if s == "L" else -1.0
		var restless := sin(_clock * 0.31 + way) * 0.05
		_skel.set_bone_pose_rotation(_bone["thigh_" + s], _skel.get_bone_pose_rotation(_bone["thigh_" + s]).slerp(Quaternion.from_euler(Vector3(-1.46, 0.10 * way + restless, 0.0)), t))
		_skel.set_bone_pose_rotation(_bone["shin_" + s], _skel.get_bone_pose_rotation(_bone["shin_" + s]).slerp(Quaternion.from_euler(Vector3(1.42 + restless, 0.0, 0.0)), t))
		_skel.set_bone_pose_rotation(_bone["foot_" + s], _skel.get_bone_pose_rotation(_bone["foot_" + s]).slerp(Quaternion.from_euler(Vector3(0.04, 0.0, 0.0)), t))
	_skel.set_bone_pose_rotation(_bone["hips"], _skel.get_bone_pose_rotation(_bone["hips"]).slerp(Quaternion.from_euler(Vector3(-0.08, 0.0, 0.0)), t))
	var low := (sit_height / _height + 0.105) if sit_height > 0.0 else standing.y - 0.25
	return standing.lerp(Vector3(0.0, low, standing.z), t)

# --- head and face --------------------------------------------------------------------------
func _move_head(delta: float) -> void:
	var goal := look
	if gesture == "selfie" or (gesture == "stream" and not _showing_round()):
		goal = Vector2(-0.20, -0.10)
	elif gesture == "phone":
		goal = Vector2(-0.05, 0.42)
	elif cooking:
		goal = Vector2(sin(_clock * 0.8) * 0.18, 0.34)
	elif look == Vector2.ZERO and not walking and not talking and not gesture in ACTS: # glance about
		goal = Vector2(sin(_clock * 0.41) * sin(_clock * 0.23) * 0.35, 0.03 * sin(_clock * 0.6))
	if eating:
		goal.y += 0.14 * bite
	_head = _head.lerp(goal, 1.0 - exp(-delta * 5.0))
	_before("neck", Quaternion.from_euler(Vector3(_head.y * 0.35, _head.x * 0.40, 0.0)))
	_before("head", Quaternion.from_euler(Vector3(_head.y * 0.65, _head.x * 0.60, _head.x * -0.06)))
	# The eyes arrive before the head does, and never stand quite still
	var ahead := (goal - _head) * 0.9
	var dart := Vector2(sin(floorf(_clock * 0.9) * 12.9) * 0.10, sin(floorf(_clock * 0.7) * 7.7) * 0.04)
	var eye := Quaternion.from_euler(Vector3(clampf(ahead.y + dart.y, -0.25, 0.3), clampf(ahead.x + dart.x, -0.45, 0.45), 0.0))
	_skel.set_bone_pose_rotation(_bone["eye_L"], eye)
	_skel.set_bone_pose_rotation(_bone["eye_R"], eye)

func _move_face(delta: float) -> void:
	_blink -= delta
	if _blink < -0.13:
		_blink = randf_range(1.8, 5.5)
	var amused := laughing > 0.0
	var happy := cheer
	if amused:
		happy = 1.0
	elif gesture in ["selfie", "wave", "peace", "horns", "thumb", "dance", "clap", "cuddle", "stream", "juggle", "bow", "drum", "strut"] or gesture.begins_with("dance"):
		happy = 0.75
	elif sour > 0.0: # the corners of the mouth go down
		happy = -0.55 * sour
	elif talking or eating:
		happy = maxf(cheer, 0.30)
	_smile = lerpf(_smile, happy, 1.0 - exp(-delta * 7.0))
	var open := 0.0
	if amused:
		open = 0.45 + 0.35 * absf(sin(_clock * 9.0))
	elif gesture in ["flail", "upset"]:
		open = 0.75 + 0.25 * sin(_clock * 11.0)
	elif talking or gesture == "stream":
		open = maxf(0.0, sin(_clock * 13.0) * 0.5 + sin(_clock * 7.9 + 1.0) * 0.5) * 0.65 * (0.5 + 0.5 * sin(_clock * 1.7))
	if eating:
		open = smoothstep(0.35, 0.85, bite) * 0.95 if bite > 0.3 else open * 0.4 + maxf(0.0, sin(_clock * 8.0)) * 0.10
	_mouth = lerpf(_mouth, open, 1.0 - exp(-delta * 18.0))
	_brow = lerpf(_brow, 0.7 if amused else -0.85 * sour if sour > 0.0 else maxf(0.0, sin(_clock * 1.3)) * (0.8 if talking else 0.15), 1.0 - exp(-delta * 6.0))
	_skel.set_bone_pose_rotation(_bone["jaw"], Quaternion(Vector3.RIGHT, _mouth * 0.30))
	var moves: Dictionary = Builder.data.cage["moves"]
	var shut := 1.0 if _blink < 0.0 else 0.06 + 0.30 * _smile * _smile
	for s: String in ["L", "R"]:
		for thing: Array in [["lid_", shut], ["brow_", _brow], ["smile_", _smile * 0.75]]:
			var name: String = thing[0] + s
			var move: Array = moves[name]
			_skel.set_bone_pose_position(_bone[name], _rest[name] - _rest["head"] + Vector3(move[0], move[1], move[2]) * float(thing[1]))

# --- hands ----------------------------------------------------------------------------------
func _showing_round() -> bool:
	return gesture == "stream" and fmod(_clock, 13.0) > 7.0

## Recorded arms come from slimmer bodies without aprons: a hand that would end up inside is brought out to the surface.
func _keep_hands_out() -> void:
	for side in 2:
		var s: String = "LR"[side]
		var hand := _skel.get_bone_global_pose(_bone["hand_" + s])
		var hips := _skel.get_bone_global_pose(_bone["hips"])
		var middle: Vector3 = hand.origin + hand.basis * ((_rest["middle_" + s] - _rest["hand_" + s]) * 0.9)
		var at: Vector3 = hips.basis.inverse() * (middle - hips.origin)
		if at.y > 0.35 or at.y < -0.45:
			continue
		var wide := 0.20 + _aside * 0.3
		var deep := _front + 0.07 if at.z > 0.0 else 0.17
		var depth := Vector2(at.x / wide, at.z / deep).length()
		if depth >= 1.0:
			continue
		var out := Vector3(at.x, 0.0, at.z) / maxf(depth, 0.05)
		if depth < 0.05 or at.z > 0.0 and absf(at.x) < wide * 0.5:
			out = Vector3(at.x, 0.0, deep * sqrt(1.0 - pow(at.x / wide, 2.0)))
		_reach(side, hand.origin + hips.basis * (Vector3(out.x, at.y, out.z) - at), hand.basis.get_rotation_quaternion(), 1.0)

func _use_hands(delta: float) -> void:
	# Per hand: place, direction of the fingers, direction of the palm, shape of the hand
	var aim: Array = [null, null]
	var eyes: Vector3 = _rest["eye_L"] * Vector3(0, 1, 1)
	var chest: Vector3 = Vector3(0.0, lerpf(_rest["chest"].y, _rest["neck"].y, 0.30), _front + 0.10)
	var drop := Vector3.ZERO
	if _sit > 0.0 or _heel > 0.0: # targets move with the body
		drop = _skel.get_bone_pose_position(_bone["hips"]) - _rest["hips"]
	var mouth: Vector3 = _rest["mouth"]
	if gesture in ACTS:
		pass # the recording moves the arms
	elif gesture == "juggle":
		for side in 2: # palms up; a handle lies across the palm, so then the fingers point inwards
			var way := 1.0 if side == 0 else -1.0
			aim[side] = [juggling[side], Vector3(-0.9 * way, 0.15, 0.55) if juggling_handles else Vector3(-0.15 * way, 0.10, 1), Vector3(0, 1, -0.1), juggling_shape[side]]
	elif gesture == "flail":
		for side in 2:
			var way := 1.0 if side == 0 else -1.0
			var turn := _clock * 13.0 + side * 1.9
			aim[side] = [_rest["arm_L" if side == 0 else "arm_R"] + Vector3(way * (0.28 + 0.10 * sin(turn)), 0.22 + 0.20 * cos(turn), 0.12 + 0.18 * sin(turn)), Vector3(way * 0.6, 1, 0.2), Vector3(0, 0, 1), "open"]
	elif cooking:
		var stir := _clock * 2.1
		aim[0] = [Vector3(0.20, 1.01, 0.46), Vector3(-0.35, -0.25, 1), Vector3(-0.3, -1, 0), "hold"]
		aim[1] = [Vector3(-0.15 + 0.05 * sin(stir), 1.04 + 0.02 * sin(stir * 2.0), 0.42 + 0.05 * cos(stir)), Vector3(0.4, -0.35, 1), Vector3(0.6, -0.8, 0), "hold"]
	elif cup:
		var lift := smoothstep(0.0, 1.0, bite)
		aim[1] = [(chest + Vector3(-0.145, -0.06, 0.11)).lerp(mouth + Vector3(-0.045, -0.075, 0.105), lift), Vector3(0.30, 0.15, 1).lerp(Vector3(0.75, 0.30, 0.55), lift), Vector3(1, 0, -0.25).lerp(Vector3(0.55, 0.10, -0.85), lift), "grip"]
	elif fork:
		var fed := smoothstep(0.0, 1.0, bite)
		aim[1] = [(chest + Vector3(-0.05, 0.02, 0.16)).lerp(mouth + Vector3(-0.065, -0.045, 0.125), fed), Vector3(0.55, -0.15, 0.75).lerp(Vector3(0.80, 0.25, 0.15), fed), Vector3(0.45, -0.75, -0.45).lerp(Vector3(0.25, -0.45, -0.85), fed), "hold"]
	elif eating or (_held and not gesture in PHONES):
		var up := smoothstep(0.0, 1.0, bite)
		aim[1] = [(chest + Vector3(-0.10, -0.03, 0.10)).lerp(mouth + Vector3(-0.030, -0.050, 0.115), up), Vector3(0.75, 0.30, 0.75).lerp(Vector3(0.62, 0.55, 0.10), up), Vector3(0.2, 0.75, -0.55).lerp(Vector3(0.35, 0.35, -0.85), up), "hold"]
	match gesture:
		"wave":
			var s := sin(_clock * 8.5)
			aim[1] = [_rest["arm_R"] + Vector3(-0.18 - 0.06 * s, 0.33, 0.16), Vector3(-0.30 * s, 1, 0.08), Vector3(0.1, 0.05, 1), "open"]
		"phone":
			aim[1] = [chest + Vector3(-0.03, 0.06, 0.17), Vector3(0.42, 0.85, 0.25), Vector3(0.05, 0.55, -0.80), "phone"]
			if fmod(_clock, 5.0) > 3.2: # taps with the other hand
				aim[0] = [chest + Vector3(0.045 + 0.01 * sin(_clock * 9.0), 0.02 + 0.012 * sin(_clock * 13.0), 0.15), Vector3(-0.7, 0.45, 0.4), Vector3(-0.2, -0.45, -0.1), "point"]
		"photo":
			aim[1] = [eyes + Vector3(-0.07, -0.05, 0.42), Vector3(0.30, 0.92, 0.05), Vector3(0.05, 0.0, -1), "phone"]
		"selfie", "stream":
			if _showing_round(): # films the street and points things out
				var sweep := sin(_clock * 0.9) * 0.16
				aim[1] = [eyes + Vector3(-0.14 + sweep, -0.05, 0.45), Vector3(0.30, 0.92, 0.05), Vector3(0.05 - sweep, 0.0, -1), "phone"]
				aim[0] = [_rest["arm_L"] + Vector3(0.26 + 0.10 * sin(_clock * 1.3), 0.03 + 0.05 * sin(_clock * 2.1), 0.42), Vector3(0.5, 0.15, 1), Vector3(-0.4, 0.7, 0.1), "open"]
			else:
				aim[1] = [eyes + Vector3(-0.25, 0.11, 0.50) + Vector3(0.01 * sin(_clock * 1.7), 0.008 * sin(_clock * 2.3), 0), Vector3(0.30, 0.92, 0.10), Vector3(0.42, -0.10, -0.90), "phone"]
				_sign_with_free_hand(aim, eyes)
		"cuddle": _sign_with_free_hand(aim, eyes)
		"clap":
			var gap := 0.025 + 0.085 * absf(sin(_clock * 9.0))
			aim[0] = [chest + Vector3(gap, 0.10, 0.17), Vector3(-0.25, 0.80, 0.55), Vector3(-1, 0, 0), "flat"]
			aim[1] = [chest + Vector3(-gap, 0.10, 0.17), Vector3(0.25, 0.80, 0.55), Vector3(1, 0, 0), "flat"]
		"point": aim[1] = [_rest["arm_R"] + Vector3(0.0, -0.06, 0.52), Vector3(0.05, 0.02, 1), Vector3(0.6, -0.8, 0), "point"]
		"think":
			aim[1] = [mouth + Vector3(-0.015, -0.062, 0.030), Vector3(0.45, 0.85, -0.10), Vector3(0.45, 0.2, -0.85), "hold"]
			aim[0] = [chest + Vector3(-0.17, -0.12, 0.05), Vector3(-1, 0.10, 0.15), Vector3(0, 0.3, -1), "loose"]
		"horns": aim[1] = [_rest["arm_R"] + Vector3(-0.12, 0.40, 0.14), Vector3(0.05, 1, 0.05), Vector3(0.1, 0, 1), "horns"]
		"peace": aim[1] = [_rest["arm_R"] + Vector3(-0.08, 0.27, 0.24), Vector3(-0.1, 1, 0.05), Vector3(0.1, 0, 1), "peace"]
		"thumb": aim[1] = [_rest["arm_R"] + Vector3(0.0, -0.06, 0.36), Vector3(0.75, 0.0, 0.65), Vector3(0.65, 0.0, -0.75), "thumb"]
	if hug and is_instance_valid(hug) and (gesture in PHONES or gesture == "cuddle"): # an arm round the friend at their side
		var far: Vector3 = to_local(hug.global_position)
		var way := signf(far.x) if absf(far.x) > 0.05 else 1.0
		if way > 0.0:
			aim[0] = [Vector3(clampf(far.x, 0.2, 0.55) + 0.13, _rest["arm_L"].y - 0.05, far.z - 0.10), Vector3(0.75, -0.35, 0.55), Vector3(0.1, -0.5, 0.8), "loose"]
	if _beside and _beside_open:
		aim[0] = [chest + Vector3(0.10, -0.10, 0.13), Vector3(-0.75, 0.05, 0.75), Vector3(0, 1, -0.05), "open"]
	elif _beside:
		aim[0] = [chest + Vector3(0.155, -0.09, 0.10), Vector3(-0.30, 0.10, 1), Vector3(-1, 0, -0.25), "grip"]
	if umbrella_up: # this hand is busy, whatever the gesture
		aim[0] = [chest + Vector3(0.145, -0.05, 0.09), Vector3(-0.30, 0.15, 1), Vector3(-1, 0, -0.25), "grip"]
	if _carries_bag:
		aim[0] = null
	for side in 2:
		var wants: bool = aim[side] != null
		var shape := "loose"
		if wants:
			var turned := _hand_turn(side, aim[side][1], aim[side][2])
			# Places are meant for the middle of the palm
			var goal: Vector3 = aim[side][0] + drop - turned * (_rest["middle_L" if side == 0 else "middle_R"] - _rest["hand_L" if side == 0 else "hand_R"])
			shape = aim[side][3]
			if _grip[side] < 0.02:
				_hand[side] = goal
				_turned[side] = turned
			else:
				var t := 1.0 - exp(-delta * 11.0) if gesture != "juggle" else 1.0 # what flies is caught on time
				_hand[side] = _hand[side].lerp(goal, t)
				_turned[side] = _turned[side].slerp(turned, t)
		elif side == 0 and (_carries_bag or _umbrella):
			shape = "hold"
		_grip[side] = move_toward(_grip[side], 1.0 if wants else 0.0, delta * 2.8)
		_bend_fingers(side, shape, delta)
		if _grip[side] > 0.0:
			_reach(side, _hand[side], _turned[side], smoothstep(0.0, 1.0, _grip[side]))

func _sign_with_free_hand(aim: Array, eyes: Vector3) -> void:
	var beside := eyes + Vector3(0.18, -0.04, 0.13)
	match free_hand:
		"peace": aim[0] = [beside, Vector3(0.18, 1, 0.0), Vector3(-0.1, 0, 1), "peace"]
		"horns": aim[0] = [beside + Vector3(0.05, 0.05, 0), Vector3(0.1, 1, 0), Vector3(-0.1, 0, 1), "horns"]
		"wave": aim[0] = [beside + Vector3(0.05 + 0.04 * sin(_clock * 8.0), 0.0, 0), Vector3(0.25 * sin(_clock * 8.0), 1, 0), Vector3(-0.1, 0, 1), "open"]
		"heart": aim[0] = [beside + Vector3(-0.05, -0.02, 0.02), Vector3(-0.5, 0.85, 0), Vector3(-0.6, -0.2, 0.5), "heart"]
		"thumb": aim[0] = [beside + Vector3(0.0, -0.08, 0.05), Vector3(-0.8, 0.0, 0.5), Vector3(-0.5, 0, -0.8), "thumb"]

## Turn that brings the resting hand's fingers and palm to the given directions.
func _hand_turn(side: int, fingers: Vector3, palm: Vector3) -> Quaternion:
	var s: String = "LR"[side]
	var f0: Vector3 = (_rest["middle_" + s] - _rest["hand_" + s]).normalized()
	var p0 := _palm[side].slide(f0).normalized()
	var f1 := fingers.normalized()
	var p1 := palm.slide(f1).normalized()
	return Quaternion(Basis(f1, p1, f1.cross(p1)) * Basis(f0, p0, f0.cross(p0)).transposed())

func _bend_fingers(side: int, shape: String, delta: float) -> void:
	if _fingers[side] == shape:
		return
	var goal: Array = HANDS[shape]
	var there := true
	for k in 4:
		_bent[side][k] = move_toward(_bent[side][k], goal[k], maxf(delta, 0.001) * 6.0)
		there = there and is_equal_approx(_bent[side][k], goal[k])
		for joint: String in ["", "2"]:
			var bone: int = _bone[FINGERS[k] + joint + "_" + "LR"[side]]
			_skel.set_bone_pose_rotation(bone, Quaternion(_curl[side][bone], _bent[side][k] * ((0.75 if joint.is_empty() else 0.85) if k == 0 else (1.35 if joint.is_empty() else 1.75))))
	if there:
		_fingers[side] = shape

## Bends one arm so the hand gets to a place near the body with a given turn.
func _reach(side: int, target: Vector3, turned: Quaternion, amount: float) -> void:
	var s: String = "LR"[side]
	var way := 1.0 if side == 0 else -1.0
	var joint := Transform3D(Basis(_skel.get_bone_pose_rotation(_bone["hips"])), _skel.get_bone_pose_position(_bone["hips"]))
	for bone: String in ["spine", "chest", "shoulder_" + s]:
		joint = joint * Transform3D(Basis(_skel.get_bone_pose_rotation(_bone[bone])), _skel.get_bone_pose_position(_bone[bone]))
	var from: Vector3 = joint * _skel.get_bone_pose_position(_bone["arm_" + s])
	var upper: Vector3 = _rest["fore_" + s] - _rest["arm_" + s]
	var lower: Vector3 = _rest["hand_" + s] - _rest["fore_" + s]
	var a := upper.length()
	var b := lower.length()
	var to := target - from
	var d := clampf(to.length(), 0.14, a + b - 0.006)
	var dir := to.normalized()
	var pole := Vector3(0.50 * way, -1.0, -0.30).slide(dir).normalized() # elbows point down and out
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var elbow := dir * along + pole * sqrt(maxf(0.0, a * a - along * along))
	var fore_dir := (dir * d - elbow).normalized()
	var arm_dir := elbow.normalized()
	# The elbow is a hinge: it bends the forearm forward in the resting pose
	var hinge0 := upper.cross(Vector3.BACK).normalized()
	var hinge1 := arm_dir.cross(fore_dir)
	hinge1 = hinge1.normalized() if hinge1.length() > 0.01 else hinge0
	var g_arm := _frame(arm_dir, hinge1) * _frame(upper.normalized(), hinge0).transposed()
	var g_fore := _frame(fore_dir, hinge1) * _frame(lower.normalized(), hinge0).transposed()
	# Half of the wrist's twist happens in the forearm
	var rel := Quaternion(g_fore).inverse() * turned
	var axis := lower.normalized()
	var twist := Quaternion(axis.x * rel.dot(Quaternion(axis.x, axis.y, axis.z, 0)), axis.y * rel.dot(Quaternion(axis.x, axis.y, axis.z, 0)), axis.z * rel.dot(Quaternion(axis.x, axis.y, axis.z, 0)), rel.w)
	twist = twist.normalized() if twist.length() > 0.01 else Quaternion.IDENTITY
	var q_fore := Quaternion(g_fore) * Quaternion.IDENTITY.slerp(twist, 0.6)
	var q_arm := Quaternion(g_arm)
	_mix("arm_" + s, Quaternion(joint.basis).inverse() * q_arm, amount)
	_mix("fore_" + s, q_arm.inverse() * q_fore, amount)
	_mix("hand_" + s, q_fore.inverse() * turned, amount)
	_hand_at[side] = Transform3D(Basis(turned), from + elbow + fore_dir * b)

func _frame(along: Vector3, hinge: Vector3) -> Basis:
	var h := hinge.slide(along).normalized()
	return Basis(along, h, along.cross(h))

func _mix(bone: String, turn: Quaternion, amount: float) -> void:
	_skel.set_bone_pose_rotation(_bone[bone], _skel.get_bone_pose_rotation(_bone[bone]).slerp(turn, amount))

func _place_umbrella(delta: float) -> void:
	_up = move_toward(_up, 1.0 if umbrella_up else 0.0, delta * 1.8)
	_umbrella.visible = _up > 0.25 and _grip[0] > 0.3
	_closed_umbrella.visible = not _umbrella.visible
	var hand: Transform3D = _hand_at[0] if _grip[0] > 0.3 else _skel.get_bone_global_pose(_bone["hand_L"])
	var inside: Vector3 = hand.origin + hand.basis * ((_rest["middle_L"] - _rest["hand_L"]) * 0.85 + _palm[0] * 0.030)
	if _umbrella.visible: # the shaft runs through the hand to a point above the head
		var above: Vector3 = Vector3(0.06 + 0.012 * sin(_clock * 1.1), _rest["crown"].y + _lift + 0.29, 0.06 + 0.012 * sin(_clock * 0.8))
		if _sit > 0.0:
			above += _skel.get_bone_pose_position(_bone["hips"]) - _rest["hips"]
		var shaft: Vector3 = (above - inside).normalized()
		var open := smoothstep(0.25, 1.0, _up)
		_umbrella.transform = Transform3D(_frame_up(shaft).scaled_local(Vector3(lerpf(0.15, 1.0, open), 1.0, lerpf(0.15, 1.0, open))), above)
	else:
		_closed_umbrella.transform = Transform3D(Basis.IDENTITY, inside)

func _frame_up(up: Vector3) -> Basis:
	var side := up.cross(Vector3.BACK).normalized()
	return Basis(side, up, side.cross(up))

func _place_held() -> void:
	if _beside:
		_beside.visible = _grip[0] > 0.4
		var at: Transform3D = _hand_at[0]
		var inside: Vector3 = at.origin + at.basis * ((_rest["middle_L"] - _rest["hand_L"]) * (0.95 if _beside_open else 0.85) + _palm[0] * (0.042 if _beside_open else 0.036))
		_beside.transform = Transform3D(Basis.IDENTITY, inside)
	if _held == null:
		return
	var acting := gesture in ACTS
	_held.visible = acting or _grip[1] > 0.4
	var hand := _skel.get_bone_global_pose(_bone["hand_R"]) if acting else _hand_at[1]
	var palm := hand.basis * _palm[1]
	var fingers: Vector3 = hand.basis * (_rest["middle_R"] - _rest["hand_R"])
	var left: float = _held.get_meta("left", 1.0)
	if _tool: # it stands up out of the fist on the side of the thumb
		var shaft: Vector3 = (hand.basis * (_rest["index_R"] - _rest["ring_R"])).slide(palm).normalized()
		_held.transform = Transform3D(Basis(shaft.cross(palm), shaft, palm), hand.origin + fingers * 0.95 + palm * 0.022)
	elif gesture in PHONES: # the screen looks back out of the palm, at its owner
		var up := fingers.normalized().lerp(Vector3.UP, 0.65).slide(palm).normalized()
		_held.transform = Transform3D(Basis(up.cross(-palm), up, -palm), hand.origin + fingers * 1.15 + palm * 0.026)
	elif cup: # upright, and tipped towards the mouth
		_held.transform = Transform3D(Basis.from_euler(Vector3(-0.75 * smoothstep(0.35, 1.0, bite), 0, 0)), hand.origin + fingers * 0.85 + palm * 0.036)
	elif fork: # points at the dish, then at the mouth
		var aims := Vector3(0.85, -0.55, 0.10).lerp(Vector3(0.45, 0.05, -0.90), smoothstep(0.0, 1.0, bite)).normalized()
		var side := aims.cross(Vector3.UP).normalized()
		_held.transform = Transform3D(Basis(aims, side.cross(aims), side), hand.origin + fingers * 0.95 + palm * 0.020)
	else: # food lies across the hand and turns its end to the mouth for a bite
		var turn := Basis.from_euler(Vector3(0.0, lerpf(0.30, -PI / 2.0 + 0.25, smoothstep(0.0, 1.0, bite)), 0.10))
		_held.transform = Transform3D(turn.scaled_local(Vector3(left, 1.0, 1.0)), hand.origin + fingers * 1.0 + palm * 0.038 + (Vector3(0, -0.035, 0.030) * smoothstep(0.0, 1.0, bite) if broad else Vector3.ZERO))
