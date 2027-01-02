extends RefCounted
## The chef leaves his cart with style, struts to the side street and dances there with three friends who
## know the steps. Movements are motion capture, music and steps share one tempo, and the camera cuts on
## the beat. show.gd owns the camera and the clock.

const Rig = preload("res://scripts/world/character_rig.gd")
const Wardrobe = preload("res://scripts/world/wardrobe.gd")
const GameData = preload("res://scripts/core/game_data.gd")
## walk, beats: the music before and during the dance (as in art/scripts/dance_music.py); cut: beats between two camera angles
const DANCES := {"dance_street": {"walk": 24, "beats": 24, "cut": 4}, "dance_bolly": {"walk": 16, "beats": 20, "cut": 4}, "dance_pop": {"walk": 24, "beats": 24, "cut": 4}, "dance_swing": {"walk": 40, "beats": 40, "cut": 8}}
const FLOOR := Vector3(-5.2, 0.0, 0.10)     ## the chef's place, facing the square
const CREW := [Vector3(-1.10, 0, -1.0), Vector3(1.10, 0, -1.0), Vector3(0, 0, -2.0)]
const MIDDLE := Vector3(0.0, 0.0, -0.9)
const ROOM := 2.5
const PASSAGE := -1.55                      ## the way out between the cart and the shops
const DANCERS := ["dancer", "student", "barista", "street_performer", "musician", "jogger", "artist", "model", "partygoer", "fitness_coach"]
const SHIRTS := ["#18806F", "#D8452E", "#F2C14E", "#3C5A9A"]
const CREW_WALK := 3.1                      ## metres the friends walk to their places

var show: Node3D
var chef: Node3D
var crew: Array = []
var _follow: Vector3                        ## where the chef is, smoothed for the camera
var _last: String = ""

func _init(the_show: Node3D) -> void:
	show = the_show

func run(which: String = "") -> void:
	chef = show.chef
	var choices: Array = DANCES.keys().filter(func(id: String) -> bool: return id != _last)
	_last = which if which else choices.pick_random()
	var dance: Dictionary = DANCES[_last]
	var beat: float = Rig.beat(_last)
	show.crowd.open_stage(FLOOR + MIDDLE, ROOM)
	_invite_crew()
	# The strut ends exactly on his place, and begins at the end of the passage behind the cart
	var far: float = chef.travel("strut")
	var deep := FLOOR.z - PASSAGE
	var start := Vector3(FLOOR.x + sqrt(maxf(0.1, far * far - deep * deep)), 0, PASSAGE)
	var heading := atan2(FLOOR.x - start.x, FLOOR.z - start.z)
	var path: Array = [show.CHEF, Vector3(-0.55, 0, PASSAGE), start]
	var pace: float = Rig.natural_speed("walk_cool")
	var walk: float = ((path[0] as Vector3).distance_to(path[1]) + (path[1] as Vector3).distance_to(path[2])) / pace
	var strut: float = Rig.length("strut") + 0.25
	var ready := 1.3
	var intro: float = dance["walk"] * beat
	var lead: float = intro - ready - walk - strut # the music starts a little later if he needs less time
	if lead >= 0.0:
		AudioManager.play_dance(_last, lead)
	var clock := [0.0]
	var late := func(t: float) -> void:
		if lead < 0.0 and clock[0] == 0.0 and t >= -lead:
			clock[0] = 1.0
			AudioManager.play_dance(_last, 0.0)

	# 1. A look over the counter
	show.say("chef.dance", 2.6)
	show._front()
	chef.start_gesture("point", 1.1)
	await show._play(ready, late)

	# 2. Out of the cart, filmed from ahead and close to the ground
	_follow = path[0]
	chef.start_gesture("", 0.0)
	chef.walk_clip = "walk_cool"
	chef.walking = true
	chef.walk_speed = pace
	_film(func(_t: float) -> Array: return [_follow + Vector3(-2.15, 0.42, 0.10), _follow + Vector3(0.3, 1.12, 0.0), 52.0])
	await show._play(walk, func(t: float) -> void:
		late.call(ready + t)
		_walk_along(path, t * pace)
		_crew_walks(t, walk + strut))

	# 3. The strut: his shoes, the street, once around him, and a pose
	chef.walking = false
	show._place_chef(start, heading)
	chef.start_gesture("strut", 20.0)
	var ahead := Vector3(sin(heading), 0, cos(heading))
	var side := Vector3(ahead.z, 0, -ahead.x)
	var shots := [
		[1.15, func(_t: float) -> Array: return [_follow + ahead * 1.25 + side * 0.55 + Vector3(0, 0.16, 0), _follow + Vector3(0, 0.34, 0), 44.0]],
		[4.0, func(t: float) -> Array: return [Vector3(-6.75, 1.05 - 0.10 * t, 1.75 - 0.12 * t), _follow + Vector3(0, 0.92, 0), 44.0]],
		[6.4, func(t: float) -> Array: return [_follow + (ahead * cos(-0.5 + t * 0.55) + side * sin(-0.5 + t * 0.55)) * 1.75 + Vector3(0, 1.45 - 0.12 * t, 0), _follow + Vector3(0, 1.08, 0), 46.0]],
		[99.0, func(t: float) -> Array: return [FLOOR + Vector3(0.55 - 0.10 * t, 0.42, 2.15), FLOOR + Vector3(0, 0.98, -0.5), 58.0]]
	]
	var at := [-1]
	await show._play(strut, func(t: float) -> void:
		var now := 0
		while t > shots[now][0]:
			now += 1
		if now != at[0]:
			at[0] = now
			_film(shots[now][1])
		_crew_walks(walk + t, walk + strut))

	# 4. The dance, cut on the beat
	show._place_chef(FLOOR, 0.0)
	_crew_walks(1000.0, 1.0)
	for d: Node3D in [chef] + crew:
		d.walking = false
		d.start_gesture(_last, 40.0)
	if show._skip == false:
		show.crowd.social.applaud("cheer", FLOOR + MIDDLE, 8.0)
	var angles := _angles()
	var middle: Array = angles.slice(1)
	middle.shuffle()
	var long: float = dance["beats"] * beat
	var cuts: int = maxi(2, floori(long / (dance["cut"] * beat) + 0.3))
	var order: Array = [angles[0]] + middle.slice(0, cuts - 2) + [angles[0]]
	at[0] = -1
	var clap := [1.5]
	await show._play(long + 0.5, func(t: float) -> void:
		var now := mini(floori(t / (dance["cut"] * beat)), order.size() - 1)
		if now != at[0]:
			at[0] = now
			_film(order[now])
		if t > clap[0]:
			clap[0] = t + 2.2
			_enjoy())

	# 5. A bow, with the people behind them cheering
	show._mover = Callable()
	for d: Node3D in crew:
		d.start_gesture("bow", 3.4)
	await show._finish_show(FLOOR, func() -> void: show._shot(FLOOR + Vector3(-0.75, 1.15, 2.4), FLOOR + Vector3(0, 0.95, -0.9), 58.0, Vector3(0.22, 0.10, 0.0), 1.2))

func clean_up() -> void:
	for d in crew:
		d.queue_free()
	crew.clear()
	show.crowd.close_stage()
	AudioManager.stop_dance()

func _film(shot: Callable) -> void:
	_follow = chef.middle() * Vector3(1, 0, 1)
	show._mover = func(t: float, delta: float) -> Array:
		_follow = _follow.lerp(chef.middle() * Vector3(1, 0, 1), 1.0 - exp(-delta * 9.0))
		return shot.call(t)
	show._cut_to()

## Camera angles for the dance; the first one shows everybody and opens and closes it.
func _angles() -> Array:
	var turn := 1.0 if randf() < 0.5 else -1.0
	return [
		func(t: float) -> Array: return [FLOOR + Vector3(0.0, 1.25 - 0.5 * (1.0 - exp(-t * 0.35)), 2.62 - 0.35 * (1.0 - exp(-t * 0.35))), FLOOR + Vector3(0, 0.90, -0.8), 62.0],
		func(t: float) -> Array: return [FLOOR + Vector3((-0.9 + 0.75 * t) * turn, 0.24, 1.95), _follow + Vector3(0, 0.98, -0.3), 64.0],
		func(t: float) -> Array: return [_follow + Vector3((0.50 - 0.12 * t) * turn, 1.42, 1.55), _follow + Vector3(0, 1.22, 0), 48.0],
		func(t: float) -> Array: return [FLOOR + MIDDLE + Vector3(sin((-0.75 + 0.55 * t) * turn) * 2.5, 1.45, cos((-0.75 + 0.55 * t) * turn) * 3.1), FLOOR + MIDDLE + Vector3(0, 0.90, 0.1), 58.0],
		func(t: float) -> Array: return [FLOOR + MIDDLE + Vector3(sin(t * 0.35 * turn) * 1.3, 4.6 - 0.15 * t, cos(t * 0.35 * turn) * 1.5), FLOOR + MIDDLE + Vector3(0, 0.3, 0), 52.0],
		func(t: float) -> Array: return [FLOOR + Vector3(1.60 * turn, 1.15, 1.15 - 0.25 * t), FLOOR + Vector3(-0.75 * turn, 0.95, -1.15), 50.0],
		func(t: float) -> Array: return [FLOOR + Vector3((1.05 - 0.20 * t) * turn, 2.55, -3.55), FLOOR + Vector3(0, 0.85, 0.3), 54.0]
	]

# --- the chef -------------------------------------------------------------------------------------
func _walk_along(path: Array, gone: float) -> void:
	for i in range(1, path.size()):
		var leg: Vector3 = path[i] - path[i - 1]
		if gone < leg.length() or i == path.size() - 1:
			var at: Vector3 = path[i - 1] + leg.limit_length(maxf(gone, 0.001))
			var was: float = show.player.chef_visual.global_rotation.y
			show._place_chef(at, lerp_angle(was, atan2(leg.x, leg.z), 0.18))
			return
		gone -= leg.length()

# --- three friends --------------------------------------------------------------------------------
## Dressed for dancing, in the same colour, and with nothing in their hands.
func _invite_crew() -> void:
	var types: Array = DANCERS.filter(func(id: String) -> bool: return GameData.table("people").has(id))
	types.shuffle()
	var shirt: String = SHIRTS.pick_random()
	for i in CREW.size():
		var look: Dictionary = {}
		for attempt in 12: # free legs dance better
			look = Wardrobe.dress(GameData.table("people")[types[i]], "", {"top": shirt})["look"]
			var parts: Array = look["parts"]
			if not parts.any(func(part: String) -> bool: return ["bag_", "apron", "gown", "robe", "maxi", "stiletto", "cape"].any(func(word: String) -> bool: return part.contains(word))):
				break
		var friend := Rig.create(show, look, false)
		friend.walk_clip = "walk_cool"
		friend.idle_clip = "idle_neutral"
		friend.cheer = 0.5
		friend.position = FLOOR + CREW[i] - Vector3(0, 0, CREW_WALK + 2.0)
		crew.append(friend)

## They come down the side street in step and take their places just before the music drops.
func _crew_walks(t: float, until: float) -> void:
	var pace: float = Rig.natural_speed("walk_cool")
	for i in crew.size():
		var left := maxf(0.0, (until - 0.9 - t) * pace)
		crew[i].position = FLOOR + CREW[i] - Vector3(0, 0, left)
		crew[i].visible = left < CREW_WALK
		crew[i].walking = left > 0.0
		crew[i].walk_speed = pace
		crew[i].rotation.y = 0.0

# --- the people around -----------------------------------------------------------------------------
## They clap along, film it, or cannot stand still themselves.
func _enjoy() -> void:
	for p in show.crowd.people:
		if p.indoors or p.is_walking() and not show.crowd.stage_radius > 0.0 or p.is_eating() or p.seat_height > 0.0 or p.position.distance_to(FLOOR) > 8.0 or randf() < 0.45:
			continue
		if p.rig.gesture.is_empty():
			p.rig.start_gesture(["clap", "clap", "clap", "photo", "dance"].pick_random(), 2.4)
			if randf() < 0.25:
				p.emote(["🎶", "👏", "🤩", "🔥", "🕺"].pick_random())
