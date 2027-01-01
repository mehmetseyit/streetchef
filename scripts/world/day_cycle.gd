extends Node3D
## Sun, sky and lamps from 07:00 to 23:00.

const ModelLibrary = preload("res://scripts/world/model_library.gd")
const STEP_SECONDS := 0.5 ## the sky is refreshed in small steps: cheaper, and shadows do not crawl
const MENU_HOUR := 11.0

## hour, sun height, sun direction, sun colour, sun energy, sky top, horizon, ambient colour, ambient energy, darkness
const KEYS := [
	[7.0, 25.0, 58.0, "#FFC890", 0.75, "#7FB0E0", "#FFDDB8", "#FFE4CC", 0.58, 0.25],
	[8.5, 34.0, 46.0, "#FFE0B4", 0.95, "#6FAAE4", "#EBE4DC", "#FFEAD4", 0.64, 0.0],
	[12.0, 50.0, 22.0, "#FFF0D8", 1.05, "#6BA8E6", "#DBE6F0", "#FFEDD6", 0.66, 0.0],
	[16.0, 42.0, -6.0, "#FFE6C0", 1.0, "#6BA8E6", "#E4E4E4", "#FFEDD6", 0.65, 0.0],
	[18.3, 27.0, -34.0, "#FFB468", 0.95, "#6288C8", "#FFBC84", "#FFD8BC", 0.56, 0.15],
	[19.6, 24.0, -46.0, "#E8785C", 0.40, "#34457F", "#E08A70", "#D0B0C4", 0.54, 0.75],
	[20.6, 40.0, -40.0, "#A0B4F0", 0.34, "#14224E", "#3C4A80", "#A4B0E4", 0.56, 1.0],
	[23.0, 52.0, -20.0, "#A0B4F0", 0.36, "#0E1940", "#2E3A6A", "#9CA8E0", 0.54, 1.0]
]

var sun: DirectionalLight3D
var environment: Environment
var darkness: float = 0.0
var overcast: float = 0.0  ## 1 = grey, soft light under rain clouds; lamps and windows glow a little
var _sky: ProceduralSkyMaterial
var _lamps: Array[OmniLight3D] = []
var _windows: StandardMaterial3D
var _glow: ShaderMaterial
var _countdown: float = 0.0

func _ready() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 32.0
	sun.directional_shadow_split_1 = 0.25
	add_child(sun)
	environment = (load("res://scenes/default_env.tres") as Environment).duplicate(true)
	_sky = environment.sky.sky_material
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	_windows = ModelLibrary.material("Glass")
	_windows.emission_enabled = true
	_windows.emission = Color("#FFB958")
	_glow = ModelLibrary.material("Glow")
	apply(MENU_HOUR)

## strength and reach: street lamps light a wide pool, the counter light only the people in front of it
func add_lamp(pos: Vector3, strength: float = 5.0, reach: float = 8.0) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = pos
	lamp.light_color = Color("#FFC67A")
	lamp.light_specular = 0.1
	lamp.omni_range = reach
	lamp.set_meta("strength", strength)
	lamp.visible = false
	add_child(lamp)
	_lamps.append(lamp)

func _process(delta: float) -> void:
	_countdown -= delta
	if _countdown <= 0.0:
		_countdown = STEP_SECONDS
		apply(MENU_HOUR if GameManager.current_state == GameManager.GameState.MAIN_MENU else GameManager.clock_hours())

## Call after changing the weather.
func refresh() -> void:
	_countdown = 0.0
	_process(0.0)

## Greyer and a little darker, more so the heavier the clouds.
func _clouded(color: Color) -> Color:
	var grey := color.get_luminance() * 0.80
	return color.lerp(Color(grey * 0.95, grey, grey * 1.07), 0.85 * overcast)

func apply(hour: float) -> void:
	var i := 0
	while i < KEYS.size() - 2 and hour > KEYS[i + 1][0]:
		i += 1
	var a: Array = KEYS[i]
	var b: Array = KEYS[i + 1]
	var t := smoothstep(float(a[0]), float(b[0]), hour)
	var mixed := func(k: int) -> float: return lerpf(a[k], b[k], t)
	var tint := func(k: int) -> Color: return Color(String(a[k])).lerp(Color(String(b[k])), t)
	sun.rotation_degrees = Vector3(-mixed.call(1), mixed.call(2), 0.0)
	sun.light_color = _clouded(tint.call(3))
	sun.light_energy = mixed.call(4) * lerpf(1.0, 0.35, overcast)
	sun.shadow_opacity = lerpf(1.0, 0.55, overcast)
	_sky.sky_top_color = _clouded(tint.call(5))
	_sky.sky_horizon_color = _clouded(tint.call(6))
	_sky.ground_horizon_color = _sky.sky_horizon_color
	environment.ambient_light_color = tint.call(7).lerp(Color("#DCE4EE"), 0.8 * overcast)
	environment.ambient_light_energy = mixed.call(8) * lerpf(1.0, 0.86, overcast)
	environment.fog_enabled = overcast > 0.0
	environment.fog_density = 0.004 * overcast
	environment.fog_light_color = _sky.sky_horizon_color
	environment.fog_sky_affect = 0.0
	darkness = maxf(mixed.call(9), 0.40 * overcast)
	_windows.emission_energy_multiplier = darkness * 0.75
	_glow.set_shader_parameter("energy", lerpf(1.5, 2.6, darkness))
	for lamp in _lamps:
		lamp.visible = darkness > 0.05
		lamp.light_energy = darkness * float(lamp.get_meta("strength"))
