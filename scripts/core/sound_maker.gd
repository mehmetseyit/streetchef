extends RefCounted
## Little made-up sounds for the chef's moods, mixed once in the background when the game starts.
## They stand in until recorded voices arrive (stage 6 of ROADMAP.md).

const RATE := 11025

var sounds: Dictionary = {} ## name -> AudioStreamWAV
var _dice := RandomNumberGenerator.new() # the game's own dice stay untouched
var _low: float = 0.0       ## of the noise filter

func make_all() -> void:
	# seconds, and the sample at t seconds (way runs from 0 to 1)
	_make("bleep", 0.55, func(t: float, way: float) -> float: return signf(sin(t * 1000.0 * TAU)) * 0.16 * _edges(way, 0.03))
	_make("breath", 2.4, func(_t: float, way: float) -> float: return _noise(0.10 + 0.10 * absf(way - 0.5)) * 0.9 * pow(absf(sin(way * TAU)), 1.5))
	_make("whoosh", 0.45, func(_t: float, way: float) -> float: return _noise(0.08 + 0.35 * way) * 0.9 * sin(way * PI))
	_make("splat", 0.40, func(t: float, way: float) -> float: return (_noise(0.35 - 0.30 * way) * 1.3 + sin((150.0 - 90.0 * way) * t * TAU) * 0.5) * pow(1.0 - way, 2.2))
	_make("boing", 0.70, func(t: float, way: float) -> float: return (sin(t * TAU * (170.0 + 160.0 * way) + 5.0 * sin(t * TAU * 11.0)) * 0.55 + (_noise(0.5) if way < 0.06 else 0.0)) * pow(1.0 - way, 1.3))
	_make("thud", 0.35, func(t: float, way: float) -> float: return (sin(t * TAU * (95.0 - 50.0 * way)) * 0.9 + _noise(0.15) * 0.5) * pow(1.0 - way, 2.5))
	_make("clang", 0.90, func(t: float, way: float) -> float: return (sin(t * 1130.0 * TAU) + sin(t * 1790.0 * TAU) * 0.7 + sin(t * 2710.0 * TAU) * 0.5) * 0.22 * pow(1.0 - way, 3.0))
	_make("drum", 0.16, func(t: float, way: float) -> float: return (sin(t * TAU * (240.0 - 120.0 * way)) * 0.7 + _noise(0.5) * 0.3) * pow(1.0 - way, 2.0))
	_make("cheer", 2.6, func(t: float, way: float) -> float: # many hands, and a few voices
		var claps := _noise(0.6) * (1.0 if _dice.randf() < 0.02 + 0.03 * absf(sin(t * 9.0)) else 0.22)
		return (claps * 0.9 + sin(t * TAU * (620.0 + 180.0 * sin(t * 2.0)) + 2.0 * sin(t * 34.0)) * 0.05) * _edges(way, 0.18))
	_make("laugh", 1.5, func(t: float, way: float) -> float: # "ha ha ha" of three people
		var sum := 0.0
		for voice: Array in [[150.0, 5.6, 0.0], [235.0, 6.3, 0.3], [310.0, 5.1, 0.6]]:
			var beat := fmod(t * float(voice[1]) + float(voice[2]), 1.0)
			sum += (fmod(t * float(voice[0]) * (1.15 - 0.25 * way), 1.0) - 0.5) * pow(1.0 - beat, 2.0) * 0.35
		return _smooth(sum, 0.30) * _edges(way, 0.10))
	# A cheerful eight-note tune, hummed twice
	var tune := [261.6, 329.6, 392.0, 329.6, 440.0, 392.0, 329.6, 293.7]
	var phase := [0.0]
	_make("hum", 6.0, func(t: float, way: float) -> float:
		var note := fmod(t / 0.375, 8.0)
		var inside := fmod(note, 1.0)
		phase[0] += tune[int(note)] * (1.0 + 0.008 * sin(t * 33.0)) * 0.5 / RATE
		return (sin(phase[0] * TAU) + 0.35 * sin(phase[0] * 2.0 * TAU) + 0.15 * sin(phase[0] * 3.0 * TAU)) * 0.28 * minf(1.0, sin(inside * PI) * 2.5) * _edges(way, 0.02))

func _edges(way: float, width: float) -> float:
	return minf(1.0, minf(way, 1.0 - way) / width)

func _noise(openness: float) -> float:
	return _smooth(_dice.randf_range(-1.0, 1.0), openness)

func _smooth(value: float, openness: float) -> float:
	_low = lerpf(_low, value, openness)
	return _low

func _make(id: String, seconds: float, sample: Callable) -> void:
	_low = 0.0
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, int(clampf(sample.call(float(i) / RATE, float(i) / count), -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	sounds[id] = wav
