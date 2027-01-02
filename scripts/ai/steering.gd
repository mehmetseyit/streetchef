extends RefCounted
## Moves everybody who is walking without letting them run into each other.
## - Friends walk side by side, bending into a V or pairs, and follow their leader (Moussaid et al., 2010).
## - Several times a second each walker compares a few headings and picks the one that stays closest to
##   where they want to go without a collision in the next seconds.
## - Groups standing in a ring are walked around, never through.
## - Whatever still touches is moved apart, so nobody ends up inside somebody else.

const LOOK_AHEAD := 2.6         ## metres
const HORIZON := 2.4            ## seconds
const THINK_EVERY := 0.12       ## seconds between decisions
const ACCELERATION := 3.2       ## m/s2
const TURNS := [0.0, 0.3, -0.3, 0.65, -0.65, 1.1, -1.1, 1.65, -1.65]
## Places beside the leader for groups of 2, 3 and 4+: (sideways, forward)
const FORMATIONS := {2: [Vector2(0.70, 0.0)], 3: [Vector2(0.68, 0.18), Vector2(-0.68, 0.18)], 4: [Vector2(0.70, 0.0), Vector2(0.0, -1.0), Vector2(0.70, -1.0)]}
const CELL := 1.3

var crowd: Node3D
var ground: RefCounted
var _grid: Dictionary = {}
var _rings: Array = []          ## [center, radius, party] of groups standing together

func _init(owner: Node3D) -> void:
	crowd = owner
	ground = owner.ground

func update(delta: float, chef: Node3D) -> void:
	_fill_grid()
	for p in crowd.people:
		if p.waiting > 0.0:
			p.waiting -= delta
		elif crowd.is_on_stage(p) and p.seat_height == 0.0:
			_step_aside(p, delta)
		elif p.is_walking():
			_walk(p, delta, chef)
		else:
			_stand(p, delta)
	_separate(delta, chef)
	for p in crowd.people:
		p.position.y = crowd.ground_height(p.position)

func _key(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))

func _fill_grid() -> void:
	_grid.clear()
	for p in crowd.people:
		if not p.indoors:
			var key := _key(p.position)
			if not _grid.has(key):
				_grid[key] = []
			_grid[key].append(p)
	_rings.clear()
	for party in crowd.parties:
		if party.size() > 1 and party.spot.get("kind", "") == "circle": # tables are left out of the walkable ground
			var here: int = party.members.filter(func(m: Node3D) -> bool: return not m.is_walking()).size()
			if here > 1:
				_rings.append([party.spot["center"], float(party.spot["radius"]) + 0.30, party])

func _near(at: Vector3, reach: int) -> Array:
	var found := []
	var key := _key(at)
	for x in range(key.x - reach, key.x + reach + 1):
		for z in range(key.y - reach, key.y + reach + 1):
			if _grid.has(Vector2i(x, z)):
				found.append_array(_grid[Vector2i(x, z)])
	return found

# --- standing -------------------------------------------------------------------------------
func _stand(p: Node3D, delta: float) -> void:
	p.velocity = Vector3.ZERO
	p.rig.walking = false
	p.turn_to(p.facing, delta, 3.2)

## Off the dance floor, and a good look at it from there.
func _step_aside(p: Node3D, delta: float) -> void:
	var out: Vector3 = p.position - crowd.stage
	out.y = 0.0
	if out.length() > crowd.stage_radius - 0.35: # at the edge
		p.turn_to(atan2(-out.x, -out.z), delta, 3.2)
		p.velocity = Vector3.ZERO
		p.rig.walking = false
		return
	p.velocity = p.velocity.move_toward(out.normalized() * 1.3 if out.length() > 0.05 else Vector3.LEFT, ACCELERATION * delta)
	var after := _keep_on_ground(p.position, p.position + p.velocity * delta, delta)
	p.position = Vector3(after.x, p.position.y, after.z)
	p.rig.walking = true
	p.rig.walk_speed = p.velocity.length()
	p.turn_to(atan2(p.velocity.x, p.velocity.z), delta, 6.0)

# --- walking --------------------------------------------------------------------------------
func _walk(p: Node3D, delta: float, chef: Node3D) -> void:
	p.think -= delta
	p.squeezed -= delta
	var thinking: bool = p.think <= 0.0
	if thinking:
		p.think = THINK_EVERY * randf_range(0.8, 1.2)
	var wish := _wish(p, thinking)
	if not p.is_walking(): # just arrived
		p.arrive()
		return
	# Going through a door and sitting down happen off the street, where nothing is in the way
	var off_street: bool = p.indoors or p.leader == null and p.path_index >= p.path.size() - 1 and not _ends_on_street(p)
	if off_street:
		p.velocity = p.velocity.move_toward(wish, ACCELERATION * 2.0 * delta)
	else:
		if thinking:
			p.choice = _choose(p, wish, chef)
		p.velocity = p.velocity.move_toward(p.choice, ACCELERATION * delta)
	var after: Vector3 = p.position + p.velocity * delta
	if not off_street:
		after = _keep_on_ground(p.position, after, delta)
	p.position = Vector3(after.x, p.position.y, after.z)
	var pace: float = p.velocity.length()
	p.rig.walking = pace > 0.12
	p.rig.walk_speed = pace
	if pace > 0.15:
		p.turn_to(atan2(p.velocity.x, p.velocity.z), delta, 5.0)
	_watch_progress(p, delta)

## Slides along walls. Whoever is off the walkable ground, getting up from a bench for example, walks back to it.
func _keep_on_ground(from: Vector3, at: Vector3, delta: float) -> Vector3:
	if ground.is_open(at):
		return at
	if ground.is_open(from):
		for slide: Vector3 in [Vector3(at.x, at.y, from.z), Vector3(from.x, at.y, at.z)]:
			if ground.is_open(slide):
				return slide
		return from
	var back: Vector3 = ground.nearest(from) - from
	back.y = 0.0
	return from + back.limit_length(1.6 * delta)

## Where this person would go if they were alone on the street.
func _wish(p: Node3D, thinking: bool) -> Vector3:
	if p.leader and not p.indoors and is_instance_valid(p.leader) and p.leader.is_walking() and not p.leader.indoors:
		return _beside_leader(p)
	if not p.indoors:
		p.leader = null
	if thinking and not p.indoors:
		_look_ahead(p)
	if not p.indoors and not ground.is_open(p.position) and (p.path_index < p.path.size() - 1 or _ends_on_street(p)):
		var back: Vector3 = ground.nearest(p.position) - p.position # up from a bench first
		return Vector3(back.x, 0, back.z).normalized() * p.speed * 0.7
	while p.path_index < p.path.size():
		var to_go: Vector3 = p.path[p.path_index] - p.position
		to_go.y = 0.0
		var last: bool = p.path_index == p.path.size() - 1
		var tight: bool = not last and to_go.length() < 0.13 and not p.indoors and ground.is_open(p.path[p.path_index + 1]) and not ground.sees(p.position, p.path[p.path_index + 1])
		if to_go.length() < (0.05 if last or tight else 0.13):
			p.path_index += 1
			p.indoors = p.going_home
			continue
		var pace: float = p.speed * (1.7 if p.playing else 1.0)
		if tight:
			pace = minf(pace, 0.6) # right up to the corner before turning
		if last:
			pace = minf(pace, 0.25 + to_go.length() * 2.2) # slow down before stopping
		if p.party.leader() == p and _left_behind(p):
			pace *= 0.6 # wait for friends
		return to_go.normalized() * pace
	return Vector3.ZERO

func _beside_leader(p: Node3D) -> Vector3:
	var ahead: Vector3 = p.leader.heading()
	var side := Vector3(-ahead.z, 0, ahead.x)
	var place: Vector3 = p.leader.position + side * p.formation.x + ahead * p.formation.y
	# Where the street is narrow or busy they fall into single file
	if p.leader.squeezed > 0.0 or not ground.is_open(place) or not ground.is_open(place + ahead * 0.5):
		place = p.leader.position - ahead * 0.85 * p.rank
	if not ground.sees(p.position, place): # around a corner: take their own way there
		p.leader = null
		crowd.find_way(p)
		return p.velocity
	var lag := place - p.position
	lag.y = 0.0
	return (p.leader.velocity + lag * 1.4).limit_length(p.speed * 1.35)

func _ends_on_street(p: Node3D) -> bool:
	return p.path.size() > 0 and ground.is_open(p.path[-1])

## Heads for the farthest point of the path in sight, which rounds corners smoothly.
func _look_ahead(p: Node3D) -> void:
	var last_on_street: int = p.path.size() - (1 if _ends_on_street(p) else 2)
	for i in range(mini(p.path_index + 5, last_on_street), p.path_index - 1, -1):
		if ground.sees(p.position, p.path[i]):
			p.path_index = i
			return
	if p.path_index <= last_on_street and ground.is_open(p.position):
		crowd.find_way(p) # pushed out of sight of the path

func _left_behind(leader: Node3D) -> bool:
	for m in leader.party.members:
		if m.leader == leader and m.waiting <= 0.0 and m.position.distance_to(leader.position) > 2.0:
			return true
	return false

## Compares a handful of headings; a good one is close to the wish and free of collisions.
func _choose(p: Node3D, wish: Vector3, chef: Node3D) -> Vector3:
	var others := []
	for other in _near(p.position, 2):
		if other == p or other.position.distance_squared_to(p.position) > LOOK_AHEAD * LOOK_AHEAD:
			continue
		if _rings.any(func(ring: Array) -> bool: return ring[2] == other.party and ring[2] != p.party):
			continue # counted as part of their ring
		if not other.is_walking() and other.party != p.party and other.party.spot.get("kind", "") in ["table", "bench", "rim", "bistro"]:
			continue # off the walkable ground
		var room: float = (p.radius + other.radius) * p.patience + 0.05
		if other.party.state in ["queue", "order"] and not other.is_walking():
			room *= 0.85 # a queue lets people through
		others.append([other.position - p.position, other.velocity, room])
	if others.filter(func(o: Array) -> bool: return o[0].length() < 1.9 and o[0].dot(wish) > 0.0 and o[1].dot(wish) <= 0.0).size() > p.party.size():
		p.squeezed = 2.0
	for ring in _rings:
		if ring[2] != p.party and ring[0].distance_to(p.position) < LOOK_AHEAD + ring[1]:
			others.append([ring[0] - p.position, Vector3.ZERO, ring[1] + p.radius * p.patience])
	if chef and not chef.is_interacting:
		others.append([chef.global_position - p.position, chef.velocity, 0.35 + p.radius])
	if wish.length() < 0.01 or p.no_progress > 3.0: # after a while everybody just edges past
		return wish
	var best := Vector3.ZERO
	var best_cost: float = 1.6 + maxf(0.0, p.no_progress - 1.0) * 2.0 # standing still is fine, but only for a moment
	var pace := wish.length()
	for turn: float in TURNS:
		for slower: float in [1.0, 0.5]:
			var v := wish.rotated(Vector3.UP, turn) * slower
			# People keep to the right, change course gently and rather steer than stop
			var cost := v.distance_to(wish) / pace + 0.25 * v.distance_to(p.velocity) / pace + (0.04 if turn > 0.0 else 0.0)
			if turn != 0.0:
				var way := v.normalized()
				if not ground.is_open(p.position + way * 0.3):
					continue
				if not ground.is_open(p.position + way * 0.7):
					cost += 0.5
			for o in others:
				var hit := _time_to_contact(o[0], v - o[1], o[2])
				if hit < HORIZON:
					cost += 1.1 * (HORIZON - hit) / HORIZON / maxf(0.25, hit)
				if cost > best_cost:
					break
			if cost < best_cost:
				best_cost = cost
				best = v
	return best

static func _time_to_contact(to: Vector3, closing: Vector3, room: float) -> float:
	var d := Vector2(to.x, to.z)
	var v := Vector2(closing.x, closing.z)
	var c := d.length_squared() - room * room
	var b := d.dot(v)
	if c < 0.0: # already touching: only moving further in counts
		return 0.0 if b > 0.0 else INF
	if b <= 0.0:
		return INF
	var a := v.length_squared()
	var disc := b * b - a * c
	return (b - sqrt(disc)) / a if disc > 0.0 else INF

## Someone who gets nowhere squeezes past the others.
func _watch_progress(p: Node3D, delta: float) -> void:
	if p.leader or p.indoors:
		p.no_progress = 0.0
		return
	var left: float = p.position.distance_to(p.path[p.path_index]) if p.path_index < p.path.size() else 0.0
	for i in range(p.path_index, p.path.size() - 1):
		left += p.path[i].distance_to(p.path[i + 1])
	if left < p.best_left - 0.12:
		p.best_left = left
		p.no_progress = maxf(0.0, p.no_progress - 1.0)
		p.patience = minf(1.0, p.patience + 0.05)
		return
	p.no_progress += delta
	if p.no_progress > 1.2:
		p.patience = maxf(0.75 if p.no_progress < 2.8 else 0.4, p.patience - delta * 0.3)
	if p.no_progress > 2.5 and p.flexible and left < 0.9:
		p.path_index = p.path.size() # close enough, somebody else is standing there
		p.arrive()

# --- touching -------------------------------------------------------------------------------
func _separate(delta: float, chef: Node3D) -> void:
	var moves := {}
	for p in crowd.people:
		if p.indoors or p.seat_height > 0.0 and not p.is_walking():
			continue
		for q in _near(p.position, 1):
			if q == p or q.get_instance_id() < p.get_instance_id() and not (q.seat_height > 0.0 and not q.is_walking()):
				continue # every pair once
			var apart: Vector3 = p.position - q.position
			apart.y = 0.0
			var room: float = (p.radius + q.radius) * 0.96 * minf(p.patience, q.patience)
			var distance := apart.length()
			if distance >= room:
				continue
			var way := apart / distance if distance > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
			var p_gives := _gives_way(p)
			var q_gives := _gives_way(q)
			var total := p_gives + q_gives
			if total <= 0.0:
				continue
			moves[p] = moves.get(p, Vector3.ZERO) + way * (room - distance) * p_gives / total
			moves[q] = moves.get(q, Vector3.ZERO) - way * (room - distance) * q_gives / total
	if chef and not chef.is_interacting:
		for p in _near(chef.global_position, 1):
			var apart: Vector3 = p.position - chef.global_position
			apart.y = 0.0
			var room: float = p.radius + 0.33
			if apart.length() < room and p.seat_height == 0.0:
				moves[p] = moves.get(p, Vector3.ZERO) + apart.normalized() * (room - apart.length())
	for p in moves:
		var step: Vector3 = moves[p].limit_length(1.5 * delta)
		var at: Vector3 = p.position + step
		p.position = _keep_on_ground(p.position, at, delta) if p.party.spot.get("kind", "sight") in ["sight", "circle", "watch"] else at

func _gives_way(p: Node3D) -> float:
	if p.seat_height > 0.0 and not p.is_walking():
		return 0.0
	return 1.0 if p.is_walking() else 0.12
