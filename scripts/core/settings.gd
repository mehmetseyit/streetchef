extends Node
## Player preferences (not part of the save game): language, volumes, mouse, graphics level, fullscreen.

signal fullscreen_changed(on: bool)

const PATH := "user://settings.cfg"
## Low is the baseline every computer must handle; richer levels are added here later.
const GRAPHICS_LEVELS := {
	"low": {"msaa": Viewport.MSAA_2X, "shadow_size": 2048, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM}
}

var values := {"language": "", "music": 80.0, "sfx": 90.0, "mouse": 100.0, "graphics": "low", "max_fps": 60, "fullscreen": false}

func _ready() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for key: String in values:
			values[key] = file.get_value("settings", key, values[key])
	apply_all()
	if values["fullscreen"]:
		_apply_fullscreen()
	get_window().size_changed.connect(_follow_window)

## F11 works everywhere, also in menus and during a show. Godot itself already handles Alt+Enter;
## here it is only kept from also pressing the focused button.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen", false, true):
		get_viewport().set_input_as_handled()
		change("fullscreen", not is_fullscreen())
	elif event.is_action("ui_toggle_fullscreen", true):
		get_viewport().set_input_as_handled()

func change(key: String, value: Variant) -> void:
	values[key] = value
	if key == "fullscreen":
		_apply_fullscreen()
	else:
		apply_all()
	_save()

func _save() -> void:
	var file := ConfigFile.new()
	for k: String in values:
		file.set_value("settings", k, values[k])
	file.save(PATH)

## The window itself is asked, because the desktop can also end or start fullscreen.
func is_fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]

## Borderless, and not exclusive: switching to other programs stays instant.
## Inside the editor's Game tab the editor owns the window, so there it cannot change.
func _apply_fullscreen() -> void:
	if not Engine.is_embedded_in_editor():
		get_window().mode = Window.MODE_FULLSCREEN if values["fullscreen"] else Window.MODE_WINDOWED
	fullscreen_changed.emit(values["fullscreen"])

## Alt+Enter and the desktop change the window without asking: remember that choice too.
func _follow_window() -> void:
	if Engine.is_embedded_in_editor() or get_window().mode == Window.MODE_MINIMIZED or is_fullscreen() == values["fullscreen"]:
		return
	values["fullscreen"] = is_fullscreen()
	_save()
	fullscreen_changed.emit(values["fullscreen"])

func apply_all() -> void:
	Loc.set_language(values["language"] if values["language"] else Loc.system_language())
	AudioManager.set_bus_volume_percent("Music", values["music"])
	AudioManager.set_bus_volume_percent("SFX", values["sfx"])
	GameManager.mouse_sensitivity_scale = float(values["mouse"]) / 100.0
	Engine.max_fps = int(values["max_fps"])
	var level: Dictionary = GRAPHICS_LEVELS.get(values["graphics"], GRAPHICS_LEVELS["low"])
	get_viewport().msaa_3d = level["msaa"]
	RenderingServer.directional_shadow_atlas_set_size(level["shadow_size"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(level["shadow_filter"])
