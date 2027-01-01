extends PanelContainer
## Choose something out of a crate. It stays open, so several things can be taken one after the other.

const FoodButton = preload("res://scripts/ui/food_button.gd")
const TILE := Vector2(84, 92)
const COLUMNS := 7

var station: Node3D
var _grid := GridContainer.new()
var _buttons: Dictionary = {}
var _kind: String = ""

func _init() -> void:
	visible = false
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	add_child(_grid)

func open(crate: String, kind: String, ids: Array) -> void:
	for old in _grid.get_children():
		_grid.remove_child(old)
		old.queue_free()
	_buttons.clear()
	_kind = kind
	visible = not ids.is_empty()
	if not visible:
		return
	_grid.columns = mini(COLUMNS, ids.size())
	for id: String in ids:
		var button := FoodButton.new(kind, id, TILE, 54.0)
		button.pressed.connect(func() -> void: station.pick(crate, id))
		_grid.add_child(button)
		_buttons[id] = button
	refresh()
	reset_size()
	# Over the near edge of the counter, so the grill stays in view; above the replies to a customer
	var view := get_viewport_rect().size
	var at: Vector2 = station.station_camera.unproject_position(station.to_global(station.CRATE_POS[crate]))
	var bottom := 156.0 if not GameManager.choice.is_empty() else 10.0
	position = Vector2(at.x - size.x * 0.5, view.y - bottom - size.y).clamp(Vector2(24, 64), view - size - Vector2(24, 10))

## Shows what open orders need.
func refresh() -> void:
	for id: String in _buttons:
		var count := GameManager.wanted(_kind, id)
		_buttons[id].set_note("×%d" % count if count > 0 else "")
