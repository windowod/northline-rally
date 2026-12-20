extends Node

const Car := preload("res://scripts/rally_car.gd")

signal playback_drained

const SAMPLE_RATE := 22050
const BEAT_HZ := 32.0
const DRAIN_TIMEOUT_USEC := 130_000
const LEFT_CUES := [
	preload("res://assets/codriver/en/left_1.ogg"), preload("res://assets/codriver/en/left_2.ogg"),
	preload("res://assets/codriver/en/left_3.ogg"), preload("res://assets/codriver/en/left_4.ogg"),
	preload("res://assets/codriver/en/left_5.ogg"), preload("res://assets/codriver/en/left_6.ogg"),
]
const RIGHT_CUES := [
	preload("res://assets/codriver/en/right_1.ogg"), preload("res://assets/codriver/en/right_2.ogg"),
	preload("res://assets/codriver/en/right_3.ogg"), preload("res://assets/codriver/en/right_4.ogg"),
	preload("res://assets/codriver/en/right_5.ogg"), preload("res://assets/codriver/en/right_6.ogg"),
]
const RU_LEFT_CUES := [
	preload("res://assets/codriver/ru/left_1.ogg"), preload("res://assets/codriver/ru/left_2.ogg"),
	preload("res://assets/codriver/ru/left_3.ogg"), preload("res://assets/codriver/ru/left_4.ogg"),
	preload("res://assets/codriver/ru/left_5.ogg"), preload("res://assets/codriver/ru/left_6.ogg"),
]
const RU_RIGHT_CUES := [
	preload("res://assets/codriver/ru/right_1.ogg"), preload("res://assets/codriver/ru/right_2.ogg"),
	preload("res://assets/codriver/ru/right_3.ogg"), preload("res://assets/codriver/ru/right_4.ogg"),
	preload("res://assets/codriver/ru/right_5.ogg"), preload("res://assets/codriver/ru/right_6.ogg"),
]
const HAZARD_CUES := {
	"jump": preload("res://assets/codriver/en/jump.ogg"),
	"pit": preload("res://assets/codriver/en/pit.ogg"),
	"water_pit": preload("res://assets/codriver/en/water_pit.ogg"),
	"downhill": preload("res://assets/codriver/en/downhill.ogg"),
	"uphill": preload("res://assets/codriver/en/uphill.ogg"),
	"puddle": preload("res://assets/codriver/en/puddle.ogg"),
	"keep_left": preload("res://assets/codriver/en/keep_left.ogg"),
	"keep_right": preload("res://assets/codriver/en/keep_right.ogg"),
}
const RU_HAZARD_CUES := {
	"jump": preload("res://assets/codriver/ru/jump.ogg"),
	"pit": preload("res://assets/codriver/ru/pit.ogg"),
	"water_pit": preload("res://assets/codriver/ru/water_pit.ogg"),
	"downhill": preload("res://assets/codriver/ru/downhill.ogg"),
	"uphill": preload("res://assets/codriver/ru/uphill.ogg"),
	"puddle": preload("res://assets/codriver/ru/puddle.ogg"),
	"keep_left": preload("res://assets/codriver/ru/keep_left.ogg"),
	"keep_right": preload("res://assets/codriver/ru/keep_right.ogg"),
}
const MENU_MUSIC := preload("res://assets/music/super_wreck_roadway.ogg")

var motor := AudioStreamPlayer.new()
var gravel := AudioStreamPlayer.new()
var signal_player := AudioStreamPlayer.new()
var codriver_player := AudioStreamPlayer.new()
var menu_player := AudioStreamPlayer.new()
var ui_player := AudioStreamPlayer.new()
var ready_sound: AudioStreamWAV
var go_sound: AudioStreamWAV
var checkpoint_sound: AudioStreamWAV
var low_time_sound: AudioStreamWAV
var expired_sound: AudioStreamWAV
var move_sound: AudioStreamWAV
var confirm_sound: AudioStreamWAV
var record_sound: AudioStreamWAV
var muted := false:
	set(value):
		muted = value
		if muted:
			stop_note()
			ui_player.stop()
		_sync_menu_music()
var codriver_language := "en":
	set(value):
		var language := "ru" if value == "ru" else "en"
		if codriver_language != language:
			stop_note()
			codriver_language = language
var _menu_active := false
var _exit_started := false
var _exit_drained := false


func _ready() -> void:
	for player in [motor, gravel, signal_player, codriver_player, menu_player, ui_player]:
		# Stop before Godot pauses the player during its exit-tree notification.
		player.tree_exiting.connect(player.stop)
		add_child(player)
	codriver_player.volume_db = -1.0
	menu_player.stream = MENU_MUSIC
	menu_player.volume_db = -6.0
	if DisplayServer.get_name() == "headless":
		return
	motor.stream = _make_motor()
	motor.volume_db = -80.0
	gravel.stream = _make_gravel()
	gravel.volume_db = -80.0
	signal_player.volume_db = -14.0
	ready_sound = _make_signal(526.0, 0.105)
	go_sound = _make_signal(788.0, 0.21)
	checkpoint_sound = _make_chime([660.0, 880.0, 1175.0], 0.10)
	low_time_sound = _make_chime([440.0, 330.0], 0.14)
	expired_sound = _make_chime([392.0, 262.0], 0.18)
	ui_player.volume_db = -16.0
	move_sound = _make_signal(490.0, 0.065)
	confirm_sound = _make_chime([587.0, 784.0], 0.075)
	record_sound = _make_chime([523.0, 659.0, 784.0, 1047.0], 0.115)
	_sync_menu_music()


func update_car(delta: float, speed: float, gear: int, load_amount: float, on_gravel: bool,
		running: bool, rpm_band := -1.0) -> void:
	if _exit_started or motor.stream == null:
		return
	if running and not motor.playing and not muted:
		motor.play()
		gravel.play()
	var speed_ratio := clampf(speed / 145.0, 0.0, 1.0)
	var band := rpm_band if rpm_band >= 0.0 else Car.engine_band(speed, gear)
	var blend := 1.0 - exp(-8.5 * delta)
	var target_pitch := 0.81 + 1.22 * band + 0.19 * load_amount
	motor.pitch_scale = lerpf(motor.pitch_scale, target_pitch, blend)
	var target_motor := -28.0 + 10.0 * load_amount + 5.0 * speed_ratio
	if codriver_player.playing:
		target_motor -= 3.0
	motor.volume_db = lerpf(motor.volume_db, target_motor if running and not muted else -80.0, blend)
	gravel.pitch_scale = lerpf(gravel.pitch_scale, 0.68 + 0.77 * speed_ratio, blend)
	var target_gravel := -44.0 + 21.0 * speed_ratio + (1.0 if on_gravel else 3.0)
	if codriver_player.playing:
		target_gravel -= 4.0
	gravel.volume_db = lerpf(gravel.volume_db,
		target_gravel if running and not muted and speed >= 5.0 else -80.0, blend)
	if muted and signal_player.playing:
		signal_player.stop()
	if (not running or muted) and motor.playing and motor.volume_db < -68.0:
		motor.stop()
		gravel.stop()


func count(start: bool) -> void:
	if _exit_started or muted or ready_sound == null:
		return
	signal_player.stream = go_sound if start else ready_sound
	signal_player.play()


func checkpoint() -> void:
	_play_signal(checkpoint_sound)


func low_time() -> void:
	_play_signal(low_time_sound)


func time_expired() -> void:
	_play_signal(expired_sound)


func _play_signal(clip: AudioStreamWAV) -> void:
	if _exit_started or muted or clip == null:
		return
	signal_player.stream = clip
	signal_player.play()


func play_ui_cue(kind: String) -> void:
	if _exit_started or muted:
		return
	var clip: AudioStreamWAV
	match kind:
		"move":
			clip = move_sound
		"confirm":
			clip = confirm_sound
		"record":
			clip = record_sound
	if clip == null:
		return
	ui_player.stream = clip
	ui_player.play()


func set_menu_active(active: bool) -> void:
	if active == _menu_active:
		return
	_menu_active = active
	_sync_menu_music()


func _sync_menu_music() -> void:
	if not is_node_ready() or DisplayServer.get_name() == "headless":
		return
	if _menu_active and not muted and not _exit_started:
		if not menu_player.playing:
			menu_player.play()
	else:
		menu_player.stop()


func speak_note(is_left: bool, level: int) -> bool:
	return _speak(_cue("turn", is_left, level))


func speak_hazard(kind: String) -> bool:
	return _speak(_cue(kind, false, 0))


func cue_duration(kind: String, is_left: bool, level: int) -> float:
	var clip := _cue(kind, is_left, level)
	return clip.get_length() if clip != null else 0.0


func _cue(kind: String, is_left: bool, level: int) -> AudioStream:
	if kind != "turn":
		var hazards := RU_HAZARD_CUES if codriver_language == "ru" else HAZARD_CUES
		return hazards.get(kind)
	if level < 1 or level > 6:
		return null
	var cues := LEFT_CUES if is_left else RIGHT_CUES
	if codriver_language == "ru":
		cues = RU_LEFT_CUES if is_left else RU_RIGHT_CUES
	return cues[level - 1]


func _speak(clip: AudioStream) -> bool:
	if _exit_started or muted or codriver_player.playing or clip == null:
		return false
	codriver_player.stream = clip
	if DisplayServer.get_name() != "headless":
		codriver_player.play()
	return true


func pause_note(paused: bool) -> void:
	codriver_player.stream_paused = paused


func stop_note() -> void:
	codriver_player.stop()
	codriver_player.stream_paused = false


func drain_before_exit() -> void:
	if _exit_drained:
		return
	if _exit_started:
		await playback_drained
		return
	_exit_started = true
	motor.stop()
	gravel.stop()
	signal_player.stop()
	ui_player.stop()
	menu_player.stop()
	stop_note()
	if DisplayServer.get_name() != "headless":
		var tree := get_tree()
		var stopped_at := Time.get_ticks_usec()
		while Time.get_ticks_usec() - stopped_at < DRAIN_TIMEOUT_USEC:
			await tree.process_frame
			var since_stop := float(Time.get_ticks_usec() - stopped_at) / 1_000_000.0
			if AudioServer.get_time_since_last_mix() < since_stop:
				break
		# The mixer finishes the fade, then the main loop releases the playback.
		await tree.process_frame
	_exit_drained = true
	playback_drained.emit()


func _make_motor() -> AudioStreamWAV:
	var sample_count := SAMPLE_RATE / 2.0
	var data := PackedByteArray()
	data.resize(int(sample_count) * 2)
	for i in int(sample_count):
		var time := float(i) / SAMPLE_RATE
		var phase := TAU * BEAT_HZ * time
		var firing := pow(0.5 + 0.5 * cos(phase), 5.0) - 0.246
		var hum := 0.18 * sin(phase * 0.5) + 0.22 * sin(phase)
		var buzz := 0.08 * sin(phase * 3.0) + 0.04 * sin(phase * 5.0)
		_write_sample(data, i, firing * 0.46 + hum + buzz)
	return _wave(data, true)


func _make_gravel() -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 2761
	var sample_count := SAMPLE_RATE
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var low := 0.0
	var grain := 0.0
	for i in sample_count:
		var time := float(i) / SAMPLE_RATE
		var source := random.randf_range(-1.0, 1.0)
		low = lerpf(low, source, 0.092)
		grain = lerpf(grain, absf(source) * random.randf(), 0.13)
		var modulation := 0.75 + 0.25 * sin(time * TAU * 14.0)
		var envelope := minf(1.0, minf(time * 110.0, (1.0 - time) * 110.0))
		_write_sample(data, i, (low * (1.0 + grain) * modulation + 0.12 * source) * envelope)
	return _wave(data, true)


func _make_signal(frequency: float, duration: float) -> AudioStreamWAV:
	var sample_count := floori(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in sample_count:
		var time := float(i) / SAMPLE_RATE
		var envelope := minf(1.0, minf(time / 0.006, (duration - time) / 0.04))
		var phase := TAU * frequency * time
		_write_sample(data, i, (sin(phase) * 0.58 + sin(phase * 2.0) * 0.09) * envelope)
	return _wave(data, false)


func _make_chime(frequencies: Array[float], duration: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	for frequency in frequencies:
		data.append_array(_make_signal(frequency, duration).data)
	return _wave(data, false)


func _write_sample(data: PackedByteArray, index: int, value: float) -> void:
	data.encode_s16(index * 2, roundi(clampf(value, -1.0, 1.0) * 32767.0))


func _wave(data: PackedByteArray, loop: bool) -> AudioStreamWAV:
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = SAMPLE_RATE
	audio.data = data
	if loop:
		audio.loop_mode = AudioStreamWAV.LOOP_FORWARD
		@warning_ignore("integer_division")
		audio.loop_end = data.size() / 2
	return audio
