extends RefCounted
## Read-only game content from data/*.json (people, daily events, later food and dialogue).

static var _files: Dictionary = {}

static func table(name: String) -> Dictionary:
	if not _files.has(name):
		_files[name] = (load("res://data/%s.json" % name) as JSON).data
	return _files[name]

## Picks a key at random from {key: weight}.
static func weighted(weights: Dictionary) -> String:
	var total := 0.0
	for w in weights.values():
		total += float(w)
	var roll := randf() * total
	for key: String in weights:
		roll -= float(weights[key])
		if roll <= 0.0:
			return key
	return weights.keys()[-1]
