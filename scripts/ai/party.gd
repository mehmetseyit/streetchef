extends RefCounted
## People who move through the street together: one person, a couple, a family, a football crowd...

var kind: String = "solo"        ## "solo" or a key of data/groups.json
var members: Array = []          ## persons; the first one leads and does the ordering
var state: String = "stroll"     ## stroll, queue, order, served, settle, eat, linger, leave
var timer: float = 0.0
var errands: Array = []          ## [Vector3 place, float yaw] still to visit
var spot: Dictionary = {}        ## the table, bench... they occupy
var slot: int = -1               ## place at the counter
var ticket: Dictionary = {}
var food: Array = []             ## per member: prop parts, or [] while they have nothing
var speaker: Node3D = null
var talk_timer: float = 0.0

func leader() -> Node3D:
	return members[0]

func size() -> int:
	return members.size()

## Those who stand in line with the leader; bigger groups send the rest ahead to a table.
func companions() -> Array:
	return members.slice(1) if size() <= 3 else []

func everyone_arrived() -> bool:
	return members.all(func(p: Node3D) -> bool: return not p.is_walking())

func center() -> Vector3:
	var sum := Vector3.ZERO
	for p in members:
		sum += p.position
	return sum / size()

func has_children() -> bool:
	return members.any(func(p: Node3D) -> bool: return p.age == "child")
