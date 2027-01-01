extends RefCounted
## Customers the chef has talked to. They keep their face and clothes, come back on later days,
## and remember what was said and what happened to them.

const LIMIT := 30

## {id, archetype, sex, age, look, character, visits, hearts, topics: {topic: reply}, marks: [what happened last time], day}
var guests: Array = []
var _next: int = 1

func remember(person: Node3D) -> Dictionary:
	if not person.guest.is_empty():
		return person.guest
	var guest := {"id": _next, "archetype": person.archetype, "sex": person.sex, "age": person.age, "look": person.look, "character": person.character,
		"visits": 1, "hearts": 0, "topics": {}, "marks": [], "day": GameManager.current_day}
	_next += 1
	guests.append(guest)
	person.guest = guest
	if guests.size() > LIMIT: # the one who made the least impression is forgotten
		var least: Dictionary = guests[0]
		for g: Dictionary in guests.slice(0, -1):
			if _weight(g) < _weight(least):
				least = g
		guests.erase(least)
	return guest

func _weight(guest: Dictionary) -> float:
	return absf(float(guest["hearts"])) + guest["visits"] + guest["marks"].size() - 0.3 * (GameManager.current_day - int(guest["day"]))

func mark(person: Node3D, what: String) -> void:
	if not person.guest.is_empty() and not person.guest["marks"].has(what):
		person.guest["marks"].append(what)

## Somebody who was here on an earlier day and is out at this time of day, or {}.
func someone(part: int, people: Dictionary, here: Array) -> Dictionary:
	var able := guests.filter(func(g: Dictionary) -> bool:
		return int(g["day"]) < GameManager.current_day and people.has(g["archetype"]) and float(people[g["archetype"]]["when"][part]) > 0.0 and not here.has(g["id"]))
	return able.pick_random() if not able.is_empty() else {}

func comes_back(guest: Dictionary) -> void:
	guest["visits"] += 1
	guest["day"] = GameManager.current_day

func to_save() -> Dictionary:
	return {"next": _next, "list": guests}

func from_save(data: Dictionary) -> void:
	_next = int(data.get("next", 1))
	guests = []
	for g: Dictionary in data.get("list", []):
		for key: String in ["id", "visits", "hearts", "day"]: # JSON knows no whole numbers
			g[key] = int(g[key])
		guests.append(g)
