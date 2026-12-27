extends RefCounted
## A map of where people can walk: a grid that knows, for every spot, the nearest walkable place and how
## far it is. Made once from the navigation mesh; lookups cost next to nothing.

const CELL := 0.125
const FAR := 1.0e6

var _origin: Vector2
var _wide: int
var _deep: int
var _nearest := PackedInt32Array()   ## per cell: index of the nearest walkable cell
var _open := PackedByteArray()
var _paths := AStarGrid2D.new()

## start: a point that is surely on the street; areas not connected to it do not count.
func build(nav_mesh: NavigationMesh, area: Rect2, start: Vector3) -> void:
	_origin = area.position
	_wide = ceili(area.size.x / CELL)
	_deep = ceili(area.size.y / CELL)
	var inside := PackedByteArray()
	inside.resize(_wide * _deep)
	var points := nav_mesh.get_vertices()
	for i in nav_mesh.get_polygon_count():
		var corners := PackedVector2Array()
		var box := Rect2()
		for index in nav_mesh.get_polygon(i):
			var corner := (Vector2(points[index].x, points[index].z) - _origin) / CELL
			box = Rect2(corner, Vector2.ZERO) if corners.is_empty() else box.expand(corner)
			corners.append(corner)
		for y in range(maxi(0, floori(box.position.y)), mini(_deep, ceili(box.end.y))):
			for x in range(maxi(0, floori(box.position.x)), mini(_wide, ceili(box.end.x))):
				if inside[y * _wide + x] == 0 and Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), corners):
					inside[y * _wide + x] = 1
	inside = _without_gaps(inside)
	# Only what can be reached from the street
	_open.resize(_wide * _deep)
	var todo := PackedInt32Array([_index(start)])
	_open[todo[0]] = 1
	while not todo.is_empty():
		var at := todo[-1]
		todo.remove_at(todo.size() - 1)
		for step: int in [1, -1, _wide, -_wide]:
			var next := at + step
			if next >= 0 and next < inside.size() and inside[next] == 1 and _open[next] == 0:
				_open[next] = 1
				todo.append(next)
	_spread()
	_paths.region = Rect2i(0, 0, _wide, _deep)
	_paths.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_paths.jumping_enabled = true
	_paths.update()
	for i in _open.size():
		if _open[i] == 0:
			_paths.set_point_solid(Vector2i(i % _wide, i / _wide))

## Leaves out passages too narrow for two people to pass each other.
func _without_gaps(inside: PackedByteArray) -> PackedByteArray:
	var around := PackedInt32Array()
	for y in range(-2, 3):
		for x in range(-2, 3):
			if absi(x) + absi(y) < 4:
				around.append(y * _wide + x)
	var wide := PackedByteArray()
	wide.resize(inside.size())
	for i in range(2 * _wide + 2, inside.size() - 2 * _wide - 2):
		if inside[i] == 0:
			continue
		var roomy := true
		for step in around:
			if inside[i + step] == 0:
				roomy = false
				break
		if roomy:
			for step in around:
				wide[i + step] = 1
	return wide

## Two sweeps over the grid hand the nearest walkable cell on from neighbour to neighbour.
func _spread() -> void:
	_nearest.resize(_open.size())
	for i in _open.size():
		_nearest[i] = i if _open[i] else -1
	for sweep in 2:
		var back := sweep == 1
		for n in _open.size():
			var i := _open.size() - 1 - n if back else n
			if _open[i]:
				continue
			var x := i % _wide
			var y := i / _wide
			var best := _gap(i, _nearest[i])
			for step: Vector2i in ([Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)] if back else [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)]):
				var nx := x + step.x
				var ny := y + step.y
				if nx < 0 or ny < 0 or nx >= _wide or ny >= _deep:
					continue
				var candidate := _nearest[ny * _wide + nx]
				var gap := _gap(i, candidate)
				if gap < best:
					best = gap
					_nearest[i] = candidate

func _gap(a: int, b: int) -> int:
	if b < 0:
		return 1 << 30
	var dx := a % _wide - b % _wide
	var dy := a / _wide - b / _wide
	return dx * dx + dy * dy

func _index(at: Vector3) -> int:
	return clampi(floori((at.z - _origin.y) / CELL), 0, _deep - 1) * _wide + clampi(floori((at.x - _origin.x) / CELL), 0, _wide - 1)

func is_open(at: Vector3) -> bool:
	return _open[_index(at)] == 1

## The closest place to walk; the point itself if it is fine.
func nearest(at: Vector3) -> Vector3:
	var i := _index(at)
	if _open[i]:
		return Vector3(at.x, 0.0, at.z)
	var j := _nearest[i]
	return _center(Vector2i(j % _wide, j / _wide))

## The way from one place to another, as the few points where it bends.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := _index(nearest(from))
	var b := _index(nearest(to))
	var cells := _paths.get_id_path(Vector2i(a % _wide, a / _wide), Vector2i(b % _wide, b / _wide))
	var bends := PackedVector3Array([nearest(from)])
	for i in range(1, cells.size()):
		if not sees(bends[-1], _center(cells[i])):
			bends.append(_center(cells[i - 1])) # the middle of a cell always sees the next one
	bends.append(nearest(to))
	return bends

func _center(cell: Vector2i) -> Vector3:
	return Vector3(_origin.x + (cell.x + 0.5) * CELL, 0.0, _origin.y + (cell.y + 0.5) * CELL)

## Can somebody walk straight from one place to the other?
func sees(from: Vector3, to: Vector3) -> bool:
	var way := Vector3(to.x - from.x, 0, to.z - from.z)
	var steps := ceili(way.length() / 0.1)
	for i in range(1, steps + 1):
		if _open[_index(from + way * i / steps)] == 0:
			return false
	return true
