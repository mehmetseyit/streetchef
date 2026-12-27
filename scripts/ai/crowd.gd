extends Node3D
## Everybody on the street: passers-by, the queue and the customers at the counter.
## One loop moves them all. Paths come from a navigation mesh baked from the street's colliders.

const Person = preload("res://scripts/ai/person.gd")
const GameData = preload("res://scripts/core/game_data.gd")

## Doorways: a point hidden behind the facade, the step in front of it, and how busy it is per part of the day.
const DOORS := [
	{"inside": Vector3(-11.95, 0, -10.25), "outside": Vector3(-11.0, 0, -10.25), "busy": [3.0, 2.0, 1.5, 2.0]}, # metro
	{"inside": Vector3(13.45, 0, 15.50), "outside": Vector3(12.5, 0, 15.50), "busy": [2.5, 2.0, 1.5, 1.5]},     # tram
	{"inside": Vector3(-7.95, 0, 1.95), "outside": Vector3(-7.0, 0, 1.95), "busy": [1.5, 0.6, 0.6, 0.1]},       # bakery
	{"inside": Vector3(8.95, 0, 1.325), "outside": Vector3(8.0, 0, 1.325), "busy": [0.6, 1.0, 1.0, 1.2]},       # cafe
	{"inside": Vector3(8.95, 0, 10.65), "outside": Vector3(8.0, 0, 10.65), "busy": [0.8, 0.6, 0.8, 0.4]},       # gym
	{"inside": Vector3(-7.95, 0, 14.60), "outside": Vector3(-7.0, 0, 14.60), "busy": [0.1, 0.4, 0.6, 0.8]},     # music shop
	{"inside": Vector3(-5.18, 0, -12.45), "outside": Vector3(-5.18, 0, -11.5), "busy": [0.1, 0.6, 0.5, 1.4]},   # bistro
	{"inside": Vector3(6.55, 0, -2.80), "outside": Vector3(6.55, 0, -1.85), "busy": [0.0, 0.2, 1.0, 1.8]}       # cinema
]
## Places worth stopping at, with the direction to look.
const SIGHTS := [
	[Vector3(-6.9, 0, -2.6), -PI / 2], [Vector3(-6.9, 0, 6.0), -PI / 2], [Vector3(-6.9, 0, 12.3), -PI / 2],
	[Vector3(-4.6, 0, 16.3), 0.0], [Vector3(-0.4, 0, 16.6), 0.0], [Vector3(5.6, 0, 16.6), 0.0], [Vector3(11.0, 0, 16.7), 0.0],
	[Vector3(7.7, 0, 4.6), PI / 2], [Vector3(7.7, 0, 11.4), PI / 2], [Vector3(5.0, 0, -1.7), PI], [Vector3(-9.2, 0, -11.4), PI],
	[Vector3(-1.4, 0, 8.7), PI / 2], [Vector3(2.6, 0, 8.7), -PI / 2], [Vector3(0.6, 0, 6.6), 0.0], [Vector3(0.6, 0, 10.8), PI]
]
const COUNTER := [Vector3(0.98, 0, 1.72), Vector3(0.17, 0, 1.72), Vector3(-0.64, 0, 1.72)] ## left to right as the chef sees them
const COUNTER_ORDER := [1, 0, 2]
const STROLLERS := [7, 12, 11, 9]           ## passers-by on the street, per part of the day
const ARRIVAL_SECONDS := [15.0, 8.0, 12.0, 11.0]
const QUEUE_LIMIT := [2, 6, 4, 5]           ## people who will wait behind the counter
const COBBLES := Rect2(-4.8, 3.4, 10.8, 9.0)
const PERSONAL_SPACE := 0.55

var people: Array = []
var queue: Array = []
var counter: Array = [null, null, null]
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
	queue.clear()
	counter = [null, null, null]
	next_arrival = 25.0 if GameManager.total_customers_served == 0 else 5.0 # a new player meets one customer first
	for i in STROLLERS[GameManager.day_part]:
		var p := _spawn_stroller()
		p.position = _on_street(SIGHTS.pick_random()[0] + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8)))
		p.path.clear()
		p.indoors = false
		_next_errand(p)
	add_customer("traveler" if GameManager.total_customers_served == 0 else "")

func _on_state_changed(state: GameManager.GameState) -> void:
	process_mode = PROCESS_MODE_DISABLED if state == GameManager.GameState.PAUSED else PROCESS_MODE_INHERIT
	if state == GameManager.GameState.MAIN_MENU:
		restart()
		# The menu is a still life: put the first customer straight at the counter.
		var p = people[-1]
		p.position = p.path[-1]
		p.rotation.y = PI
		p.indoors = false
		p.path_index = p.path.size()
		p.on_arrive.call()

# --- who comes ------------------------------------------------------------------------------
func _pick_archetype() -> String:
	var weights := {}
	for id: String in GameData.table("people"):
		weights[id] = GameData.table("people")[id]["when"][GameManager.day_part]
	return GameData.weighted(weights)

func _pick_door() -> Dictionary:
	var weights := {}
	for i in DOORS.size():
		weights[str(i)] = DOORS[i]["busy"][GameManager.day_part]
	return DOORS[int(GameData.weighted(weights))]

func _spawn(id: String) -> Node3D:
	var p := Person.create(self, id, GameData.table("people")[id])
	var door := _pick_door()
	p.position = door["inside"]
	p.path = [door["outside"]]
	people.append(p)
	return p

func _spawn_stroller() -> Node3D:
	var p := _spawn(_pick_archetype())
	for i in randi_range(1, 3):
		p.errands.append(SIGHTS.pick_random())
	return p

func add_customer(id: String = "") -> void:
	var p := _spawn(id if id else _pick_archetype())
	p.role = "queueing"
	queue.append(p)
	_advance_queue()

func order_for(info: Dictionary) -> Dictionary:
	var item := {"bun": "classic", "sauces": [], "garnishes": []}
	for id: String in info["likes"]:
		if randf() > float(info["likes"][id]):
			continue
		if GameManager.unlocked_sauces.has(id):
			item["sauces"].append(id)
		elif GameManager.unlocked_garnishes.has(id):
			item["garnishes"].append(id)
	if item["sauces"].is_empty():
		item["sauces"].append(["mustard", "ketchup"].pick_random())
	if GameManager.unlocked_buns.has("sesame") and randf() < float(info["sesame"]):
		item["bun"] = "sesame"
	return item

# --- errands --------------------------------------------------------------------------------
func _on_street(pos: Vector3) -> Vector3:
	var point := NavigationServer3D.map_get_closest_point(_map, pos)
	return Vector3(point.x, 0.0, point.z)

func _go(p: Node3D, target: Vector3, arrived: Callable) -> void:
	var route := PackedVector3Array()
	var from: Vector3 = p.position
	if p.indoors and p.path.size() > 0:
		route.append(p.path[0]) # step out of the door first
		from = p.path[0]
	for point in NavigationServer3D.map_get_path(_map, from, target, true):
		route.append(Vector3(point.x, 0.0, point.z))
	# Take the last small step to the exact spot, but if it cannot be reached stop where the path ends.
	if route.is_empty() or Vector2(route[-1].x - target.x, route[-1].z - target.z).length() < 0.3:
		route.append(target)
	p.path = route
	p.path_index = 0
	p.stuck_time = 0.0
	p.on_arrive = arrived

func _next_errand(p: Node3D) -> void:
	if p.errands.is_empty():
		_leave(p)
		return
	var stop: Array = p.errands.pop_back()
	var place := _on_street(stop[0] + Vector3(randf_range(-0.7, 0.7), 0, randf_range(-0.7, 0.7)))
	_go(p, place, func() -> void:
		p.facing = stop[1]
		p.pause = randf_range(3.0, 9.0))

func _leave(p: Node3D) -> void:
	p.role = "leaving"
	p.hide_bubble()
	var door := _pick_door()
	_go(p, door["outside"], func() -> void:
		p.indoors = true
		p.path = [door["inside"]]
		p.path_index = 0
		p.on_arrive = func() -> void:
			people.erase(p)
			p.queue_free())

# --- queue and counter ----------------------------------------------------------------------
func _advance_queue() -> void:
	for i in COUNTER_ORDER:
		if counter[i] == null and not queue.is_empty():
			var p: Node3D = queue.pop_front()
			counter[i] = p
			p.slot = i
			p.role = "ordering"
			_go(p, COUNTER[i], _place_order.bind(p))
	for i in queue.size():
		var spot := Vector3(0.12 if i % 2 else -0.12, 0, 2.75 + i * 0.72)
		_go(queue[i], spot, _face.bind(queue[i], PI))

func _face(p: Node3D, yaw: float) -> void:
	p.facing = yaw

func _place_order(p: Node3D) -> void:
	p.facing = PI
	p.ticket = GameManager.open_ticket(p, p.slot, [order_for(p.info)], float(p.info["tip"]))
	p.show_order(p.ticket["items"])

func _on_item_served(ticket: Dictionary, result: Dictionary) -> void:
	var p = ticket["person"]
	if not is_instance_valid(p):
		return
	if GameManager.tickets.has(ticket):
		p.show_order(ticket["items"])
		return
	p.role = "served"
	p.show_reaction(tr("reaction." + result["quality"]).format({"tip": "%.2f" % result["tip"]}))
	p.pause = 2.2

# --- movement -------------------------------------------------------------------------------
static func ground_height(pos: Vector3) -> float:
	var inside := minf(minf(pos.x - COBBLES.position.x, COBBLES.end.x - pos.x), minf(pos.z - COBBLES.position.y, COBBLES.end.y - pos.z))
	return -0.07 * smoothstep(-0.10, 0.06, inside)

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	if GameManager.is_day_active:
		next_arrival -= delta
		if next_arrival <= 0.0:
			next_arrival = ARRIVAL_SECONDS[GameManager.day_part] * randf_range(0.6, 1.4)
			if queue.size() < QUEUE_LIMIT[GameManager.day_part]:
				add_customer()
	var strolling := 0
	var camera := get_viewport().get_camera_3d()
	var camera_position := camera.global_position if camera else Vector3.ZERO
	for p in people.duplicate():
		if p.role == "stroller":
			strolling += 1
		if p.is_walking():
			_walk(p, delta)
		else:
			p.rig.walking = false
			p.rotation.y = lerp_angle(p.rotation.y, p.facing, minf(1.0, delta * 6.0))
			if p.pause > 0.0:
				p.pause -= delta
				if p.pause <= 0.0:
					_after_pause(p)
		p.face_bubble_to(camera_position)
	if strolling < STROLLERS[GameManager.day_part] and randf() < delta * 0.8:
		_next_errand(_spawn_stroller())

func _after_pause(p: Node3D) -> void:
	if p.role == "served":
		counter[p.slot] = null
		_leave(p)
		_advance_queue()
	elif p.role == "stroller":
		_next_errand(p)

func _walk(p: Node3D, delta: float) -> void:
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
		for other in people:
			if other != p:
				push += _avoid(p.position, other.position, heading)
		var chef := get_tree().get_first_node_in_group("Player") as Node3D
		if chef:
			push += _avoid(p.position, chef.global_position, heading)
	var direction := (heading + push.limit_length(1.4)).normalized()
	var step: float = minf(p.speed * delta, to_go.length())
	var before: Vector3 = p.position
	var after: Vector3 = before + direction * step
	if push != Vector3.ZERO:
		var safe := _on_street(after)
		if Vector2(safe.x - after.x, safe.z - after.z).length() > 0.02:
			after = safe
	after.y = ground_height(after)
	p.position = after
	var progress := (after - before).dot(heading)
	p.stuck_time = p.stuck_time + delta if progress < step * 0.4 else maxf(0.0, p.stuck_time - delta * 0.5)
	if p.stuck_time > 3.0:
		p.stuck_time = 0.0
	p.rig.walking = true
	p.rig.walk_speed = p.speed
	p.rotation.y = lerp_angle(p.rotation.y, atan2(direction.x, direction.z), minf(1.0, delta * 7.0))

func _avoid(me: Vector3, them: Vector3, heading: Vector3) -> Vector3:
	var away := me - them
	away.y = 0.0
	var distance := away.length()
	if distance > PERSONAL_SPACE or distance < 0.001 or away.dot(heading) > 0.1:
		return Vector3.ZERO
	var side := Vector3(-heading.z, 0, heading.x) # everyone passes on the same side, so nobody dances
	return (away / distance * 0.6 + side) * (1.0 - distance / PERSONAL_SPACE) * 2.2
