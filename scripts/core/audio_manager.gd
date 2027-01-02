extends Node

var sfx_player: AudioStreamPlayer
var ui_player: AudioStreamPlayer
var sizzle_player: AudioStreamPlayer
var bgm_player: AudioStreamPlayer
var dance_player: AudioStreamPlayer
const BGM_VOLUME := -14.0
const SAMPLE_RATE: int = 22050
const SoundMaker = preload("res://scripts/core/sound_maker.gd")

var maker: RefCounted = SoundMaker.new()
var _making: int = -1
var _voices: Dictionary = {} ## sound name -> AudioStreamPlayer

func _ready() -> void:
	_setup_audio_buses()
	_making = WorkerThreadPool.add_task(maker.make_all)
	
	sfx_player = AudioStreamPlayer.new()
	sfx_player.bus = &"SFX"
	sfx_player.volume_db = -5.0
	add_child(sfx_player)
	
	ui_player = AudioStreamPlayer.new()
	ui_player.bus = &"UI"
	ui_player.volume_db = -7.0
	add_child(ui_player)
	
	sizzle_player = AudioStreamPlayer.new()
	sizzle_player.bus = &"SFX"
	sizzle_player.volume_db = -13.0
	sizzle_player.stream = _create_sizzle_stream(1.4)
	add_child(sizzle_player)
	
	bgm_player = AudioStreamPlayer.new()
	bgm_player.bus = &"Music"
	bgm_player.volume_db = BGM_VOLUME
	bgm_player.stream = _create_lofi_rhodes_loop()
	add_child(bgm_player)
	bgm_player.play()

	dance_player = AudioStreamPlayer.new()
	dance_player.bus = &"Music"
	add_child(dance_player)

## Music for one of the chef's dances (assets/audio, made by art/scripts/dance_music.py), from a given second on.
func play_dance(id: String, from: float) -> void:
	dance_player.stream = load("res://assets/audio/%s.ogg" % id)
	dance_player.volume_db = -8.0
	dance_player.play(from)
	_fade(bgm_player, -60.0, 0.6)

func stop_dance(seconds: float = 0.5) -> void:
	if dance_player.playing:
		_fade(dance_player, -60.0, seconds).tween_callback(dance_player.stop)
		_fade(bgm_player, BGM_VOLUME, 2.0)

func _fade(player: AudioStreamPlayer, volume: float, seconds: float) -> Tween:
	var tween := create_tween()
	tween.tween_property(player, "volume_db", volume, seconds)
	return tween

func _exit_tree() -> void:
	_wait_for_maker()
	for p in [bgm_player, dance_player, sizzle_player, sfx_player, ui_player] + _voices.values():
		if p:
			p.stop()
			p.stream = null

func _wait_for_maker() -> void:
	if _making != -1:
		WorkerThreadPool.wait_for_task_completion(_making)
		_making = -1

## One of the sounds of sound_maker.gd. Different sounds never cut each other short.
func play(id: String, pitch: float = 1.0) -> void:
	_wait_for_maker()
	if not _voices.has(id):
		var player := AudioStreamPlayer.new()
		player.bus = &"SFX"
		player.volume_db = -7.0
		player.stream = maker.sounds[id]
		add_child(player)
		_voices[id] = player
	_voices[id].pitch_scale = pitch
	_voices[id].play()

func stop(id: String) -> void:
	if _voices.has(id):
		_voices[id].stop()

func _setup_audio_buses() -> void:
	for bus_name in ["Music", "SFX", "Ambience", "UI"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")

func set_bus_volume_percent(bus_name: String, percent: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx != -1:
		var clamped := clampf(percent / 100.0, 0.0001, 1.0)
		AudioServer.set_bus_volume_db(idx, linear_to_db(clamped))
		AudioServer.set_bus_mute(idx, percent <= 0.5)

func set_sizzle_active(active: bool, pitch: float = 1.0) -> void:
	sizzle_player.pitch_scale = clampf(pitch, 0.85, 1.40)
	if active and not sizzle_player.playing:
		sizzle_player.play()
	elif not active and sizzle_player.playing:
		sizzle_player.stop()

func play_ui_click() -> void:
	_play_tone_burst(ui_player, 620.0, 780.0, 0.045, 0.1)

func play_bun_open() -> void:
	_play_tone_burst(sfx_player, 320.0, 480.0, 0.09, 0.35)

func play_sauce_squirt() -> void:
	var rand_pitch := randf_range(0.95, 1.05)
	_play_tone_burst(sfx_player, 520.0 * rand_pitch, 260.0 * rand_pitch, 0.12, 0.4)

func play_golden_chime() -> void:
	_play_dual_chime(sfx_player, 880.0, 1318.5, 0.28)

func play_coin_register() -> void:
	_play_dual_chime(sfx_player, 1046.5, 1567.98, 0.35)

func _play_tone_burst(player: AudioStreamPlayer, start_freq: float, end_freq: float, duration: float, noise_mix: float) -> void:
	var samples := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var phase := 0.0
	for i in range(samples):
		var t := float(i) / float(samples)
		var env := sin(t * PI)
		var freq := lerpf(start_freq, end_freq, t)
		phase += freq / float(SAMPLE_RATE)
		var tone := sin(phase * TAU)
		var noise := randf_range(-1.0, 1.0)
		var val := ((tone * (1.0 - noise_mix)) + (noise * noise_mix)) * env * 0.45
		var pcm := int(clampf(val, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.data = data
	player.stream = wav
	player.play()

func _play_dual_chime(player: AudioStreamPlayer, freq1: float, freq2: float, duration: float) -> void:
	var samples := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(samples)
		var env := pow(1.0 - t, 1.8)
		var freq := freq1 if t < 0.35 else freq2
		var val := sin(float(i) * freq * TAU / float(SAMPLE_RATE)) * env * 0.4
		var pcm := int(clampf(val, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.data = data
	player.stream = wav
	player.play()

func _create_sizzle_stream(duration: float) -> AudioStreamWAV:
	var samples := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var prev := 0.0
	for i in range(samples):
		var white := randf_range(-1.0, 1.0)
		var filtered := (white - prev * 0.65) * 0.25
		prev = white
		var pcm := int(clampf(filtered, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = samples
	wav.data = data
	return wav

func _create_lofi_rhodes_loop() -> AudioStreamWAV:
	# 4-bar cozy lo-fi Rhodes progression (Fmaj7 -> Em7 -> Dm7 -> Cmaj7) at ~75 BPM
	var chord_duration := 2.0
	var chords := [
		[174.61, 220.00, 261.63, 329.63], # Fmaj7
		[164.81, 196.00, 246.94, 293.66], # Em7
		[146.83, 174.61, 220.00, 261.63], # Dm7
		[130.81, 164.81, 196.00, 246.94]  # Cmaj7
	]
	var total_duration := chord_duration * float(chords.size())
	var samples := int(SAMPLE_RATE * total_duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var samples_per_chord := int(SAMPLE_RATE * chord_duration)
	
	for i in range(samples):
		var chord_idx := mini(int(i / samples_per_chord), chords.size() - 1)
		var local_i := i % samples_per_chord
		var local_t := float(local_i) / float(samples_per_chord)
		var time_sec := float(i) / float(SAMPLE_RATE)
		
		# Soft attack and warm electric piano decay with gentle tremolo
		var attack := clampf(local_t * 25.0, 0.0, 1.0)
		var decay := exp(-local_t * 2.2)
		var tremolo := 0.88 + 0.12 * sin(time_sec * 4.5 * TAU)
		var env := attack * decay * tremolo
		
		var notes: Array = chords[chord_idx]
		var sum := 0.0
		for n_idx in range(notes.size()):
			var freq: float = notes[n_idx]
			var fundamental := sin(time_sec * freq * TAU)
			var overtone := sin(time_sec * freq * 2.0 * TAU) * 0.25 * exp(-local_t * 4.0)
			sum += (fundamental + overtone) * 0.22
		
		var val := sum * env * 0.45
		var pcm := int(clampf(val, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
		
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = samples
	wav.data = data
	return wav
