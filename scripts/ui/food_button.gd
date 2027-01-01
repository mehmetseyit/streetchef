extends Button
## A picture with a name under it, and a small note in the corner (a price, or how many are wanted).

const Food = preload("res://scripts/core/food.gd")

var _name := Label.new()
var _note := Label.new()
var _picture := TextureRect.new()

func _init(kind: String, id: String, size_wanted: Vector2, picture: float) -> void:
	custom_minimum_size = size_wanted
	focus_mode = Control.FOCUS_NONE
	_picture.texture = Food.icon(kind, id)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_picture.offset_left = -picture * 0.5
	_picture.offset_right = picture * 0.5
	_picture.offset_top = 3
	_picture.offset_bottom = 3 + picture
	_name.text = Food.name_key(kind, id)
	_name.add_theme_font_size_override("font_size", 12)
	_name.add_theme_constant_override("line_spacing", -4)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_name.offset_top = picture + 3
	_name.offset_left = 2
	_name.offset_right = -2
	_note.add_theme_font_size_override("font_size", 14)
	_note.add_theme_color_override("font_color", Color("#FFE08A"))
	_note.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_note.add_theme_constant_override("outline_size", 5)
	_note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_note.position = Vector2(6, 2)
	for child: Control in [_picture, _name, _note]:
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(child)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {"normal": Color(0.21, 0.29, 0.33), "hover": Color(0.30, 0.41, 0.45), "pressed": Color(0.16, 0.22, 0.25), "disabled": Color(0.16, 0.21, 0.24, 0.8)}[state]
		style.set_corner_radius_all(8)
		add_theme_stylebox_override(state, style)

func set_note(text: String, affordable: bool = true) -> void:
	_note.text = text
	disabled = not affordable
	_picture.modulate = Color.WHITE if affordable else Color(1, 1, 1, 0.45)
	_name.modulate = Color.WHITE if affordable else Color(1, 1, 1, 0.55)
