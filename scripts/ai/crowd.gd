extends Node3D
## Everybody on the street. People come in parties (see party.gd) that stroll, queue, order, eat and
## chat; one loop moves them all. Paths come from a navigation mesh baked from the street's colliders.

const Person = preload("res://scripts/ai/person.gd")
const Party = preload("res://scripts/ai/party.gd")
const Ground = preload("res://scripts/ai/ground.gd")
const Steering = preload("res://scripts/ai/steering.gd")
const Social = preload("res://scripts/ai/social.gd")
const Talk = preload("res://scripts/ai/talk.gd")
const Places = preload("res://scripts/world/places.gd")
const Builder = preload("res://scripts/world/person_builder.gd")
const GameData = preload("res://scripts/core/game_data.gd")
const Food = preload("res://scripts/core/food.gd")

const COUNTER := [Vector3(0.98, 0, 1.72), Vector3(0.17, 0, 1.72), Vector3(-0.64, 0, 1.72)] ## left to right as the chef sees them
const COUNTER_ORDER := [1, 0, 2]
const COMPANION_STEP := 0.82                ## a friend waits this far behind the one who orders
const QUEUE_START := 3.75
const QUEUE_STEP := 0.95
const STROLLERS := [12, 18, 18, 16]         ## passers-by on the street, per part of the day
const ARRIVAL_SECONDS := [28.0, 36.0, 32.0, 38.0] ## between parties, for a small grill
const BIG_GRILL := 0.72                     ## a bigger grill brings them faster
const WITH_DRINK := [0.50, 0.25, 0.35, 0.25]
const DRINK_ONLY := [0.16, 0.05, 0.14, 0.06]
const SLOW_FOOD := 170.0                    ## seconds
const QUEUE_LIMIT := [2, 4, 3, 3]           ## parties who will wait behind the counter
const SOLO_SHARE := [0.66, 0.60, 0.46, 0.50]
const EAT_HERE := 0.8                       ## the rest take their food along
const COBBLES := Rect2(-4.8, 3.4, 10.8, 9.0)
const TABLE_ROOM := 1.2                     ## passers-by keep this far from the middle of a table
const DOOR_SECONDS := 0.9                   ## between two people using the same door
const SHELTER := 1.0                         ## umbrellas are closed this close to a shop front
const RETURNS := 0.35                        ## chance that the next customer is somebody the chef knows
const TROLLS := {"prankster": 2, "partygoer": 1.5, "football_fan": 1, "executive": 1, "motorcyclist": 1, "student": 1, "food_critic": 0.7}
const TROLL_SECONDS := [80.0, 150.0]
const WATCHERS := [0, 1, 2, 2]              ## who watch the chef on an ordinary day; a good streak brings more
const TOGETHER_UNTIL := 2.4                 ## metres before the goal where friends part to their own places

var people: Array = []
var parties: Array = []
var queue: Array = []                       ## parties
var counter: Array = [null, null, null]     ## parties
var spots: Array = Places.spots()
var social: RefCounted = Social.new(self)
var ground: RefCounted = Ground.new()
var steering: RefCounted = Steering.new(self)
var talk: Node = Talk.new()
var troll_clock: float = 60.0
var watch_clock: float = 6.0
var clock: float = 0.0
var stage: Vector3 = Vector3.ZERO           ## middle of the chef's dance floor
var stage_radius: float = 0.0               ## nobody walks onto it; 0 = there is none
var door_free_at: Dictionary = {}
var next_arrival: float = 0.0
var shelters: Array = Places.DOORS.map(func(d: Dictionary) -> Vector3: return d["outside"]) + Places.SIGHTS.map(func(s: Array) -> Vector3: return s[0])

func _ready() -> void:
	talk.name = "Talk"
	talk.crowd = self
	add_child(talk)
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
	# Keep clear of the people around the tables, too
	for area: Rect2 in Places.CLOSED:
		source.add_projected_obstruction(PackedVector3Array([Vector3(area.position.x, 0, area.position.y), Vector3(area.end.x, 0, area.position.y), Vector3(area.end.x, 0, area.end.y), Vector3(area.position.x, 0, area.end.y)]), -0.5, 2.0, true)
	for table: Vector3 in Places.TABLES:
		var ring := PackedVector3Array()
		for i in 12:
			ring.append(table + Vector3(sin(TAU * i / 12.0), 0, cos(TAU * i / 12.0)) * TABLE_ROOM)
		source.add_projected_obstruction(ring, -0.5, 2.0, true)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	ground.build(nav_mesh, Rect2(-13, -13.5, 28, 33), COUNTER[1])
	_measure_sights()

## How many can stand side by side at each window, and where.
func _measure_sights() -> void:
	for spot in spots:
		if spot["kind"] in ["sight", "watch"]:
			var yaw: float = spot["yaw"]
			var along := Vector3(cos(yaw), 0, -sin(yaw))
			spot["center"] = on_street(spot["center"])
			spot["offsets"] = [0.0]
			for offset: float in [0.7, -0.7]:
				if spot["offsets"].size() < spot["room"] and ground.sees(spot["center"], spot["center"] + along * offset):
					spot["offsets"].append(offset)
			spot["room"] = spot["offsets"].size()

func clear() -> void:
	for p in people:
		p.queue_free()
	people.clear()
	parties.clear()
	queue.clear()
	counter = [null, null, null]
	for spot in spots:
		spot["busy"] = false
	door_free_at.clear()
	talk.reset()

## Clears the street and fills it for the current part of the day.
func restart() -> void:
	clear()
	next_arrival = 25.0 if GameManager.total_customers_served == 0 else 5.0 # a new player meets one customer first
	troll_clock = randf_range(TROLL_SECONDS[0], TROLL_SECONDS[1])
	watch_clock = 6.0
	while people.size() < _strollers_wanted():
		var party := _new_party()
		var start := _free_place(Vector3(0.5, 0, 8.0), 9.0)
		for i in party.size():
			var p: Node3D = party.members[i]
			p.position = on_street(start + Vector3(sin(TAU * i / party.size()), 0, cos(TAU * i / party.size())) * (0.5 if party.size() > 1 else 0.0))
			p.path.clear()
			p.waiting = 0.0
			p.visible = true
			p.indoors = false
		party.errands.append(1)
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
			p.waiting = 0.0
			p.visible = true
			p.path_index = p.path.size()
			p.arrive()

# --- who comes ------------------------------------------------------------------------------
## The day's event changes how many people are out...
func _strollers_wanted() -> int:
	return roundi(STROLLERS[GameManager.day_part] * float(GameManager.street_event().get("crowd", 1.0)))

## ...and who feels like coming: a factor for a person type or group.
func _interest(id: String) -> float:
	var factor := 1.0
	var wishes: Dictionary = GameManager.street_event().get("interest", {})
	for who: String in wishes:
		if who == id or GameData.table("people").get(id, {}).get("tags", []).has(who):
			factor *= float(wishes[who])
	return factor

func _pick_archetype() -> String:
	var weights := {}
	for id: String in GameData.table("people"):
		var info: Dictionary = GameData.table("people")[id]
		weights[id] = float(info["when"][GameManager.day_part]) * float(info.get("group_only", 1.0)) * _interest(id)
	return GameData.weighted(weights)

func _pick_door() -> Dictionary:
	var weights := {}
	for i in Places.DOORS.size():
		var leaving: int = parties.filter(func(q: RefCounted) -> bool: return q.door == Places.DOORS[i]).size()
		weights[str(i)] = Places.DOORS[i]["busy"][GameManager.day_part] / (1.0 + 4.0 * leaving) # nobody likes a crowded door
	return Places.DOORS[int(GameData.weighted(weights))]

## A person or a group stepping out of one of the doors. id: a person type, a group type or "" for anyone.
## guest: somebody from the guest book instead.
func _new_party(id: String = "", guest: Dictionary = {}) -> RefCounted:
	var party := Party.new()
	var groups := GameData.table("groups")
	var cast: Array[String] = []
	if id.is_empty() and randf() > SOLO_SHARE[GameManager.day_part]:
		var weights := {}
		for g: String in groups:
			weights[g] = float(groups[g]["when"][GameManager.day_part]) * _interest(g)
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
		var p := Person.create(self, type, GameData.table("people")[type], who.get_slice(":", 1) if who.contains(":") else "", uniform, guest)
		p.party = party
		p.position = _door_point(door, "inside", 1.0)
		p.path = [_door_point(door, "outside", 1.0)]
		p.waiting = _door_turn(door) # one after the other
		p.visible = false
		party.members.append(p)
		party.food.append({})
		people.append(p)
	_hand_out_umbrellas(party)
	var pace: float = party.members.map(func(p: Node3D) -> float: return p.speed).min()
	for p in party.members:
		p.speed = pace * (1.0 - 0.05 * (party.size() - 1)) # the bigger the group, the slower
	parties.append(party)
	return party

## In the rain most people carry an umbrella; friends next to each other share one.
func _hand_out_umbrellas(party: RefCounted) -> void:
	if not GameManager.street_event().get("rain", false):
		return
	var shared := false
	for p in party.members:
		shared = not shared and randf() < float(p.info.get("umbrella", 0.85)) and p.rig.carry_umbrella()

func _is_sheltered(at: Vector3) -> bool:
	return shelters.any(func(place: Vector3) -> bool: return at.distance_squared_to(place) < SHELTER * SHELTER)

func _new_strollers() -> RefCounted:
	var party := _new_party()
	for i in randi_range(1, 3):
		party.errands.append(1)
	return party

func add_customer(id: String = "") -> void:
	var known := {}
	var troll := false
	if id.is_empty() and GameManager.is_day_active:
		if troll_clock <= 0.0 and not people.any(func(p: Node3D) -> bool: return p.role == "troll"):
			troll = true
			id = GameData.weighted(TROLLS)
			troll_clock = randf_range(TROLL_SECONDS[0], TROLL_SECONDS[1])
		elif randf() < RETURNS:
			known = GameManager.guests.someone(GameManager.day_part, GameData.table("people"), people.map(func(p: Node3D) -> int: return p.guest.get("id", 0)))
			id = known.get("archetype", "")
	var party := _new_party(id, known)
	if troll:
		party.leader().role = "troll"
	if not known.is_empty():
		party.leader().came_with = known["marks"]
		known["marks"] = []
		GameManager.guests.comes_back(known)
	_join_queue(party)

func _join_queue(party: RefCounted) -> void:
	party.state = "queue"
	queue.append(party)
	if party.size() > party.companions().size() + 1:
		_send_to_spot(party, party.members.slice(1 + party.companions().size()))
	_advance_queue()

## What a party asks for, one dish each and sometimes a drink. Whole squads eat the same.
func orders_for(party: RefCounted) -> Array:
	var items: Array = []
	var same := {}
	for i in party.size():
		var p: Node3D = party.members[i]
		if randf() < DRINK_ONLY[GameManager.day_part] and party.size() < 3:
			items.append({"drink": _pick_drink(p), "owner": i})
			continue
		var item := order_for(p.info, p.age)
		if party.kind == "squad":
			same = item if same.is_empty() else same
			item = same.duplicate(true)
		items.append(item.merged({"owner": i}))
		if randf() < WITH_DRINK[GameManager.day_part] * (1.0 if party.size() == 1 else 0.5):
			items.append({"drink": _pick_drink(p), "owner": i})
	return items

func _pick_drink(p: Node3D) -> String:
	var weights := {}
	for id: String in GameManager.menu["drinks"]:
		var drink: Dictionary = Food.table("drinks")[id]
		if not (p.is_minor() and drink.get("adults", false)):
			weights[id] = drink["when"][GameManager.day_part]
	return GameData.weighted(weights)

func order_for(info: Dictionary, age: String = "adult") -> Dictionary:
	var taste: Dictionary = GameData.table("tastes")[info["taste"]]
	var weights := {}
	for id: String in GameManager.menu["dishes"]:
		var dish: Dictionary = Food.table("dishes")[id]
		var weight: float = dish["when"][GameManager.day_part]
		for tag: String in dish["tags"]:
			weight *= float(taste["likes"].get(tag, 1.0)) * (2.0 if tag == "protein" and info.get("tags", []).has("fit") else 1.0)
		weights[id] = weight * _looks_good(dish.get("main", ""))
	var item := Food.dish_item(GameData.weighted(weights))
	if item["dish"] != "hot_dog":
		return item
	item["bread"] = _pick_part("breads", "bun", taste)
	item["main"] = _pick_part("mains", "sausage", taste) if age != "child" else "beef_frank"
	for kind: String in ["sauces", "toppings"]:
		var most: int = taste["most"][0 if kind == "sauces" else 1]
		var choices: Array = GameManager.menu[kind].duplicate()
		choices.shuffle()
		for id: String in choices:
			if item[kind].size() < most and randf() < float(taste.get(id, 0.0)) and (id != "caramelized_onion" or GameManager.kitchen["onions"]):
				item[kind].append(id)
	if item["sauces"].is_empty():
		item["sauces"].append(["mustard", "ketchup"].pick_random())
	item["toasted"] = GameManager.current_modifier.has("toast_bonus")
	return item

func _pick_part(kind: String, family: String, taste: Dictionary) -> String:
	var weights := {}
	for id: String in GameManager.menu[kind]:
		if Food.table(kind)[id].get("family", "") == family:
			weights[id] = float(taste.get(id, 1.0)) * (_looks_good(id) if kind == "mains" else 1.0)
	return GameData.weighted(weights)

## People want what they see on the grill. What takes long and is not there yet is only asked for now and then.
func _looks_good(main: String) -> float:
	if GameManager.kitchen["mains"].get(main, 0) > 0:
		return 2.5
	return 0.3 if float(Food.main(main).get("seconds", 0.0)) >= SLOW_FOOD else 1.0

# --- walking orders -------------------------------------------------------------------------
func on_street(pos: Vector3) -> Vector3:
	return ground.nearest(pos)

## A spot with room around it, not too far from a point.
func _free_place(near: Vector3, reach: float) -> Vector3:
	var best := near
	var best_room := -1.0
	for i in 14:
		var angle := randf() * TAU
		var at := on_street(near + Vector3(sin(angle), 0, cos(angle)) * sqrt(randf()) * reach)
		if absf(at.x) < 1.6 and at.z < 8.0 or not _is_free(at + (at - near).normalized() * 0.5):
			continue # leave the queue alone, and stay out of corners
		var room := 3.0
		for p in people:
			room = minf(room, at.distance_to(p.path[-1] if p.path_index < p.path.size() else p.position))
		for spot in spots:
			room = minf(room, at.distance_to(spot["center"]) - 0.6)
		if room > best_room:
			best_room = room
			best = at
	return best

## reach: how far the last step may leave the walkable ground, to sit on a bench for example.
func _go(p: Node3D, target: Vector3, arrived: Callable, reach: float = 0.3) -> void:
	var route := PackedVector3Array()
	var from: Vector3 = p.position
	if p.indoors and p.path.size() > 0:
		route.append(p.path[0]) # step out of the door first
		from = p.path[0]
	p.rig.sit_height = 0.0
	p.seat_height = 0.0
	route.append_array(ground.path(from, target))
	# Take the last small step to the exact spot, but if it cannot be reached stop where the path ends.
	if route.is_empty() or Vector2(route[-1].x - target.x, route[-1].z - target.z).length() < reach:
		route.append(target)
	p.path = route
	p.path_index = 0
	p.leader = null
	p.flexible = reach <= 0.3
	p.no_progress = 0.0
	p.best_left = INF
	p.on_arrive = arrived

## Friends walk together, then each to their own place. places: per member [position, what to do there, reach].
func _travel(party: RefCounted, who: Array, places: Array) -> void:
	for i in who.size():
		_go(who[i], places[i][0], places[i][1], places[i][2])
	var first: Node3D = who[0]
	var shape: Array = steering.FORMATIONS[clampi(who.size(), 2, 4)]
	for i in range(1, mini(who.size(), 4)):
		var p: Node3D = who[i]
		if first.position.distance_to(places[0][0]) > TOGETHER_UNTIL + 1.0 and p.position.distance_to(first.position) < 3.0:
			p.leader = first
			p.formation = shape[i - 1]
			p.rank = i
			party.travellers.append([p, places[i]])

## Friends who are nearly there stop following and head for their own places.
func _part(party: RefCounted) -> void:
	for entry in party.travellers.duplicate():
		var p: Node3D = entry[0]
		var goal: Vector3 = entry[1][0]
		if p.leader == null or not p.leader.is_walking() or p.leader.position.distance_to(p.leader.path[-1]) < TOGETHER_UNTIL or p.position.distance_to(goal) < 1.2:
			party.travellers.erase(entry)
			_go(p, goal, entry[1][1], entry[1][2])

## A new path to the same place, for someone who lost sight of the old one.
func find_way(p: Node3D) -> void:
	var tried := [p.no_progress, p.best_left]
	_go(p, p.path[-1], p.on_arrive, 0.3 if p.flexible else 1.1)
	p.no_progress = tried[0]
	p.best_left = tried[1]

func _is_free(at: Vector3) -> bool:
	return ground.is_open(at) and not people.any(func(p: Node3D) -> bool: return p.position.distance_to(at) < 0.3)

func _face(p: Node3D, yaw: float) -> void:
	p.facing = yaw

func _face_point(p: Node3D, point: Vector3) -> void:
	p.facing = atan2(point.x - p.position.x, point.z - p.position.z)

func _next_errand(party: RefCounted) -> void:
	_free_spot(party)
	party.state = "stroll"
	party.timer = randf_range(6.0, 15.0) if party.size() > 1 else randf_range(4.0, 10.0)
	if party.errands.is_empty():
		_leave(party)
		return
	party.errands.pop_back()
	if randf() < 0.5: # have a rest or a chat instead of window-shopping
		party.timer *= 2.2
		if _take_spot(party, _seats() if party.size() <= 3 and randf() < 0.75 else ["circle"]):
			_send_to_spot(party, party.members)
			return
	var places := []
	if _take_spot(party, ["sight"]): # side by side in front of a window
		var yaw: float = party.spot["yaw"]
		var along := Vector3(cos(yaw), 0, -sin(yaw))
		for i in party.size():
			places.append([on_street(party.spot["center"] + along * party.spot["offsets"][i]), _face.bind(party.members[i], yaw), 0.3])
	else:
		var at := _free_place(party.leader().position, 6.0)
		for i in party.size():
			var angle: float = TAU * i / party.size()
			places.append([on_street(at + Vector3(sin(angle), 0, cos(angle)) * (0.55 if party.size() > 1 else 0.0)), _face.bind(party.members[i], angle + PI), 0.3])
	_travel(party, party.members, places)

# --- doors ----------------------------------------------------------------------------------
## Those coming out and those going in keep to their own side of the door.
func _door_point(door: Dictionary, where: String, side: float) -> Vector3:
	var out: Vector3 = (door["outside"] - door["inside"]).normalized()
	return door[where] + Vector3(-out.z, 0, out.x) * 0.24 * side

## Seconds until it is somebody's turn to use the door.
func _door_turn(door: Dictionary) -> float:
	var free_at := maxf(clock, float(door_free_at.get(door["inside"], 0.0)))
	door_free_at[door["inside"]] = free_at + DOOR_SECONDS
	return free_at - clock + 0.01

func _leave(party: RefCounted) -> void:
	party.state = "leave"
	party.travellers.clear()
	_free_spot(party)
	var door := _pick_door()
	party.door = door
	var places := []
	var out: Vector3 = (door["outside"] - door["inside"]).normalized()
	for i in party.size():
		party.members[i].hide_bubble()
		party.members[i].playing = false
		places.append([on_street(_door_point(door, "outside", -1.0) + out * 0.75 * i), _go_inside.bind(party.members[i], door), 0.3])
	_travel(party, party.members, places)

func _go_inside(p: Node3D, door: Dictionary) -> void:
	if p.position.distance_to(_door_point(door, "outside", -1.0)) > 0.35: # the ones in front go first
		var free_at: float = door_free_at.get(door["inside"], 0.0)
		if free_at > clock + 0.05:
			p.facing = atan2(door["inside"].x - p.position.x, door["inside"].z - p.position.z)
			get_tree().create_timer(free_at - clock + 0.1, false).timeout.connect(p.retry.bind(_go_inside.bind(p, door)))
			return
	_door_turn(door)
	p.leader = null
	p.indoors = true
	p.going_home = true
	p.path = [_door_point(door, "outside", -1.0), _door_point(door, "inside", -1.0)]
	p.path_index = 0
	p.on_arrive = _vanish.bind(p)

func _vanish(p: Node3D) -> void:
	people.erase(p)
	p.party.members.erase(p)
	if p.party.members.is_empty():
		parties.erase(p.party)
	p.queue_free()

# --- places to settle -----------------------------------------------------------------------
## Nobody sits down on a wet bench.
func _seats() -> Array:
	return ["circle"] if GameManager.street_event().get("rain", false) else ["bench", "rim", "bistro"]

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
	if party.spot.is_empty() and not _take_spot(party, ["table"]) and not _take_spot(party, _seats() + ["circle"]):
		# Everything is taken: make a ring of their own where there is room
		party.spot = {"kind": "circle", "center": _free_place(Vector3(0.5, 0, 8.0), 8.0), "radius": 0.6, "seats": [], "room": 5, "busy": true}
	var spot: Dictionary = party.spot
	var places := []
	for p in who:
		var i: int = party.members.find(p)
		if spot["seats"].is_empty():
			var angle: float = TAU * i / party.size() + 0.5
			var place: Vector3 = spot["center"] + Vector3(sin(angle), 0, cos(angle)) * maxf(float(spot["radius"]), 0.36 / sin(PI / maxi(2, party.size())))
			if spot["kind"] == "table":
				places.append([place, _face.bind(p, angle + PI), 1.1])
			else:
				places.append([on_street(place), _face.bind(p, angle + PI), 0.3])
		else:
			places.append([spot["seats"][i][0], _sit.bind(p, spot["seats"][i]), 1.1])
	_travel(party, who, places)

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
			_line_up(party, COUNTER[i], COUNTER[i] + Vector3(0, 0, COMPANION_STEP), _place_order.bind(party))
	for i in queue.size():
		var at := Vector3(-0.33 if queue[i].size() > 1 else 0.0, 0, QUEUE_START + i * QUEUE_STEP)
		_line_up(queue[i], at, at + Vector3(0.68, 0, 0), _face.bind(queue[i].leader(), PI))

func _line_up(party: RefCounted, place: Vector3, friend_place: Vector3, arrived: Callable) -> void:
	party.travellers = party.travellers.filter(func(entry: Array) -> bool: return entry[0] != party.leader() and not party.companions().has(entry[0]))
	var who: Array = [party.leader()] + party.companions()
	var places := [[place, arrived, 1.1]]
	for friend in party.companions():
		places.append([friend_place, _face.bind(friend, PI), 1.1])
	_travel(party, who, places)

func _place_order(party: RefCounted) -> void:
	var p: Node3D = party.leader()
	p.facing = PI
	var items := orders_for(party)
	var title := "person." + String(p.archetype) if party.size() == 1 else "group." + String(party.kind)
	party.ticket = GameManager.open_ticket(p, party.slot, items, float(p.info["tip"]), title)
	p.show_order(items)
	party.ticket["mood"] = p.mood
	talk.ordered(party)

func _on_item_served(ticket: Dictionary, result: Dictionary) -> void:
	var p = ticket["person"]
	if not is_instance_valid(p):
		return
	var party: RefCounted = p.party
	var who: int = result["item"]["owner"]
	party.food[who]["drink" if result["build"].has("drink") else "dish"] = result["build"]
	if party.companions().has(party.members[who]) and not ticket["items"].any(func(i: Dictionary) -> bool: return i["owner"] == who and not i["done"]):
		_serve(party, who)
	if GameManager.tickets.has(ticket):
		p.show_order(ticket["items"])
		return
	party.state = "served"
	party.timer = 2.2
	party.chatting = false
	p.rig.talking = false
	p.show_reaction(tr("reaction.treat") if result["treat"] else tr("reaction." + result["quality"]).format({"tip": "%.2f" % result["tip"]}))
	talk.served(party, result)
	social.thank(party, result["quality"])

## Hands a member their food, once.
func _serve(party: RefCounted, i: int) -> void:
	if not party.food[i].is_empty():
		party.members[i].start_eating(party.food[i])
		party.food[i] = {}

func _after_served(party: RefCounted) -> void:
	counter[party.slot] = null
	party.leader().hide_bubble()
	party.timer = 0.0
	if randf() < EAT_HERE or not party.spot.is_empty() or party.size() > 1:
		party.state = "settle"
		if party.spot.is_empty():
			_send_to_spot(party, party.members)
		else:
			_send_to_spot(party, [party.leader()] + party.companions())
	else: # takes it along
		_serve(party, 0)
		_leave(party)
	get_tree().create_timer(1.3, false).timeout.connect(_advance_queue) # let them step aside first

# --- an audience ----------------------------------------------------------------------------
func watching() -> Array:
	return people.filter(func(p: Node3D) -> bool: return p.party.state == "watch" and not p.is_walking())

func _gather_watchers() -> void:
	var streak: int = GameManager.temper.streak
	var wanted: int = WATCHERS[GameManager.day_part] + (0 if streak < 3 else 3 if streak < 6 else 6 if streak < 10 else 9)
	if GameManager.temper.mood < -0.25 or people.filter(func(p: Node3D) -> bool: return p.party.state == "watch").size() >= wanted:
		return
	if GameManager.day_part > 0 and randf() < 0.5 and people.size() < STROLLERS[GameManager.day_part] + 12:
		var fans := _new_party("fans")
		for p in fans.members:
			p.role = "fan"
		if not _go_watch(fans):
			_next_errand(fans)
		return
	for party in parties: # otherwise passers-by stop to look
		if party.state == "stroll" and party.size() <= 3 and party.everyone_arrived() and party.leader().position.distance_to(Vector3(0, 0, 4)) < 8.0 and _go_watch(party):
			return

func _go_watch(party: RefCounted) -> bool:
	if not _take_spot(party, ["watch"]):
		return false
	party.state = "watch"
	party.timer = randf_range(25.0, 55.0)
	var yaw: float = party.spot["yaw"]
	var places := []
	for i in party.size():
		places.append([on_street(party.spot["center"] + Vector3(cos(yaw), 0, -sin(yaw)) * party.spot["offsets"][i]), _face.bind(party.members[i], yaw), 0.3])
	_travel(party, party.members, places)
	return true

func _stop_watching(party: RefCounted) -> void:
	_free_spot(party)
	if party.kind == "fans" and randf() < 0.7 and queue.size() < QUEUE_LIMIT[GameManager.day_part]:
		_join_queue(party)
		if party.size() > party.companions().size() + 1:
			_send_to_spot(party, party.members.slice(1 + party.companions().size()))
		_advance_queue()
	else:
		party.errands = [1]
		_next_errand(party)

## Clears a round place on the street. Whoever is on it steps aside, whoever comes along stops at the edge to watch.
func open_stage(middle: Vector3, radius: float) -> void:
	stage = middle
	stage_radius = radius
	for p in people:
		if not p.indoors and not p.is_walking() and not p.is_eating() and p.position.distance_to(middle) < radius + 7.0:
			p.rig.start_gesture("", 0.0)
			p.rig.talking = false
			if p.seat_height == 0.0:
				var before: float = p.facing
				_face_point(p, middle)
				p.set_meta("before", [before, p.facing])

func close_stage() -> void:
	stage_radius = 0.0
	for p in people:
		if p.has_meta("before"):
			if p.facing == p.get_meta("before")[1]: # otherwise they have found something else to do
				p.facing = p.get_meta("before")[0]
			p.remove_meta("before")

func is_on_stage(p: Node3D) -> bool:
	return stage_radius > 0.0 and not p.indoors and Vector2(p.position.x - stage.x, p.position.z - stage.z).length() < stage_radius

# --- when the chef loses his temper ---------------------------------------------------------
## The customer is out of the queue and out of everybody's hands until send_off().
func take_out(party: RefCounted) -> void:
	GameManager.cancel_ticket(party.ticket)
	party.leader().hide_bubble()
	party.leader().role = ""
	party.state = "show"
	party.chatting = true

## Somewhere free on the square, a good flight away.
func landing_place(from: Vector3) -> Vector3:
	var best := on_street(from + Vector3(-1.5, 0, 6.0))
	var best_room := -1.0
	for i in 16:
		var at := on_street(from + Vector3(randf_range(-4.0, 4.0), 0, randf_range(5.0, 8.5)))
		if at.distance_to(Places.FOUNTAIN) < 2.3 or not ground.is_open(at):
			continue
		var room := 3.0
		for p in people:
			room = minf(room, at.distance_to(p.position))
		if room > best_room:
			best_room = room
			best = at
	return best

func send_off(party: RefCounted) -> void:
	party.chatting = false
	counter[party.slot] = null
	_leave(party)
	get_tree().create_timer(1.3, false).timeout.connect(_advance_queue)

# --- one step of everybody's day --------------------------------------------------------------
func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	clock += delta
	if GameManager.is_day_active and not GameManager.show_running:
		troll_clock -= delta
		watch_clock -= delta
		if watch_clock <= 0.0:
			watch_clock = 3.0
			_gather_watchers()
		next_arrival -= delta
		if next_arrival <= 0.0:
			next_arrival = ARRIVAL_SECONDS[GameManager.day_part] * randf_range(0.6, 1.4) / float(GameManager.current_modifier.get("crowd", 1.0)) / float(GameManager.current_modifier.get("pace", 1.0)) * (BIG_GRILL if GameManager.grill_capacity > GameManager.GRILL_PLACES[0] else 1.0)
			if queue.size() < QUEUE_LIMIT[GameManager.day_part]:
				add_customer()
	var strolling := 0
	for party in parties.duplicate():
		if party.state in ["stroll", "watch"]:
			strolling += party.size()
		if not party.travellers.is_empty():
			_part(party)
		_update_party(party, delta)
	if strolling < _strollers_wanted() and randf() < delta * 0.8:
		_next_errand(_new_strollers())
	var camera := get_viewport().get_camera_3d()
	var camera_position := camera.global_position if camera else Vector3.ZERO
	var chef := get_tree().get_first_node_in_group("Player") as Node3D
	steering.update(delta, chef)
	for p in people:
		if p.waiting <= 0.0:
			p.visible = not p.faded
		if p.is_eating() and p.rig.is_ready():
			p.eat(delta)
		p.face_bubble_to(camera_position)
		if p.rig.has_umbrella():
			p.rig.umbrella_up = not p.indoors and not _is_sheltered(p.position)
	if stage_radius == 0.0:
		social.update(delta)

func _update_party(party: RefCounted, delta: float) -> void:
	match party.state:
		"stroll":
			if party.everyone_arrived():
				party.timer -= delta
				if party.timer <= 0.0:
					_next_errand(party)
		"watch":
			if party.everyone_arrived():
				party.timer -= delta
				if party.timer <= 0.0:
					_stop_watching(party)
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
	_go(p, on_street(middle + Vector3(sin(angle), 0, cos(angle)) * randf_range(1.2, 2.4)), _play.bind(p, party))

# --- movement -------------------------------------------------------------------------------
static func ground_height(pos: Vector3) -> float:
	var inside := minf(minf(pos.x - COBBLES.position.x, COBBLES.end.x - pos.x), minf(pos.z - COBBLES.position.y, COBBLES.end.y - pos.z))
	return -0.07 * smoothstep(-0.10, 0.06, inside)
