extends Node3D
## The chef's big moments, seen from outside the cart: stunts, songs and jokes after a good streak, and
## tomatoes, kicks and flying spatulas when he boils over. Time, grill and customers wait meanwhile,
## and a click skips to the end.

const ModelLibrary = preload("res://scripts/world/model_library.gd")
const Rig = preload("res://scripts/world/character_rig.gd")
const CHEF := Vector3(-0.05, 0.0, -1.20)
const GRAVITY := 9.0
const DECIDE_SECONDS := 10.0
const STUNTS := ["juggle", "spatula", "drum", "chicken"]
## Three-ball cascade: seconds per beat, and how long a hand keeps each one
const BEAT := 0.33
const DWELL := 0.40

var crowd: Node3D
var station: Node3D
var player: Node3D
var chef: Node3D                 ## the rig
var camera: Camera3D
var running: String = ""
var _skip: bool = false
var _view: Array = [Vector3.ZERO, Vector3.ZERO, 50.0]
var _drift: Vector3 = Vector3.ZERO
var _room: float = 0.5           ## how close to the subject people may stand in front of it
var _shake: float = 0.0
var _last_stunt: String = ""
var _things: Array = []          ## props to clear away

func setup(the_crowd: Node3D, the_station: Node3D, the_player: Node3D) -> void:
	crowd = the_crowd
	station = the_station
	player = the_player
	chef = player.chef_visual.get_child(0)
	camera = Camera3D.new()
	camera.near = 0.05
	camera.far = 80.0
	add_child(camera)
	GameManager.temper.boiled_over.connect(_on_boiled_over)
	GameManager.temper.earned_show.connect(_on_earned_show)
	GameManager.temper.grumbled.connect(_on_grumbled)

func _input(event: InputEvent) -> void:
	if GameManager.show_running and (event is InputEventMouseButton and event.pressed or event.is_action_pressed("cancel") or event.is_action_pressed("ui_accept")):
		_skip = true
		get_viewport().set_input_as_handled()

func say(prefix: String, seconds: float = 3.0) -> void:
	GameManager.said.emit(null, Loc.line(prefix), seconds)

# --- what happens when --------------------------------------------------------------------------
func _on_grumbled(bad_ones: int) -> void:
	if bad_ones == 2:
		say("chef.grumble")
	elif bad_ones > 2:
		if crowd.talk.minors_at_counter():
			say("chef.kids")
		else:
			AudioManager.play("bleep")
			say("chef.curse")

func _on_earned_show() -> void:
	var streak: int = GameManager.temper.streak
	GameManager.offer({"kind": "show", "title": tr("show.title").format({"count": streak}), "seconds": DECIDE_SECONDS,
		"options": [tr("show.stunt"), tr("show.song"), tr("show.joke")], "icons": ["stunt", "song", "joke"],
		"pick": func(i: int) -> void: perform(["stunt", "song", "joke"][i]), "ignored": func() -> void: pass})

func _on_boiled_over() -> void:
	var target: Node3D = crowd.talk.troll()
	if target == null and crowd.talk.minors_at_counter(): # never in front of the young ones
		say("chef.kids", 4.0)
		GameManager.temper.cool_down(0.35, 0.05)
		return
	var ways := ["throw", "kick", "calm"] if target else ["fling", "shout", "calm"]
	var offered: bool = GameManager.current_state == GameManager.GameState.GAMEPLAY_COOKING and GameManager.offer({"kind": "temper", "title": tr("temper.title"), "seconds": DECIDE_SECONDS,
		"options": ways.map(func(way: String) -> String: return tr("temper." + way)), "icons": ways,
		"pick": func(i: int) -> void: lose_it(ways[i], target), "ignored": func() -> void: lose_it(ways[randi() % 2], target, true)})
	if not offered:
		GameManager.temper.cool_down(0.5)

## way: throw, kick, fling, shout or calm. snapped: nobody held him back in time.
func lose_it(way: String, target: Node3D, snapped: bool = false) -> void:
	var temper: Node = GameManager.temper
	if target and (not is_instance_valid(target) or target.role != "troll" or target.is_minor() or target.party.state != "order"):
		target = null # served, or gone, in the meantime
	if target == null and way in ["throw", "kick"]:
		way = "fling"
	if snapped:
		temper.streak = 0
	if way == "calm":
		temper.cool_down(0.25, 0.10)
		say("chef.calm", 4.0)
		AudioManager.play("breath")
		if target:
			crowd.talk.after(2.0, crowd.talk.give_up.bind(target))
		return
	temper.cool_down(0.0, -0.15 if snapped else 0.05)
	perform(way, target)

# --- running a show -------------------------------------------------------------------------------
func perform(what: String, target: Node3D = null) -> void:
	if GameManager.show_running or station == null or not station.is_active:
		return
	GameManager.show_running = true
	running = what
	_skip = false
	station.leave_stage(true)
	player.chef_visual.top_level = true
	player.chef_visual.visible = true
	_place_chef(CHEF, 0.0)
	chef.cooking = false
	chef.look = Vector2.ZERO
	chef.sour = 0.0 if what in ["stunt", "song", "joke"] else 1.0
	match what:
		"stunt": await _stunt()
		"song": await _song()
		"joke": await _joke()
		"throw": await _throw(target)
		"kick": await _kick(target)
		"fling": await _fling()
		"shout": await _shout()
	_end()

func _clear_things() -> void:
	for thing in _things:
		if is_instance_valid(thing):
			thing.queue_free()
	_things.clear()

func _end() -> void:
	_clear_things()
	for p in crowd.people:
		p.faded = false
		p.quiet_bubble(p == crowd.talk.speaking)
	chef.hold(null)
	chef.start_gesture("", 0.0)
	chef.talking = false
	chef.cooking = true
	chef.sour = 0.0
	player.chef_visual.top_level = false
	player.chef_visual.transform = Transform3D.IDENTITY
	player.chef_visual.visible = false
	running = ""
	GameManager.show_running = false
	station.leave_stage(false)
	GameManager.said.emit(null, "", 0.0)
	for entry in crowd.parties: # whoever was talking goes on where they stopped
		if entry.state != "show" and entry.leader() != crowd.talk.speaking:
			entry.chatting = false

func _place_chef(at: Vector3, yaw: float) -> void:
	player.chef_visual.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	chef.position = Vector3.ZERO
	chef.rotation = Vector3.ZERO

## Cuts to a new view. drift: how the camera glides, in metres per second.
## room: a long view over many heads keeps everybody further away than this.
func _shot(from: Vector3, to: Vector3, fov: float = 46.0, drift: Vector3 = Vector3.ZERO, room: float = 0.5) -> void:
	_room = room
	_view = [from, to, fov]
	_drift = drift
	_aim_camera()
	camera.make_current()

func _aim_camera() -> void:
	camera.fov = _view[2]
	camera.position = _view[0] + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.05
	camera.look_at(_view[1])

func _process(delta: float) -> void:
	if running.is_empty():
		return
	_shake = maxf(0.0, _shake - delta * 2.2)
	_view[0] += _drift * delta
	_aim_camera()
	# Nobody stands in the picture, and nobody orders just now
	var from: Vector3 = _view[0]
	var to: Vector3 = _view[1]
	for p in crowd.people:
		var line := Vector2(to.x - from.x, to.z - from.z)
		var at := Vector2(p.position.x - from.x, p.position.z - from.z)
		var reach := line.length()
		var along := at.dot(line) / maxf(0.01, reach)
		var aside := absf(at.cross(line)) / maxf(0.01, reach)
		p.faded = p.party.state != "show" and (at.length() < 0.8 or along > -0.3 and along < reach - _room and aside < 0.38 + 0.20 * maxf(0.0, along))
		p.quiet_bubble(true)

## Lets some seconds of the show pass; each(t) is called every frame. Skipping jumps to the end.
func _play(seconds: float, each: Callable = Callable()) -> void:
	var t := 0.0
	while t < seconds and not _skip:
		if each.is_valid():
			each.call(t)
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.1)
	if each.is_valid():
		each.call(seconds)

func _thing(object: String, model: String = "show") -> MeshInstance3D:
	var mi := ModelLibrary.prop(self, model, object)
	_things.append(mi)
	return mi

# --- good days ------------------------------------------------------------------------------------
func _front() -> void:
	_shot(Vector3(1.25, 1.72, 1.35), Vector3(-0.02, 1.48, -1.15), 38.0, Vector3(-0.10, 0.03, 0.0))

func _crowd_view() -> void:
	_shot(Vector3(1.15, 2.05, -2.35), Vector3(-0.35, 1.25, 3.2), 58.0, Vector3(-0.15, 0.0, 0.10), 9.0)

func _finish_show() -> void:
	_clear_things()
	chef.hold(null)
	chef.talking = false
	_crowd_view()
	AudioManager.play("cheer")
	crowd.social.applaud("cheer", CHEF)
	chef.start_gesture("bow", 3.4)
	var fans: int = crowd.watching().size()
	var amount := snappedf(1.0 + 0.75 * fans + 0.25 * clampi(GameManager.temper.streak, 0, 20), 0.25)
	var coins := []
	for i in mini(4 + fans, 14):
		coins.append([_thing("Coin"), Vector3(randf_range(-2.0, 2.0), 1.3, randf_range(2.2, 4.0)), Vector3(randf_range(-0.7, 0.6), 1.10, randf_range(-0.25, 0.25)), randf() * 0.8])
	await _play(2.6, func(t: float) -> void:
		for c: Array in coins:
			var way := clampf((t - c[3]) / 0.8, 0.0, 1.0)
			c[0].visible = way > 0.0
			c[0].position = c[1].lerp(c[2], way) + Vector3.UP * sin(way * PI) * 0.8
			c[0].rotation = Vector3(t * 9.0, t * 4.0, 0.0) if way < 1.0 else Vector3.ZERO)
	GameManager.add_tips(amount)
	GameManager.temper.feel(0.15)
	AudioManager.play_coin_register()
	station.toast(tr("show.tips").format({"amount": "%.2f" % amount}))

func _stunt() -> void:
	var choices: Array = STUNTS.filter(func(s: String) -> bool: return s != _last_stunt)
	_last_stunt = choices.pick_random()
	_front()
	say("chef.stunt", 2.4)
	match _last_stunt:
		"juggle": await _juggle()
		"spatula": await _spin_spatula()
		"drum":
			chef.hold(ModelLibrary.mesh("show", "Spatula"), true)
			chef.start_gesture("drum", 9.0)
			var beat := [0.0]
			await _play(4.6, func(t: float) -> void:
				if t >= beat[0] and not _skip:
					beat[0] = t + [0.18, 0.18, 0.36].pick_random()
					AudioManager.play("drum", randf_range(0.8, 1.4)))
		"chicken":
			chef.start_gesture("chicken", 9.0)
			AudioManager.play("hum", 1.3)
			await _play(4.6)
	await _finish_show()

## Sausages; knives once he is really on a roll.
func _juggle() -> void:
	var sharp: bool = GameManager.temper.streak >= 10
	var props := []
	for i in 3:
		props.append(_thing("Knife") if sharp else _thing("Sausage", "kitchen"))
	chef.start_gesture("juggle", 9.0)
	var hand_in := Vector3(0.11, 1.16, 0.40)
	var hand_out := Vector3(0.27, 1.18, 0.37)
	var flight := 3.0 * BEAT - DWELL
	var up := GRAVITY * flight / 2.0
	var side := func(at: Vector3, left: bool) -> Vector3: return at if left else Vector3(-at.x, at.y, at.z)
	var scoop := func(way: float, left: bool) -> Vector3: return side.call(hand_out.lerp(hand_in, way) - Vector3(0, 0.07 * sin(way * PI), 0), left)
	await _play(5.0, func(t: float) -> void:
		for i in 3:
			var clock := t / BEAT + i # one throw per beat, left and right in turn
			var throws := floori(clock / 3.0)
			var since := (clock - throws * 3.0) * BEAT
			var from_left := (throws * 3 - i) % 2 == 0
			var at: Vector3
			if since < flight:
				at = (side.call(hand_in, from_left) as Vector3).lerp(side.call(hand_out, not from_left), since / flight)
				at.y += up * since - 0.5 * GRAVITY * since * since
			else:
				at = scoop.call((since - flight) / DWELL, not from_left)
			props[i].global_position = chef.to_global(at + Vector3(0, 0.03, 0.02))
			props[i].rotation = Vector3((t + i * 0.37) * 9.5, 0.3, 0.2 * i)
		for hand in 2: # a hand keeps one for DWELL seconds out of every two beats
			var clock := fposmod(t / BEAT + (0.0 if hand == 0 else 1.0), 2.0) * BEAT
			var holding := clock - (2.0 * BEAT - DWELL)
			chef.juggling[hand] = scoop.call(holding / DWELL, hand == 0) if holding >= 0.0 else side.call(hand_in.lerp(hand_out, clock / (2.0 * BEAT - DWELL)), hand == 0))

## Up it goes, twice, turning all the way.
func _spin_spatula() -> void:
	var tool := _thing("Spatula")
	chef.start_gesture("juggle", 9.0)
	var hand := Vector3(-0.24, 1.18, 0.38)
	var flight := 0.80
	await _play(4.2, func(t: float) -> void:
		var since := fmod(t, 1.15)
		var at := hand
		var turn := 0.0
		if since > 0.35:
			var air := since - 0.35
			at.y += GRAVITY * 0.5 * air * (flight - air)
			turn = TAU * 2.0 * air / flight
		else:
			at.y -= 0.10 * sin(since / 0.35 * PI)
		chef.juggling[1] = Vector3(hand.x, minf(at.y, hand.y + 0.10), hand.z)
		chef.juggling[0] = Vector3(0.30, 1.12 + 0.05 * sin(t * 3.0), 0.34)
		chef.look = Vector2(-0.15, clampf((1.5 - at.y) * 0.5, -0.5, 0.2))
		tool.global_position = chef.to_global(at + Vector3(0.0, 0.06, 0.03))
		tool.rotation = Vector3(-turn, 0.0, 0.25))
	chef.look = Vector2.ZERO

func _song() -> void:
	_front()
	chef.hold(ModelLibrary.mesh("show", "Spatula"), true)
	chef.start_gesture("sing", 20.0)
	AudioManager.play("hum")
	var words := Loc.line("chef.song").split("~")
	for i in words.size():
		GameManager.said.emit(null, words[i], 3.0)
		if i == 1:
			_shot(Vector3(-1.0, 1.55, 0.95), Vector3(0.0, 1.50, -1.15), 40.0, Vector3(0.12, 0.0, 0.0))
		await _play(2.8)
	AudioManager.stop("hum")
	await _finish_show()

func _joke() -> void:
	_front()
	chef.talking = true
	var words := Loc.line("chef.joke").split("~")
	GameManager.said.emit(null, words[0], 3.2)
	await _play(3.2)
	_shot(Vector3(0.50, 1.60, 0.55), Vector3(-0.03, 1.56, -1.15), 38.0)
	GameManager.said.emit(null, words[1], 3.0)
	await _play(1.7)
	chef.talking = false
	chef.laugh(1.6)
	crowd.social.applaud("laugh", CHEF)
	AudioManager.play("laugh")
	await _play(1.0)
	await _finish_show()

# --- bad days -------------------------------------------------------------------------------------
func _remember(target: Node3D, what: String) -> void:
	GameManager.guests.remember(target)
	target.guest["marks"] = [what]
	target.guest["hearts"] = mini(int(target.guest["hearts"]), 0) - 2

func _throw(target: Node3D) -> void:
	GameManager.temper.thrown += 1
	crowd.take_out(target.party)
	_remember(target, "tomato")
	target.facing = PI
	target.rig.start_gesture("", 0.0)
	target.rig.look = Vector2.ZERO
	var from_x := clampf(target.position.x * 0.6, -0.5, 0.5)
	_place_chef(Vector3(from_x, 0.0, -1.15), atan2(target.position.x - from_x, target.position.z + 1.15))
	chef.hold(ModelLibrary.mesh("show", "Tomato"))
	chef.start_gesture("throw", 3.0)
	# The chef's angry face, from where the customer stands
	_shot(Vector3(target.position.x * 0.5 + 0.55, 1.62, 1.35), Vector3(from_x - 0.05, 1.42, -1.15), 33.0, Vector3(-0.08, 0.0, -0.20))
	say("chef.throw", 2.2)
	await _play(Rig.moment("throw"))
	var tomato := _thing("Tomato")
	var start: Vector3 = chef.hand_position()
	chef.hold(null)
	AudioManager.play("whoosh")
	var face: Vector3 = target.rig.face_position()
	_shot(Vector3(target.position.x + 0.62, face.y + 0.06, target.position.z - 1.10), face + Vector3(0, -0.07, -0.05), 40.0)
	await _play(0.34, func(t: float) -> void:
		var way := t / 0.34
		tomato.global_position = start.lerp(face, way) + Vector3.UP * sin(way * PI) * 0.15
		tomato.rotation = Vector3(t * 20.0, t * 7.0, 0.0))
	tomato.visible = false
	target.rig.talking = false
	target.rig.stick(ModelLibrary.mesh("show", "Splat"))
	target.rig.sour = 1.0
	AudioManager.play("splat")
	_shake = 1.0
	GameManager.said.emit(target, Loc.line("bark.victim"), 2.4)
	var drops := []
	for i in 14:
		drops.append([_thing("Drop"), Vector3(randf_range(-1.5, 1.5), randf_range(0.4, 2.4), randf_range(-1.6, -0.2))])
	var splash := func(t: float) -> void:
		for d: Array in drops:
			d[0].global_position = face + d[1] * t + Vector3.DOWN * GRAVITY * 0.5 * t * t
			d[0].visible = d[0].global_position.y > 0.0
	await _play(0.9, splash)
	target.rig.start_gesture("upset", 3.0)
	await _play(1.3, func(t: float) -> void: splash.call(0.9 + t))
	crowd.social.applaud("laugh", target.position, 7.0)
	AudioManager.play("laugh")
	_crowd_view()
	await _play(1.6)
	target.rig.start_gesture("", 0.0)
	crowd.send_off(target.party)
	crowd.talk.cause_chaos()

func _kick(target: Node3D) -> void:
	GameManager.temper.kicked += 1
	crowd.take_out(target.party)
	_remember(target, "kicked")
	crowd.people.erase(target) # flies without steering
	var from: Vector3 = target.position
	var side := -1.0 if from.x > 0.5 else 1.0 # film from where there is room
	target.rotation.y = 0.0 # never saw it coming
	target.facing = 0.0
	target.rig.walking = false
	target.rig.talking = true
	_place_chef(Vector3(from.x, 0.0, from.z - 0.62), 0.0)
	chef.start_gesture("kick", 3.0)
	_shot(Vector3(from.x + 2.1 * side, 1.15, from.z + 1.5), Vector3(from.x, 0.95, from.z - 0.1), 48.0, Vector3(-0.25 * side, 0.0, 0.0))
	say("chef.kick", 2.2)
	await _play(Rig.moment("kick"))
	AudioManager.play("boing")
	_shake = 1.0
	target.rig.talking = false
	target.rig.sit_height = 0.5
	target.rig.start_gesture("flail", 9.0)
	GameManager.said.emit(target, Loc.line("bark.flying"), 1.6)
	var landing: Vector3 = crowd.landing_place(from)
	var air := 1.35
	var middle := Vector3(0, 0.95, 0)
	var fly := func(t: float) -> void:
		var way := t / air
		target.position = from.lerp(landing, way) + Vector3.UP * sin(way * PI) * 2.3
		target.rotation.y = atan2(landing.x - from.x, landing.z - from.z)
		target.rig.rotation.x = TAU * way # head over heels, around the middle
		target.rig.position = middle - Basis(Vector3.RIGHT, TAU * way) * middle
	await _play(0.45, fly)
	_shot(from + Vector3(-0.9 * side, 2.2, 0.5), target.position + Vector3(0, 0.9, 0), 52.0, Vector3.ZERO, 9.0)
	await _play(air - 0.45, func(t: float) -> void:
		fly.call(0.45 + t)
		_view[1] = target.position + Vector3(0, 0.8, 0))
	target.rig.rotation.x = 0.0
	target.rig.position = Vector3.ZERO
	target.position = landing
	target.rig.stand_up_now()
	target.rig.start_gesture("get_up", Rig.length("get_up"))
	AudioManager.play("thud")
	_shake = 0.6
	var away := (landing - from).normalized()
	_shot(landing + away * 2.3 + Vector3(away.z, 0, -away.x) * 1.7 + Vector3(0, 1.25, 0), landing + Vector3(0, 0.45, 0), 50.0, Vector3.ZERO, 0.7)
	crowd.social.applaud("laugh", landing, 9.0)
	await _play(1.1)
	AudioManager.play("laugh")
	GameManager.said.emit(target, Loc.line("bark.landed"), 2.4)
	await _play(Rig.length("get_up") - 1.2, func(t: float) -> void: _view[1] = landing + Vector3(0, 0.45 + 0.55 * smoothstep(0.3, 2.6, t), 0))
	target.rig.start_gesture("", 0.0)
	crowd.people.append(target)
	crowd.send_off(target.party)
	crowd.talk.cause_chaos()

func _fling() -> void:
	GameManager.temper.thrown += 1
	chef.hold(ModelLibrary.mesh("show", "Spatula"), true)
	chef.start_gesture("throw", 3.0)
	_front()
	say("chef.fling", 2.4)
	await _play(Rig.moment("throw"))
	chef.hold(null)
	AudioManager.play("whoosh")
	var tool := _thing("Spatula")
	tool.scale = Vector3.ONE * 1.4 # easier to follow across the street
	var start: Vector3 = chef.hand_position()
	var goal: Vector3 = crowd.landing_place(Vector3(0, 0, 1.7)) + Vector3(0, 0.03, 0)
	for p in crowd.people: # heads down along the way
		if not p.is_walking() and not p.is_eating() and p.seat_height == 0.0 and Geometry2D.get_closest_point_to_segment(Vector2(p.position.x, p.position.z), Vector2(start.x, start.z), Vector2(goal.x, goal.z)).distance_to(Vector2(p.position.x, p.position.z)) < 1.9:
			p.rig.start_gesture("duck", 2.1)
			if randf() < 0.3:
				p.bark(Loc.line("bark.duck"))
	_shot(Vector3(3.3, 1.9, 4.4), Vector3(-0.1, 1.4, 0.2), 55.0)
	await _play(1.2, func(t: float) -> void:
		var way := t / 1.2
		tool.global_position = start.lerp(goal, way) + Vector3.UP * sin(way * PI) * 1.5
		tool.rotation = Vector3(t * 17.0, 0.4, 0.3)
		_view[1] = Vector3(-0.1, 1.4, 0.2).lerp(goal + Vector3(0, 0.5, 0), smoothstep(0.35, 1.0, way)))
	tool.global_position = goal
	tool.rotation = Vector3(PI / 2, 0.8, 0)
	AudioManager.play("clang")
	crowd.social.applaud("laugh", goal, 5.0)
	await _play(1.5)

func _shout() -> void:
	chef.start_gesture("upset", 9.0)
	_shot(Vector3(0.45, 1.55, 0.75), Vector3(-0.03, 1.50, -1.15), 42.0, Vector3(0.0, 0.0, -0.25))
	say("chef.shout", 3.4)
	for i in 3:
		AudioManager.play("bleep", randf_range(0.9, 1.1))
		_shake = 0.8
		await _play(0.75)
	for p in crowd.people:
		if not p.is_walking() and randf() < 0.5:
			p.emote(["😮", "😳", "🙊"].pick_random())
	_crowd_view()
	await _play(1.5)
