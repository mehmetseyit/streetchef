extends Node3D
## Everybody on the street. People come in parties (see party.gd) that stroll, queue, order, eat and
## chat; one loop moves them all. Paths come from a navigation mesh baked from the street's colliders.

const Person = preload("res://scripts/ai/person.gd")
const Party = preload("res://scripts/ai/party.gd")
const Social = preload("res://scripts/ai/social.gd")
const Places = preload("res://scripts/world/places.gd")
const Builder = preload("res://scripts/world/person_builder.gd")
const GameData = preload("res://scripts/core/game_data.gd")

const COUNTER := [Vector3(0.98, 0, 1.72), Vector3(0.17, 0, 1.72), Vector3(-0.64, 0, 1.72)] ## left to right as the chef sees them
const COUNTER_ORDER := [1, 0, 2]
const COMPANION_SPOTS := [Vector3(0.40, 0, 0.66), Vector3(-0.02, 0, 0.92)] ## behind the leader at the counter
const QUEUE_START := 3.45
const QUEUE_STEP := 0.80
const STROLLERS := [12, 20, 20, 18]          ## passers-by on the street, per part of the day
const ARRIVAL_SECONDS := [23.0, 13.0, 18.0, 17.0] ## between parties
const QUEUE_LIMIT := [2, 4, 3, 3]           ## parties who will wait behind the counter
const SOLO_SHARE := [0.66, 0.60, 0.46, 0.50]
const EAT_HERE := 0.8                       ## the rest take their food along
const COBBLES := Rect2(-4.8, 3.4, 10.8, 9.0)
const PERSONAL_SPACE := 0.55

var people: Array = []
var parties: Array = []
var queue: Array = []                       ## parties
var counter: Array = [null, null, null]     ## parties
var spots: Array = Places.spots()
var social: RefCounted = Social.new(self)
var next_arrival: float = 0.0
var _map: RID

func _ready() -> void:
	GameManager.item_served.connect(_on_item_served)
	GameManager.state_changed.connect(_on_state_changed)
	GameManager.day_started.connect(func(_day: int, _modifier: Dictionary) -> void: restart())

## Call once the street and cart are in the tree.
func build_navigation(world: Node3D) -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.cell_size = 0.1
	nav_mesh.cell_height = 0.05
	nav_mesh.agent_radius = 0.3
	nav_mesh.agent_height = 1.7
	nav_mesh.agent_max_climb = 0.1
	nav_mesh.region_min_size = 24.0 # drops table tops and other islands nobody can reach
	nav_mesh.filter_baking_aabb = AABB(Vector3(-13, -0.5, -13.5), Vector3(28, 2.6, 33))
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav_mesh, source, world)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav_mesh
	add_child(region)
	_map = get_world_3d().navigation_map
	# The first people are placed right away, so the map has to be ready now rather than a few frames later.
	NavigationServer3D.region_set_use_async_iterations(region.get_rid(), false)
	NavigationServer3D.map_set_use_async_iterations(_map, false)
	NavigationServer3D.map_force_update(_map)

## Clears the street and fills it for the current part of the day.
func restart() -> void:
	for p in people:
		p.queue_free()
	people.clear()
	parties.clear()
	queue.clear()
	counter = [null, null, null]
	for spot in spots:
		spot["busy"] = false
	next_arrival = 25.0 if GameManager.total_customers_served == 0 else 5.0 # a new player meets one customer first
	while people.size() < STROLLERS[GameManager.day_part]:
		var party := _new_party()
		var sight: Array = Places.SIGHTS.pick_random()
		for p in party.members:
			p.position = _on_street(sight[0] + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8)))
			p.path.clear()
			p.indoors = false
		_next_errand(party)
	add_customer("backpacker" if GameManager.total_customers_served == 0 else "")
	for p in people:
		p.rig.ready_now()

func _on_state_changed(state: GameManager.GameState) -> void:
	process_mode = PROCESS_MODE_DISABLED if state == GameManager.GameState.PAUSED else PROCESS_MODE_INHERIT
	if state == GameManager.GameState.MAIN_MENU:
		restart()
		# The menu is a still life: put the first customer straight at the counter.
		for p in parties[-1].members:
			p.position = p.path[-1]
			p.rotation.y = PI
			p.indoors = false
			p.path_index = p.path.size()
			p.on_arrive.call()

# --- who comes ------------------------------------------------------------------------------
func _pick_archetype() -> String:
	var weights := {}
	for id: String in GameData.table("people"):
		var info: Dictionary = GameData.table("people")[id]
		weights[id] = float(info["when"][GameManager.day_part]) * float(info.get("group_only", 1.0))
	return GameData.weighted(weights)

func _pick_door() -> Dictionary:
	var weights := {}
	for i in Places.DOORS.size():
		weights[str(i)] = Places.DOORS[i]["busy"][GameManager.day_part]
	return Places.DOORS[int(GameData.weighted(weights))]

## A person or a group stepping out of one of the doors. id: a person type, a group type or "" for anyone.
func _new_party(id: String = "") -> RefCounted:
	var party := Party.new()
	var groups := GameData.table("groups")
	var cast: Array[String] = []
	if id.is_empty() and randf() > SOLO_SHARE[GameManager.day_part]:
		var weights := {}
		for g: String in groups:
			weights[g] = groups[g]["when"][GameManager.day_part]
		id = GameData.weighted(weights)
	if groups.has(id):
		party.kind = id
		var group: Dictionary = groups[id]
		if group.has("cast"):
			for role: String in group["cast"]:
				var who: String = Array(role.split("|")).pick_random()
				if who != "-":
					cast.append(who)
		else:
			for i in randi_range(int(group["size"][0]), int(group["size"][1])):
				cast.append(GameData.weighted(group["members"]))
	else:
		cast.append(id if id else _pick_archetype())
	var uniform := {}
	for slot: String in groups.get(party.kind, {}).get("uniform", []):
		uniform[slot] = uniform.values()[0] if not uniform.is_empty() else Person.Wardrobe.color("teams")
	var door := _pick_door()
	for who in cast:
		var type := who.get_slice(":", 0)
		var p := Person.create(self, type, GameData.table("people")[type], who.get_slice(":", 1) if who.contains(":") else "", uniform)
		p.party = party
		var step := Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25)) if cast.size() > 1 else Vector3.ZERO
		p.position = door["inside"] + step
		p.path = [door["outside"] + step * 0.5]
		party.members.append(p)
		party.food.append([])
		people.append(p)
	var pace: float = party.members.map(func(p: Node3D) -> float: return p.speed).min()
	for p in party.members:
		p.speed = pace
	parties.append(party)
	return party

func _new_strollers() -> RefCounted:
	var party := _new_party()
	for i in randi_range(1, 3):
		party.errands.append(Places.SIGHTS.pick_random())
	return party

func add_customer(id: String = "") -> void:
	var party := _new_party(id)
	party.state = "queue"
	queue.append(party)
	if party.companions().is_empty() and party.size() > 1:
		_send_to_spot(party, party.members.slice(1))
	_advance_queue()

func order_for(info: Dictionary) -> Dictionary:
	var item := {"bun": "classic", "sauces": [], "garnishes": []}
	var taste: Dictionary = GameData.table("tastes")[info["taste"]]
	for id: String in taste:
		if randf() > float(taste[id]):
			continue
		if GameManager.unlocked_sauces.has(id):
			item["sauces"].append(id)
		elif GameManager.unlocked_garnishes.has(id):
			item["garnishes"].append(id)
	if item["sauces"].is_empty():
		item["sauces"].append(["mustard", "ketchup"].pick_random())
	if GameManager.unlocked_buns.has("sesame") and randf() < float(taste["sesame"]):
		item["bun"] = "sesame"
	return item

# --- walking orders -------------------------------------------------------------------------
func _on_street(pos: Vector3) -> Vector3:
	var point := NavigationServer3D.map_get_closest_point(_map, pos)
	return Vector3(point.x, 0.0, point.z)

## reach: how far the last step may leave the walkable ground, to sit on a bench for example.
func _go(p: Node3D, target: Vector3, arrived: Callable, reach: float = 0.3) -> void:
	var route := PackedVector3Array()
	var from: Vector3 = p.position
	if p.indoors and p.path.size() > 0:
		route.append(p.path[0]) # step out of the door first
		from = p.path[0]
	p.rig.sit_height = 0.0
	p.seat_height = 0.0
	for point in NavigationServer3D.map_get_path(_map, from, target, true):
		route.append(Vector3(point.x, 0.0, point.z))
	# Take the last small step to the exact spot, but if it cannot be reached stop where the path ends.
	if route.is_empty() or Vector2(route[-1].x - target.x, route[-1].z - target.z).length() < reach:
		route.append(target)
	p.path = route
	p.path_index = 0
	p.stuck_time = 0.0
	p.on_arrive = arrived

func _face(p: Node3D, yaw: float) -> void:
	p.facing = yaw

func _face_point(p: Node3D, point: Vector3) -> void:
	p.facing = atan2(point.x - p.position.x, point.z - p.position.z)

func _next_errand(party: RefCounted) -> void:
	_free_spot(party)
	party.state = "stroll"
	party.timer = randf_range(5.0, 14.0) if party.size() > 1 else randf_range(3.0, 9.0)
	if party.errands.is_empty():
		_leave(party)
		return
	if randf() < 0.45: # have a rest or a chat instead of window-shopping
		party.errands.pop_back()
		party.timer *= 2.2
		if _take_spot(party, ["bench", "rim", "bistro"] if party.size() <= 3 and randf() < 0.75 else ["circle"]):
			_send_to_spot(party, party.members)
			return
	var stop: Array = party.errands.pop_back() if not party.errands.is_empty() else Places.SIGHTS.pick_random()
	for p in party.members:
		var place := _on_street(stop[0] + Vector3(randf_range(-0.7, 0.7), 0, randf_range(-0.7, 0.7)))
		_go(p, place, _face.bind(p, stop[1]))

func _leave(party: RefCounted) -> void:
	party.state = "leave"
	_free_spot(party)
	var door := _pick_door()
	for p in party.members:
		p.hide_bubble()
		p.playing = false
		_go(p, door["outside"] + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2)), _go_inside.bind(p, door))

func _go_inside(p: Node3D, door: Dictionary) -> void:
	p.indoors = true
	p.path = [door["inside"]]
	p.path_index = 0
	p.on_arrive = _vanish.bind(p)

func _vanish(p: Node3D) -> void:
	people.erase(p)
	p.party.members.erase(p)
	if p.party.members.is_empty():
		parties.erase(p.party)
	p.queue_free()

# --- places to settle -----------------------------------------------------------------------
func _take_spot(party: RefCounted, kinds: Array) -> bool:
	var best := {}
	var from: Vector3 = party.leader().position
	for spot in spots:
		if spot["busy"] or not kinds.has(spot["kind"]) or int(spot["room"]) < party.size():
			continue
		if best.is_empty() or from.distance_to(spot["center"]) * randf_range(0.7, 1.3) < from.distance_to(best["center"]):
			best = spot
	if best.is_empty():
		return false
	_free_spot(party)
	best["busy"] = true
	party.spot = best
	return true

func _free_spot(party: RefCounted) -> void:
	if not party.spot.is_empty():
		party.spot["busy"] = false
		party.spot = {}

func _send_to_spot(party: RefCounted, who: Array) -> void:
	if party.spot.is_empty() and not _take_spot(party, ["table"]) and not _take_spot(party, ["bench", "rim", "bistro", "circle"]):
		for p in who: # nowhere free: stand together a few steps away
			_go(p, _on_street(Vector3(-2.0 + randf_range(-0.5, 0.5), 0, 5.6 + randf_range(-0.5, 0.5))), _face.bind(p, PI))
		return
	var spot: Dictionary = party.spot
	for p in who:
		var i: int = party.members.find(p)
		if spot["seats"].is_empty():
			var angle: float = TAU * i / party.size() + 0.5
			var place: Vector3 = spot["center"] + Vector3(sin(angle), 0, cos(angle)) * float(spot["radius"])
			_go(p, place, _face.bind(p, angle + PI))
		else:
			_go(p, spot["seats"][i][0], _sit.bind(p, spot["seats"][i]), 1.1)

func _sit(p: Node3D, seat: Array) -> void:
	p.facing = seat[1]
	p.seat_height = seat[2]
	p.rig.sit_height = seat[2] - ground_height(p.position)

# --- queue and counter ----------------------------------------------------------------------
func _advance_queue() -> void:
	for i in COUNTER_ORDER:
		if counter[i] == null and not queue.is_empty():
			var party: RefCounted = queue.pop_front()
			counter[i] = party
			party.slot = i
			party.state = "order"
			_go(party.leader(), COUNTER[i], _place_order.bind(party))
			for k in party.companions().size():
				_go(party.companions()[k], COUNTER[i] + COMPANION_SPOTS[k], _face.bind(party.companions()[k], PI))
	for i in queue.size():
		var z := QUEUE_START + i * QUEUE_STEP
		_go(queue[i].leader(), Vector3(0.12 if i % 2 else -0.12, 0, z), _face.bind(queue[i].leader(), PI))
		for k in queue[i].companions().size():
			_go(queue[i].companions()[k], Vector3(0.62 if k == 0 else -0.62, 0, z + 0.12), _face.bind(queue[i].companions()[k], PI))

func _place_order(party: RefCounted) -> void:
	var p: Node3D = party.leader()
	p.facing = PI
	var items: Array = party.members.map(func(m: Node3D) -> Dictionary: return order_for(m.info))
	var title := "person." + String(p.archetype) if party.size() == 1 else "group." + String(party.kind)
	party.ticket = GameManager.open_ticket(p, party.slot, items, float(p.info["tip"]), title)
	p.show_order(items)

func _on_item_served(ticket: Dictionary, result: Dictionary) -> void:
	var p = ticket["person"]
	if not is_instance_valid(p):
		return
	var party: RefCounted = p.party
	var owner_index := 0
	while not is_same(ticket["items"][owner_index], result["item"]): # friends may order the same thing
		owner_index += 1
	party.food[owner_index] = Person.food_parts(result["build"])
	if party.companions().has(party.members[owner_index]):
		_serve(party, owner_index)
	if GameManager.tickets.has(ticket):
		p.show_order(ticket["items"])
		return
	party.state = "served"
	party.timer = 2.2
	p.show_reaction(tr("reaction." + result["quality"]).format({"tip": "%.2f" % result["tip"]}))
	social.thank(party, result["quality"])

## Hands a member their food, once.
func _serve(party: RefCounted, i: int) -> void:
	if not party.food[i].is_empty():
		party.members[i].start_eating(party.food[i])
		party.food[i] = []

func _after_served(party: RefCounted) -> void:
	counter[party.slot] = null
	party.leader().hide_bubble()
	party.timer = 0.0
	if randf() < EAT_HERE or not party.spot.is_empty() or party.size() > 1:
		party.state = "settle"
		if party.spot.is_empty():
			_send_to_spot(party, party.members)
		else:
			_send_to_spot(party, [party.leader()])
	else: # takes it along
		_serve(party, 0)
		_leave(party)
	_advance_queue()

# --- one step of everybody's day --------------------------------------------------------------
func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	if GameManager.is_day_active:
		next_arrival -= delta
		if next_arrival <= 0.0:
			next_arrival = ARRIVAL_SECONDS[GameManager.day_part] * randf_range(0.6, 1.4)
			if queue.size() < QUEUE_LIMIT[GameManager.day_part]:
				add_customer()
	var strolling := 0
	for party in parties.duplicate():
		if party.state == "stroll":
			strolling += party.size()
		_update_party(party, delta)
	if strolling < STROLLERS[GameManager.day_part] and randf() < delta * 0.8:
		_next_errand(_new_strollers())
	var camera := get_viewport().get_camera_3d()
	var camera_position := camera.global_position if camera else Vector3.ZERO
	var chef := get_tree().get_first_node_in_group("Player") as Node3D
	for p in people.duplicate():
		if p.is_walking():
			_walk(p, delta, chef)
		else:
			p.rig.walking = false
			p.rotation.y = lerp_angle(p.rotation.y, p.facing, minf(1.0, delta * 6.0))
		if p.is_eating() and p.rig.is_ready():
			p.eat(delta)
		p.face_bubble_to(camera_position)
	social.update(delta)

func _update_party(party: RefCounted, delta: float) -> void:
	match party.state:
		"stroll":
			if party.everyone_arrived():
				party.timer -= delta
				if party.timer <= 0.0:
					_next_errand(party)
		"served":
			party.timer -= delta
			if party.timer <= 0.0:
				_after_served(party)
		"settle":
			if party.everyone_arrived(): # the leader has brought the food: everybody eats
				party.state = "eat"
				for i in party.size():
					_serve(party, i)
		"eat":
			for p in party.members:
				if p.age == "child" and not p.is_eating() and party.size() > 1 and not p.playing:
					_play(p, party)
			if not party.members.any(func(p: Node3D) -> bool: return p.is_eating()):
				party.state = "linger"
				party.timer = randf_range(5.0, 14.0) if party.size() > 1 else randf_range(1.0, 4.0)
				social.finished_eating(party)
		"linger":
			party.timer -= delta
			if party.timer <= 0.0:
				_leave(party)

## Children who have finished run around near their family.
func _play(p: Node3D, party: RefCounted) -> void:
	if p.playing and not party.state in ["eat", "linger"]:
		return
	p.playing = true
	var middle: Vector3 = party.spot["center"] if not party.spot.is_empty() else party.leader().position
	var angle := randf() * TAU
	_go(p, _on_street(middle + Vector3(sin(angle), 0, cos(angle)) * randf_range(1.2, 2.4)), _play.bind(p, party))

# --- movement -------------------------------------------------------------------------------
static func ground_height(pos: Vector3) -> float:
	var inside := minf(minf(pos.x - COBBLES.position.x, COBBLES.end.x - pos.x), minf(pos.z - COBBLES.position.y, COBBLES.end.y - pos.z))
	return -0.07 * smoothstep(-0.10, 0.06, inside)

func _walk(p: Node3D, delta: float, chef: Node3D) -> void:
	var to_go: Vector3 = p.path[p.path_index] - p.position
	to_go.y = 0.0
	var last: bool = p.path_index == p.path.size() - 1
	if to_go.length() < (0.06 if last or p.indoors else 0.12):
		p.path_index += 1
		p.indoors = false
		if not p.is_walking():
			p.on_arrive.call()
		return
	var heading := to_go.normalized()
	# Step around people instead of through them, but never let two of them block each other for long.
	var push := Vector3.ZERO
	if not p.indoors and p.stuck_time < 1.5 and not (last and to_go.length() < 0.5):
		var me: Vector3 = p.position
		for other in people:
			var them: Vector3 = other.position
			if absf(them.x - me.x) < PERSONAL_SPACE and absf(them.z - me.z) < PERSONAL_SPACE and other != p:
				if other.party != p.party or not other.is_walking():
					push += _avoid(me, them, heading)
		if chef:
			push += _avoid(me, chef.global_position, heading)
	var direction := (heading + push.limit_length(1.4)).normalized()
	var pace: float = p.speed * (1.7 if p.playing else 1.0)
	var step: float = minf(pace * delta, to_go.length())
	var before: Vector3 = p.position
	var after: Vector3 = before + direction * step
	# Whoever was pushed off their path must not cut a corner through a wall on the way back. Only the
	# step off a bench and the one onto it leave the walkable ground. (Kerbs shift the nearest point a little.)
	if not p.indoors and not last and p.path_index > 0:
		var safe := _on_street(after)
		if Vector2(safe.x - after.x, safe.z - after.z).length() > 0.09:
			after = safe
	after.y = ground_height(after)
	p.position = after
	var progress := (after - before).dot(heading)
	p.stuck_time = p.stuck_time + delta if progress < step * 0.4 else maxf(0.0, p.stuck_time - delta * 0.5)
	if p.stuck_time > 3.0:
		_go(p, p.path[-1], p.on_arrive, 1.1) # think of another way
	p.rig.walking = true
	p.rig.walk_speed = pace
	p.rotation.y = lerp_angle(p.rotation.y, atan2(direction.x, direction.z), minf(1.0, delta * 7.0))

func _avoid(me: Vector3, them: Vector3, heading: Vector3) -> Vector3:
	var away := me - them
	away.y = 0.0
	var distance := away.length()
	if distance > PERSONAL_SPACE or distance < 0.001 or away.dot(heading) > 0.1:
		return Vector3.ZERO
	var side := Vector3(-heading.z, 0, heading.x) # everyone passes on the same side, so nobody dances
	return (away / distance * 0.6 + side) * (1.0 - distance / PERSONAL_SPACE) * 2.2
