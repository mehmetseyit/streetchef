extends Node3D
## The body of a person, animated from code. Characters face +Z and every bone rests with an identity
## rotation, so a pose is a plain Euler rotation: -X swings a limb forward, +X backward. Hands reach
## for points in space (see _reach), which gives eating, waving, phoning and so on from a few targets.

const Builder = preload("res://scripts/world/person_builder.gd")
const STRIDE := 1.05 ## metres covered by one full left+right step cycle

enum {HIPS, SPINE, HEAD, EYES, BROWS, MOUTH, MOUTH_OPEN, ARM_L, FORE_L, ARM_R, FORE_R, LEG_L, SHIN_L, LEG_R, SHIN_R}

var walking: bool = false
var walk_speed: float = 1.2
var cooking: bool = false
var sit_height: float = 0.0      ## height of the seat, 0 = standing
var talking: bool = false
var eating: bool = false
var bite: float = 0.0            ## 0 = food at the chest, 1 = at the mouth
var laughing: float = 0.0        ## seconds left
var gesture: String = ""         ## wave, phone, photo, clap, dance, point, think
var gesture_time: float = 0.0    ## seconds left
var look: Vector2 = Vector2.ZERO ## extra head turn (yaw, pitch)

var _skel: Skeleton3D
var _rest: PackedVector3Array
var _phase: float = 0.0
var _clock: float = 0.0
var _walk: float = 0.0
var _sit: float = 0.0
var _blink: float = 0.0
var _mouth: float = 0.0
var _laugh: float = 0.0
var _head := Vector2.ZERO
var _lean: float = 0.0
var _front: float = 0.12
var _height: float = 1.0
var _hand: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  ## smoothed targets, left and right
var _grip: Array[float] = [0.0, 0.0]                      ## how much each hand follows its target
var _held: MeshInstance3D = null
var _carries_bag: bool = false                            ## the left hand is taken
var _task: int = -1
var _prepared: Dictionary = {}

## immediate: build now; otherwise on a worker thread, and the body appears a few frames later.
static func create(parent: Node3D, person_look: Dictionary, immediate: bool = true) -> Node3D:
	var rig: Node3D = (load("res://scripts/world/character_rig.gd") as GDScript).new()
	rig.name = "CharacterRig"
	rig._clock = randf() * 10.0
	for bag in ["bag_briefcase", "bag_handbag", "bag_shopping", "bag_skateboard"]:
		rig._carries_bag = rig._carries_bag or person_look["parts"].has(bag)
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

func _assemble() -> void:
	_rest = _prepared["rest"]
	_lean = _prepared["lean"]
	_front = _prepared["front"]
	_height = _prepared["height"]
	scale = Vector3.ONE * _height
	_skel = Skeleton3D.new()
	var skin := Skin.new()
	for i in Builder.BONES.size():
		var parent_bone: int = Builder.BONES[i][1]
		_skel.add_bone(Builder.BONES[i][0])
		_skel.set_bone_parent(i, parent_bone)
		var offset := _rest[i] - (_rest[parent_bone] if parent_bone >= 0 else Vector3.ZERO)
		_skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, offset))
		_skel.set_bone_pose_position(i, offset)
		skin.add_bind(i, Transform3D(Basis.IDENTITY, -_rest[i]))
	_skel.set_bone_pose_scale(MOUTH_OPEN, Vector3.ONE * 0.01)
	add_child(_skel)
	var body := MeshInstance3D.new()
	body.mesh = Builder.finish(_prepared)
	body.skin = skin
	_skel.add_child(body)
	body.skeleton = body.get_path_to(_skel)
	_prepared = {}

func is_ready() -> bool:
	return _skel != null

## Height of the top of the head, for bubbles.
func top() -> float:
	return 1.72 * _height

func start_gesture(what: String, seconds: float) -> void:
	gesture = what
	gesture_time = seconds

func laugh(seconds: float = 1.6) -> void:
	laughing = seconds

## Puts a small prop in the right hand; null empties it.
func hold(mesh: Mesh) -> void:
	if _held:
		_held.queue_free()
		_held = null
	if mesh:
		_held = MeshInstance3D.new()
		_held.mesh = mesh
		add_child(_held)

func shrink_held(left: float) -> void:
	if _held:
		_held.set_meta("left", left)

func _pose(bone: int, x: float, y: float = 0.0, z: float = 0.0) -> void:
	_skel.set_bone_pose_rotation(bone, Quaternion.from_euler(Vector3(x, y, z)))

func _process(delta: float) -> void:
	if _skel == null:
		if _task != -1 and WorkerThreadPool.is_task_completed(_task):
			ready_now()
		else:
			return
	if not is_visible_in_tree():
		return
	_clock += delta
	gesture_time = maxf(0.0, gesture_time - delta)
	if gesture_time == 0.0:
		gesture = ""
	laughing = maxf(0.0, laughing - delta)
	_walk = move_toward(_walk, 1.0 if walking else 0.0, delta * 5.0)
	_sit = move_toward(_sit, 1.0 if sit_height > 0.0 and not walking else 0.0, delta * 2.5)
	_laugh = move_toward(_laugh, 1.0 if laughing > 0.0 else 0.0, delta * 5.0)
	_phase = fmod(_phase + delta * walk_speed / (STRIDE * _height) * TAU, TAU) if _walk > 0.0 else 0.0
	var w := _walk
	var idle := 1.0 - w
	var s := sin(_phase)
	var c := cos(_phase)
	var breathe := sin(_clock * 1.9)
	var chuckle := absf(sin(_clock * 13.0)) * _laugh
	var dance := 1.0 if gesture == "dance" else 0.0
	var beat := _clock * 7.6

	# Legs and hips
	var seat := smoothstep(0.0, 1.0, _sit)
	_pose(LEG_L, -s * 0.50 * w - 1.42 * seat - maxf(0.0, sin(beat * 0.5)) * 0.35 * dance, 0.0, 0.10 * seat)
	_pose(LEG_R, s * 0.50 * w - 1.42 * seat - maxf(0.0, -sin(beat * 0.5)) * 0.35 * dance, 0.0, -0.10 * seat)
	_pose(SHIN_L, (0.10 + maxf(0.0, c) * 0.85) * w + 1.36 * seat + maxf(0.0, sin(beat * 0.5)) * 0.6 * dance)
	_pose(SHIN_R, (0.10 + maxf(0.0, -c) * 0.85) * w + 1.36 * seat + maxf(0.0, -sin(beat * 0.5)) * 0.6 * dance)
	var sway := sin(_clock * 0.55) * 0.03 * idle * (1.0 - seat)
	_pose(HIPS, 0.03 * w, s * 0.07 * w + sin(beat * 0.5) * 0.25 * dance, sway * 0.6)
	var bob := absf(c) * 0.030 * w - 0.012 * w + absf(sin(beat * 0.5)) * 0.035 * dance
	var down := (sit_height / _height + 0.085 - _rest[HIPS].y) * seat if sit_height > 0.0 else -0.2 * seat
	_skel.set_bone_pose_position(HIPS, _rest[HIPS] + Vector3(sway, bob + down, 0.0))
	_pose(SPINE, 0.012 * breathe * idle + 0.02 * w - 0.10 * _laugh + chuckle * 0.07, -s * 0.14 * w - sin(beat * 0.5) * 0.2 * dance, -sway * 0.8)

	# Head and face
	var nod := sin(_clock * 6.1) * 0.05 * _mouth
	_head = _head.lerp(look, minf(1.0, delta * 6.0))
	_pose(HEAD, 0.02 * breathe * idle + nod - 0.16 * _laugh + _head.y + 0.10 * bite, (sin(_clock * 0.7) * 0.10 * idle if look == Vector2.ZERO else 0.0) + s * 0.06 * w + _head.x, sin(beat * 0.5) * 0.10 * dance)
	_blink -= delta
	if _blink < -0.12:
		_blink = randf_range(1.6, 5.0)
	var squint := 0.12 if _blink < 0.0 else lerpf(1.0, 0.35, _laugh)
	_skel.set_bone_pose_scale(EYES, Vector3(1.0, squint, 1.0))
	var chatter := absf(sin(_clock * 11.0) * sin(_clock * 4.3 + 1.0))
	var open := maxf(chatter if talking else 0.0, _laugh * (0.75 + chuckle * 0.25))
	if eating:
		open = maxf(open * (1.0 - bite), smoothstep(0.35, 0.8, bite) * 0.9)
		if bite < 0.3: # chewing
			open = maxf(open, 0.0)
	_mouth = lerpf(_mouth, open, minf(1.0, delta * 18.0))
	_skel.set_bone_pose_scale(MOUTH_OPEN, Vector3(maxf(0.01, minf(1.0, _mouth * 3.0) * (0.7 + 0.3 * _laugh)), maxf(0.01, _mouth), maxf(0.01, minf(1.0, _mouth * 3.0))))
	var chew := sin(_clock * 9.0) * 0.18 if eating and bite < 0.3 and not talking else 0.0
	_skel.set_bone_pose_scale(MOUTH, Vector3(1.0 - 0.1 * _mouth, 1.0 + chew, 1.0))
	_skel.set_bone_pose_position(BROWS, _rest[BROWS] - _rest[HEAD] + Vector3(0.0, 0.010 * _mouth + 0.012 * _laugh, 0.0))

	# Arms: walking swing first, then hands that have something to do
	if cooking:
		var chop := sin(_clock * 4.2)
		_pose(SPINE, 0.10, 0.0)
		_pose(ARM_L, -0.72, 0.0, -0.10)
		_pose(FORE_L, -1.12, -0.45)
		_pose(ARM_R, -0.80 + chop * 0.05, 0.0, 0.10)
		_pose(FORE_R, -1.12 + chop * 0.12, 0.45)
		_pose(HEAD, 0.16, sin(_clock * 0.8) * 0.18)
		return
	var hang := _lean + 0.03 + 0.012 * breathe * idle
	_pose(ARM_L, s * 0.42 * w - 0.35 * seat, 0.0, hang)
	_pose(ARM_R, -s * 0.42 * w - 0.35 * seat, 0.0, -hang)
	_pose(FORE_L, -0.16 - (0.22 + 0.16 * -s) * w - 0.55 * seat, 0.0, -_lean * 0.5)
	_pose(FORE_R, -0.16 - (0.22 + 0.16 * s) * w - 0.55 * seat, 0.0, _lean * 0.5)
	_place_hands(delta, beat)
	_place_held()

func _mouth_point() -> Vector3:
	return _rest[MOUTH] + Vector3(0.0, 0.0, 0.055)

func _place_hands(delta: float, beat: float) -> void:
	var aim: Array = [null, null] # left, right; relative to the unposed body
	var chest := Vector3(0.0, 1.06, _front + 0.13)
	if _held or eating:
		aim[1] = chest.lerp(_mouth_point() + Vector3(-0.015, -0.045, 0.060), smoothstep(0.0, 1.0, bite)) + Vector3(-0.09 * (1.0 - bite), 0.0, 0.0)
	elif talking: # talking hands
		aim[1] = chest + Vector3(-0.15 + 0.06 * sin(_clock * 2.3), 0.02 + 0.07 * sin(_clock * 3.7), 0.05)
	if talking and sin(_clock * 0.9) > 0.1:
		aim[0] = chest + Vector3(0.16 + 0.06 * sin(_clock * 2.9 + 1.0), 0.0 + 0.07 * sin(_clock * 3.1), 0.04)
	match gesture:
		"wave": aim[1] = Vector3(-0.36 + 0.07 * sin(_clock * 11.0), 1.62, 0.10)
		"phone": aim[1] = Vector3(-0.07, 1.20, _front + 0.21)
		"photo":
			aim[0] = Vector3(0.08, 1.46, 0.42)
			aim[1] = Vector3(-0.08, 1.46, 0.42)
		"selfie": aim[1] = Vector3(-0.16, 1.58, 0.44)
		"clap":
			var gap := 0.05 + 0.09 * absf(sin(_clock * 10.0))
			aim[0] = Vector3(gap, 1.16, _front + 0.18)
			aim[1] = Vector3(-gap, 1.16, _front + 0.18)
		"dance":
			aim[0] = Vector3(0.30, 1.38 + 0.16 * sin(beat), 0.16)
			aim[1] = Vector3(-0.30, 1.38 - 0.16 * sin(beat), 0.16)
		"point": aim[1] = Vector3(-0.20, 1.26, 0.50)
		"think": aim[1] = Vector3(-0.05, 1.27, _front + 0.09)
		"horns": aim[1] = Vector3(-0.30, 1.66, 0.14)
	if _carries_bag:
		aim[0] = null
	for side in 2:
		var wants: bool = aim[side] != null
		if wants:
			_hand[side] = aim[side] if _grip[side] < 0.02 else _hand[side].lerp(aim[side], minf(1.0, delta * 12.0))
		_grip[side] = move_toward(_grip[side], 1.0 if wants else 0.0, delta * 4.0)
		if _grip[side] > 0.0:
			_reach(side, _hand[side], smoothstep(0.0, 1.0, _grip[side]))

## Bends one arm so the hand gets to a point near the body.
func _reach(side: int, target: Vector3, amount: float) -> void:
	var arm := ARM_L if side == 0 else ARM_R
	var fore := arm + 1
	var way := 1.0 if side == 0 else -1.0
	var upper := _rest[fore] - _rest[arm]
	var lower := Vector3(0.026 * way, -0.255, 0.0)
	var a := upper.length()
	var b := lower.length()
	var to := target - _rest[arm]
	var d := clampf(to.length(), 0.12, a + b - 0.004)
	var dir := to.normalized()
	var bend := (Vector3(0.55 * way, -1.0, -0.35)).slide(dir).normalized() # elbows point down and out
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var elbow := dir * along + bend * sqrt(maxf(0.0, a * a - along * along))
	var q_arm := Quaternion(upper.normalized(), elbow.normalized())
	var q_fore := q_arm.inverse() * Quaternion(lower.normalized(), (dir * d - elbow).normalized())
	_skel.set_bone_pose_rotation(arm, _skel.get_bone_pose_rotation(arm).slerp(q_arm, amount))
	_skel.set_bone_pose_rotation(fore, _skel.get_bone_pose_rotation(fore).slerp(q_fore, amount))

func _place_held() -> void:
	if _held == null:
		return
	var hand := _skel.get_bone_global_pose(FORE_R)
	var at := hand * Vector3(-0.026, -0.262, 0.0)
	var turn := Basis.IDENTITY
	var left: float = _held.get_meta("left", 1.0)
	if gesture in ["phone", "photo", "selfie"]:
		turn = Basis.from_euler(Vector3(-0.35 if gesture == "phone" else 0.0, PI, 0.0))
		at += Vector3(0.02 if gesture != "photo" else 0.08, 0.05, 0.015)
	else:
		# Food lies across the chest and turns its end to the mouth for a bite
		turn = Basis.from_euler(Vector3(0.0, lerpf(0.25, -PI / 2.0 + 0.1, bite), 0.0))
		at += Vector3(0.03 * (1.0 - bite), 0.030, 0.035)
	_held.transform = Transform3D(turn.scaled_local(Vector3(left, 1.0, 1.0)), at)
