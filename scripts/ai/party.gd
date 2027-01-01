extends RefCounted
## People who move through the street together: one person, a couple, a family, a football crowd...

var kind: String = "solo"        ## "solo" or a key of data/groups.json
var members: Array = []          ## persons; the first one leads and does the ordering
var state: String = "stroll"     ## stroll, queue, order, served, settle, eat, linger, leave
var timer: float = 0.0
var errands: Array = []          ## [Vector3 place, float yaw] still to visit
var travellers: Array = []       ## [person, place] of those following the leader for now
var door: Dictionary = {}        ## the way they are leaving by
var spot: Dictionary = {}        ## the table, bench... they occupy
var slot: int = -1               ## place at the counter
var ticket: Dictionary = {}
var food: Array = []             ## per member: what the chef made, {dish, drink}, or {} while they have nothing
var speaker: Node3D = null
var talk_timer: float = 0.0
var chatting: bool = false       ## busy with the chef: social.gd leaves them alone

func leader() -> Node3D:
	return members[0]

func size() -> int:
	return members.size()

## The one who keeps the leader company in line; everybody else goes ahead to find a table.
func companions() -> Array:
	return members.slice(1, 2)

func everyone_arrived() -> bool:
	return members.all(func(p: Node3D) -> bool: return not p.is_walking())

func center() -> Vector3:
	var sum := Vector3.ZERO
	for p in members:
		sum += p.position
	return sum / size()

func has_children() -> bool:
	return members.any(func(p: Node3D) -> bool: return p.age == "child")
