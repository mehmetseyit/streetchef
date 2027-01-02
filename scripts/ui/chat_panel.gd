extends Control
## What people say, in bubbles that point at their face and carry their number, name and colour, and the
## player's answers: three buttons (or the keys 1, 2, 3) with a bar that shows how long they wait.
## Everything here is read from GameManager.

const GameData = preload("res://scripts/core/game_data.gd")
const BUTTON := Vector2(208, 86)
const ICONS := {"kind": "💛", "joke": "😄", "ask": "🤔", "gruff": "😤", "treat": "🎁"}
const COLORS := {"talk": Color("#6FB7C9"), "show": Color("#F2C14E"), "temper": Color("#E0503C")}
const BUBBLE_WIDTH := 390.0
const CHEST := 236.0            ## below the faces and orders of the others at the counter

var panel: PanelContainer
var title: Label
var timer_bar: ProgressBar
var buttons: Array[Button] = []
var bubbles: Dictionary = {} ## "chef" / "guest" -> {box, style, name, label, who, left, tip (what it points at)}
var skip_label: Label
var _style := StyleBoxFlat.new()
var _fill := StyleBoxFlat.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_panel()
	_add_bubble("guest", Color(1.0, 0.98, 0.93, 0.96), Color("#2A2420"))
	_add_bubble("chef", Color(1.0, 0.86, 0.50, 0.97), Color("#2A2420"))
	skip_label = Label.new()
	skip_label.text = "show.skip"
	skip_label.add_theme_font_size_override("font_size", 14)
	skip_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	skip_label.modulate.a = 0.8
	add_child(skip_label)
	GameManager.choice_changed.connect(_show_choice)
	GameManager.said.connect(_on_said)
	GameManager.state_changed.connect(func(state: GameManager.GameState) -> void: if state != GameManager.GameState.PAUSED and state != GameManager.GameState.GAMEPLAY_COOKING: _hush())
	_show_choice()

func _build_panel() -> void:
	_style.bg_color = Color(0.13, 0.19, 0.22, 0.94)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(12)
	_style.set_content_margin_all(8)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP # no grabbing sausages through it
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	title = Label.new()
	title.add_theme_font_size_override("font_size", 15)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	box.add_child(title)
	timer_bar = ProgressBar.new()
	timer_bar.show_percentage = false
	timer_bar.custom_minimum_size.y = 5
	timer_bar.max_value = 1.0
	timer_bar.step = 0.0
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.4)
	timer_bar.add_theme_stylebox_override("background", back)
	timer_bar.add_theme_stylebox_override("fill", _fill)
	box.add_child(timer_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	box.add_child(row)
	for i in 3:
		var button := Button.new()
		button.custom_minimum_size = BUTTON
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.focus_mode = Control.FOCUS_NONE
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.add_theme_font_size_override("font_size", 14)
		button.pressed.connect(_choose.bind(i))
		row.add_child(button)
		buttons.append(button)

func _add_bubble(id: String, back: Color, ink: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = back
	style.set_corner_radius_all(14)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 7
	style.content_margin_bottom = 8
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.shadow_size = 5
	style.border_color = back
	style.set_border_width_all(3)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", style)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.visible = false
	add_child(box)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 1)
	box.add_child(lines)
	var plate := Label.new() # who it is
	plate.add_theme_font_size_override("font_size", 14)
	plate.add_theme_color_override("font_color", ink)
	plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var band := StyleBoxFlat.new()
	band.set_corner_radius_all(7)
	band.content_margin_left = 8
	band.content_margin_right = 8
	plate.add_theme_stylebox_override("normal", band)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lines.add_child(plate)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", ink)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lines.add_child(label)
	bubbles[id] = {"box": box, "style": style, "back": back, "name": plate, "band": band, "label": label, "who": null, "left": 0.0, "tip": Vector2.INF}

func _choose(index: int) -> void:
	AudioManager.play_ui_click()
	GameManager.choose(index)

func _unhandled_key_input(event: InputEvent) -> void:
	if not panel.visible or not event.is_pressed() or event.is_echo():
		return
	var index := [KEY_1, KEY_2, KEY_3].find((event as InputEventKey).keycode)
	if index == -1:
		index = [KEY_KP_1, KEY_KP_2, KEY_KP_3].find((event as InputEventKey).keycode)
	if index >= 0:
		get_viewport().set_input_as_handled()
		_choose(index)

func _show_choice() -> void:
	var choice: Dictionary = GameManager.choice
	if choice.is_empty():
		panel.visible = false
		return
	title.text = choice["title"]
	_style.border_color = choice.get("color", COLORS[choice["kind"]])
	_fill.bg_color = _style.border_color
	title.add_theme_color_override("font_color", choice.get("color", Color.WHITE))
	for i in buttons.size():
		var text: String = choice["options"][i]
		buttons[i].text = "%d  %s %s" % [i + 1, ICONS[choice["icons"][i]], text] if choice["kind"] == "talk" else "%d  %s" % [i + 1, text]
	panel.reset_size()

func _on_said(who: Node3D, text: String, seconds: float) -> void:
	var bubble: Dictionary = bubbles["guest" if who else "chef"]
	_let_go(bubble)
	bubble["who"] = who
	bubble["left"] = seconds if text else 0.0
	if who and who.has_method("quiet_bubble") and text:
		who.quiet_bubble(true)
	_sign(bubble, who)
	var label: Label = bubble["label"]
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.custom_minimum_size.x = 0.0
	label.text = text
	if label.get_minimum_size().x > BUBBLE_WIDTH:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = BUBBLE_WIDTH
	bubble["box"].reset_size()

## The number, name and colour of the speaker, as on their order card.
func _sign(bubble: Dictionary, who: Node3D) -> void:
	var ticket: Dictionary = who.party.ticket if who and who.get("party") and who.party.slot >= 0 and who.party.leader() == who else {}
	var color := Color("#E3B23C")
	bubble["name"].visible = (who == null or not ticket.is_empty()) and not GameManager.show_running
	if who == null:
		bubble["name"].text = tr("talk.you")
	elif not ticket.is_empty():
		color = who.SLOT_COLORS[who.party.slot]
		bubble["name"].text = "%d  %s" % [who.party.slot + 1, tr(ticket["title"])]
	else:
		color = bubble["back"]
	bubble["band"].bg_color = color
	bubble["style"].border_color = color

func _let_go(bubble: Dictionary) -> void:
	if is_instance_valid(bubble["who"]) and bubble["who"].has_method("quiet_bubble"):
		bubble["who"].quiet_bubble(false)
	bubble["who"] = null

func _hush() -> void:
	for id: String in bubbles:
		_let_go(bubbles[id])
		bubbles[id]["left"] = 0.0

func _process(delta: float) -> void:
	var cooking: bool = GameManager.current_state == GameManager.GameState.GAMEPLAY_COOKING
	var choice: Dictionary = GameManager.choice
	var on_air: bool = GameManager.show_running
	panel.visible = cooking and not choice.is_empty() and not on_air
	if panel.visible:
		timer_bar.value = choice["left"] / choice["seconds"]
		panel.position = Vector2((size.x - panel.size.x) * 0.5, size.y - panel.size.y - 10.0)
	skip_label.visible = on_air and cooking
	skip_label.position = size - skip_label.size - Vector2(24, 18)
	for id: String in bubbles:
		var bubble: Dictionary = bubbles[id]
		if cooking and bubble["left"] > 0.0:
			bubble["left"] -= minf(delta, 0.1)
			if bubble["left"] <= 0.0:
				_let_go(bubble)
		bubble["box"].visible = cooking and bubble["left"] > 0.0 and _place(id, bubble)
	queue_redraw()

## The tails of the bubbles. Drawn before the bubbles themselves, so they seem to grow out of them.
func _draw() -> void:
	for id: String in bubbles:
		var bubble: Dictionary = bubbles[id]
		if not bubble["box"].visible or bubble["tip"] == Vector2.INF:
			continue
		var tip: Vector2 = bubble["tip"]
		var area: Rect2 = bubble["box"].get_rect()
		if area.grow(4.0).has_point(tip):
			continue
		# From the nearest point of the bubble, a little inside it
		var root := tip.clamp(area.position + Vector2(30, 26), area.end - Vector2(30, 26))
		var across := (tip - root).orthogonal().normalized()
		for layer: Array in [[19.0, bubble["style"].border_color, tip], [14.0, bubble["back"], tip.move_toward(root, 10.0)]]:
			draw_colored_polygon(PackedVector2Array([root + across * layer[0], layer[2], root - across * layer[0]]), layer[1])

## Next to the speaker's face, clear of the cards. The chef's own words come from below while we are him.
func _place(id: String, bubble: Dictionary) -> bool:
	var box: Control = bubble["box"]
	box.reset_size() # the label knows its height only after it has wrapped
	var on_air: bool = GameManager.show_running
	if id == "chef" and not on_air:
		box.position = Vector2((size.x - box.size.x) * 0.5, size.y - box.size.y - 46.0)
		bubble["tip"] = Vector2(size.x * 0.5, size.y - 6.0)
		return true
	var camera := get_viewport().get_camera_3d()
	if camera == null or id == "guest" and not is_instance_valid(bubble["who"]):
		return false
	var who: Node3D = get_tree().get_first_node_in_group("Player").chef_visual if id == "chef" else bubble["who"]
	var face: Vector3 = who.face() if who.has_method("face") else who.global_position + Vector3(0, 1.62, 0)
	if camera.is_position_behind(face): # the speaker is out of the picture
		box.position = Vector2((size.x - box.size.x) * 0.5, size.y - 40.0 - box.size.y)
		bubble["tip"] = Vector2.INF
		return true
	var at := camera.unproject_position(face)
	var head := at.distance_to(camera.unproject_position(face + camera.global_basis.y * 0.19)) # how big the head is on the screen
	var corner := Vector2(at.x - box.size.x * 0.5, at.y - head - 26.0 - box.size.y)
	if not on_air: # at their shoulder, on the side without order cards
		corner = Vector2(at.x + head * 1.9, maxf(CHEST, at.y + head * 0.6))
	elif corner.y < 62.0: # no room above: beside the head, where there is more space
		corner = Vector2(at.x + head + 24.0 if at.x < size.x * 0.5 else at.x - head - 24.0 - box.size.x, at.y - box.size.y * 0.6)
	box.position = Vector2(clampf(corner.x, 20.0, size.x - 20.0 - box.size.x), clampf(corner.y, 62.0, size.y - box.size.y - 20.0))
	var toward := (at.clamp(box.position, box.position + box.size) - at)
	bubble["tip"] = at + toward.limit_length(head * 0.75)
	return true
