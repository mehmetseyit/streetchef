extends Node
## Player preferences (not part of the save game): language, volumes, mouse, graphics level.

const PATH := "user://settings.cfg"
## Low is the baseline every computer must handle; richer levels are added here later.
const GRAPHICS_LEVELS := {
	"low": {"msaa": Viewport.MSAA_2X, "shadow_size": 2048, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM}
}

var values := {"language": "", "music": 80.0, "sfx": 90.0, "mouse": 100.0, "graphics": "low", "max_fps": 60}

func _ready() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for key: String in values:
			values[key] = file.get_value("settings", key, values[key])
	apply_all()

func change(key: String, value: Variant) -> void:
	values[key] = value
	apply_all()
	var file := ConfigFile.new()
	for k: String in values:
		file.set_value("settings", k, values[k])
	file.save(PATH)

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
