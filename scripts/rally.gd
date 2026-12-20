extends Node3D

const Stage := preload("res://scripts/rally_stage.gd")
const Car := preload("res://scripts/rally_car.gd")
const HUD := preload("res://scripts/rally_hud.gd")
const Sound := preload("res://scripts/rally_sound.gd")
const Ghost := preload("res://scripts/rally_ghost.gd")
const ArcadeRecords := preload("res://scripts/rally_arcade_records.gd")
const TimeRecords := preload("res://scripts/rally_time_records.gd")
const Haptics := preload("res://scripts/rally_haptics.gd")
const SKY_PANORAMA := preload("res://assets/high-pass-sky.hdr")
const Phase := HUD.Phase

const SPAWN_DISTANCE := 4.0
const FINISH_OFFSET := 12.0
const GATE_FRACTIONS := [0.22, 0.45, 0.68, 0.86, 1.0]
const COUNTDOWN_SECONDS := 3.0
const COUNTDOWN_EPSILON := 0.0001
const RECOVERY_PENALTY := 3.0
const GATE_WINDOW := 7.0
const PACE_NOTE_LOOKAHEAD := 150.0
const PACE_VOICE_LEAD := 3.1
const PACE_HAZARD_LEAD := 3.8
const PACE_VOICE_MAX_LEAD := 4.8
const PACE_VOICE_PAUSE := 0.45
const PACE_VOICE_MIN_DISTANCE := 10.0
const PACE_VOICE_DISTANCE_RESERVE := 3.0
const STAGE_BUILD_BUDGET_USEC := 3500
const ARCADE_INITIAL_TIME := 60.0
const ARCADE_CHECKPOINT_BONUSES := [
	[10.0, 10.0, 10.0, 10.0],
	[30.0, 30.0, 30.0, 30.0],
	[40.0, 40.0, 40.0, 35.0],
	[40.0, 40.0, 40.0, 25.0],
	[35.0, 35.0, 35.0, 35.0],
]
const ARCADE_RECORDS_PATH := "user://arcade-records.cfg"
const RECORD_PATH := "user://high-pass.cfg"
const SETTINGS_PATH := "user://settings.cfg"
const BASE_RESOLUTIONS: Array[Vector2i] = [
	Vector2i(800, 450), Vector2i(960, 540), Vector2i(1280, 720),
	Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(2560, 1440), Vector2i(3840, 2160),
]
const DRIVE_AXES := {
	&"throttle": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	&"brake": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	&"steer_left": [JOY_AXIS_LEFT_X, -1.0],
	&"steer_right": [JOY_AXIS_LEFT_X, 1.0],
}
const JOY_BUTTONS := {
	&"handbrake": JOY_BUTTON_X,
	&"stage_pause": JOY_BUTTON_START,
	&"stage_restart": JOY_BUTTON_BACK,
	&"stage_recover": JOY_BUTTON_RIGHT_SHOULDER,
	&"stage_camera": JOY_BUTTON_Y,
	&"stage_mute": JOY_BUTTON_RIGHT_STICK,
	&"stage_headlights": JOY_BUTTON_LEFT_SHOULDER,
}
const INPUT_KEYS := {
	&"throttle": [KEY_W, KEY_UP],
	&"brake": [KEY_S, KEY_DOWN],
	&"steer_left": [KEY_A, KEY_LEFT],
	&"steer_right": [KEY_D, KEY_RIGHT],
	&"handbrake": [KEY_SPACE],
	&"stage_accept": [KEY_ENTER, KEY_KP_ENTER],
	&"stage_pause": [KEY_ESCAPE],
	&"stage_restart": [KEY_R],
	&"stage_recover": [KEY_BACKSPACE],
	&"stage_camera": [KEY_C],
	&"stage_mute": [KEY_M],
	&"stage_headlights": [KEY_H],
	&"stage_vehicle": [KEY_V],
	&"stage_settings": [KEY_F1],
}
const INPUT_COMMANDS := {
	&"stage_accept": &"primary",
	&"stage_pause": &"pause",
	&"stage_restart": &"restart",
	&"stage_recover": &"recover",
	&"stage_camera": &"camera",
	&"stage_mute": &"mute",
	&"stage_headlights": &"headlights",
	&"stage_vehicle": &"vehicle",
	&"stage_settings": &"settings",
}

class PaceNote:
	var distance: float
	var is_left: bool
	var level: int
	var kind: String

	func _init(at_distance: float, left_turn: bool, turn_level: int, note_kind := "turn") -> void:
		distance = at_distance
		is_left = left_turn
		level = turn_level
		kind = note_kind

var stage: Stage
var stage_index := 0
var _requested_stage_index := 0
var _stage_cache: Array[Stage] = []
var _stage_ready := PackedByteArray()
var _building_stage_index := -1
var _stage_worker := Thread.new()
var _start_when_ready := false
var _selected_vehicle := Car.Vehicle.DELTA
var _stage_summaries: Array[Dictionary] = []
var _record_config := ConfigFile.new()
var car: Car
var hud: HUD
var sound: Sound
var ghost: Ghost
var camera: Camera3D
var phase := Phase.MENU
var garage_vehicle := 0
var resume_phase := Phase.RACING
var settings_return_phase := Phase.MENU
var countdown := COUNTDOWN_SECONDS
var elapsed := 0.0
var penalty := 0.0
var best_time := 0.0
var new_record := false
var time_rank := -1
var previous_best := 0.0
var comparison_time := 0.0
var comparison_splits := PackedFloat32Array()
var run_splits := PackedFloat32Array()
var checkpoint_bonus := 0
var full_hud := true
var record_path := RECORD_PATH
var settings_path := SETTINGS_PATH
var player_name := ""
var arcade_records_path := ARCADE_RECORDS_PATH
var arcade_records: ArcadeRecords
var arcade_mode := false
var arcade_remaining := ARCADE_INITIAL_TIME
var arcade_distance := 0.0
var arcade_finished := false
var arcade_result: Dictionary = {}
var previous_arcade_result: Dictionary = {}
var arcade_rank := -1
var records_stage_index := 0
var records_arcade := false
var _arcade_name := ""
var _arcade_car := ""
var _arcade_date := ""
var _arcade_last_position := Vector3.ZERO
var _arcade_low_time := false
var interface_language := "en"
var codriver_language := "en"
var input_mode := "keyboard"
var vibration_enabled := true
var _haptics := Haptics.new()
var _window_focused := false
var screen_mode := "fullscreen"
var screen_resolution := Vector2i.ZERO
var screen_resolutions: Array[Vector2i] = []
var finish_distance := 0.0
var distance_along := 0.0
var lateral_distance := 0.0
var gates := PackedFloat32Array()
var next_gate := 0
var recovery_distance := SPAWN_DISTANCE
var alert := ""
var alert_seconds := 0.0
var go_seconds := 0.0
var off_route_seconds := 0.0
var bumper_camera := false
var frame_forward := Vector3.FORWARD
var frame_target := Vector3.ZERO
var pace_notes: Array[PaceNote] = []
var next_note := 0
var spoken_notes := PackedByteArray()
var _voice_ready_at := 0.0
var has_split_delta := false
var last_split_delta := 0.0
var ghost_progress := 0.0
var ghost_progress_visible := false
var dust: GPUParticles3D
var water_spray: Array[GPUParticles3D] = []
var quit_requested := false
var _hud_display := HUD.DisplayState.new()


func _ready() -> void:
	process_physics_priority = 10
	# Alternate record paths are used by isolated sessions and tests.
	if settings_path == SETTINGS_PATH and record_path != RECORD_PATH:
		settings_path = record_path + ".settings.cfg"
	if arcade_records_path == ARCADE_RECORDS_PATH and record_path != RECORD_PATH:
		arcade_records_path = record_path + ".arcade.cfg"
	arcade_records = ArcadeRecords.new(arcade_records_path)
	_prepare_resolutions()
	_load_settings()
	_register_input()
	_apply_display_settings()
	if DisplayServer.get_name() != "headless":
		get_window().min_size = Vector2i(800, 450)
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(_quit_game)
	_window_focused = DisplayServer.get_name() == "headless" or get_window().has_focus()
	get_window().focus_entered.connect(_on_focus_entered)
	get_window().focus_exited.connect(_on_focus_exited)
	Input.joy_connection_changed.connect(_haptics.handle_connection)
	_build_lighting()
	_initialize_stages()
	_build_stage()
	car = Car.new()
	car.vehicle = _selected_vehicle
	car.name = "RallyCar"
	add_child(car)
	car.drive_enabled = false
	camera = Camera3D.new()
	camera.name = "ChaseCamera"
	camera.current = true
	camera.far = 2700.0
	camera.near = 0.15
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	sound = Sound.new()
	add_child(sound)
	sound.codriver_language = codriver_language
	sound.set_menu_active(true)
	ghost = Ghost.new()
	add_child(ghost)
	_build_dust()
	_build_water_spray()
	_place_car(SPAWN_DISTANCE)
	_load_record()
	var canvas := CanvasLayer.new()
	add_child(canvas)
	hud = HUD.new()
	canvas.add_child(hud)
	hud.command.connect(_command)
	hud.player_name_changed.connect(_set_player_name)
	hud.ui_cue.connect(sound.play_ui_cue)
	hud.set_route(stage.points, stage.length)
	hud.set_vehicle(car.spec.display_name, car.spec.model_credit)
	_update_hud()


func _initialize_stages() -> void:
	_stage_ready.resize(Stage.STAGE_IDS.size())
	_requested_stage_index = stage_index
	for index in Stage.STAGE_IDS.size():
		var candidate := Stage.new()
		candidate.stage_index = index
		candidate.name = "HighPass" if index == 0 else Stage.STAGE_IDS[index]
		if index != stage_index:
			candidate.prepare_route()
		_stage_cache.append(candidate)


func _build_stage() -> void:
	if is_instance_valid(stage):
		remove_child(stage)
	stage = _stage_cache[stage_index]
	add_child(stage)
	_stage_ready[stage_index] = 1
	finish_distance = stage.length - FINISH_OFFSET
	gates = _gate_distances(stage.length)
	pace_notes.clear()
	_build_notes()


func _select_stage(index: int) -> void:
	if index < 0 or index >= _stage_cache.size() or phase != Phase.MENU or _requested_stage_index == index:
		return
	_start_when_ready = false
	_requested_stage_index = index
	_save_settings()
	if _stage_ready[index] != 0 and stage_index != index:
		_activate_stage(index)
	else:
		var candidate := _stage_cache[index]
		hud.set_route(candidate.points, candidate.length)
		_update_hud()


func _gate_distances(route_length: float) -> PackedFloat32Array:
	var distances := PackedFloat32Array()
	for fraction in GATE_FRACTIONS:
		distances.append((route_length - FINISH_OFFSET) * float(fraction))
	return distances


func _activate_stage(index: int) -> void:
	stage_index = index
	sound.stop_note()
	_build_stage()
	_reset_run_state()
	_place_car(SPAWN_DISTANCE)
	_load_record(false)
	ghost.begin_run(car)
	hud.set_route(stage.points, stage.length)
	_update_hud()


func _update_stage_cache() -> void:
	var in_menu := phase in [Phase.MENU, Phase.SETTINGS, Phase.RECORDS, Phase.GARAGE]
	if phase == Phase.MENU and _requested_stage_index != stage_index and _stage_ready[_requested_stage_index] != 0:
		_activate_stage(_requested_stage_index)
	if phase == Phase.MENU and _start_when_ready and _requested_stage_index == stage_index:
		_start_when_ready = false
		_start()
		return
	if _building_stage_index >= 0:
		if _stage_worker.is_alive():
			return
		if _stage_worker.is_started():
			_stage_worker.wait_to_finish()
		# Upload meshes and create scene nodes in small batches between menu frames.
		if not in_menu or not _stage_cache[_building_stage_index].finish_build(STAGE_BUILD_BUDGET_USEC):
			return
		_stage_ready[_building_stage_index] = 1
		_building_stage_index = -1
	if not in_menu:
		return
	var next := _requested_stage_index
	if _stage_ready[next] != 0:
		# Prewarm the neighboring choices first, then complete the remaining cache.
		for offset in [1, -1, 2, -2]:
			next = posmod(_requested_stage_index + offset, _stage_cache.size())
			if _stage_ready[next] == 0:
				break
	if _stage_ready[next] != 0:
		return
	_building_stage_index = next
	var candidate := _stage_cache[next]
	var scenery := candidate.prepare_build()
	var status := _stage_worker.start(candidate.build_geometry.bind(scenery))
	if status != OK:
		push_warning("Could not start stage preparation: " + error_string(status))
		candidate.build_geometry(scenery)


func _exit_tree() -> void:
	_haptics.stop()
	if Input.joy_connection_changed.is_connected(_haptics.handle_connection):
		Input.joy_connection_changed.disconnect(_haptics.handle_connection)
	if _stage_worker.is_started():
		_stage_worker.wait_to_finish()
	for candidate in _stage_cache:
		if is_instance_valid(candidate) and candidate.get_parent() == null:
			candidate.free()
	_stage_cache.clear()


func _register_input() -> void:
	for action: StringName in INPUT_KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		Input.action_release(action)
		InputMap.action_erase_events(action)
		var driving_action := DRIVE_AXES.has(action) or action == &"handbrake"
		if not driving_action or input_mode == "keyboard":
			for key: int in INPUT_KEYS[action]:
				var key_event := InputEventKey.new()
				key_event.physical_keycode = key
				InputMap.action_add_event(action, key_event)
		if not driving_action or input_mode == "gamepad":
			if DRIVE_AXES.has(action):
				var axis_event := InputEventJoypadMotion.new()
				axis_event.device = -1
				axis_event.axis = DRIVE_AXES[action][0]
				axis_event.axis_value = DRIVE_AXES[action][1]
				InputMap.action_set_deadzone(action, 0.18 if action in [&"steer_left", &"steer_right"] else 0.06)
				InputMap.action_add_event(action, axis_event)
			elif JOY_BUTTONS.has(action):
				var button_event := InputEventJoypadButton.new()
				button_event.device = -1
				button_event.button_index = JOY_BUTTONS[action]
				InputMap.action_add_event(action, button_event)


func _input(event: InputEvent) -> void:
	_haptics.handle_input(event)
	if phase == Phase.GARAGE:
		if hud.handle_garage_input(event):
			get_viewport().set_input_as_handled()
		return
	if phase == Phase.SETTINGS:
		if hud.is_editing_player_name():
			if hud.handle_settings_input(event):
				get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"stage_mute"):
			_command(&"mute")
			get_viewport().set_input_as_handled()
		elif hud.handle_settings_input(event):
			get_viewport().set_input_as_handled()
		return
	if phase in [Phase.MENU, Phase.PAUSED, Phase.FINISHED, Phase.RECORDS] and hud.handle_menu_input(event):
		get_viewport().set_input_as_handled()
		return
	if input_mode != "gamepad" and phase in [Phase.RACING, Phase.COUNTDOWN] and event is InputEventJoypadButton:
		return
	for action: StringName in INPUT_COMMANDS:
		if not event.is_action_pressed(action):
			continue
		_command(INPUT_COMMANDS[action])
		get_viewport().set_input_as_handled()
		return


func _command(command: StringName) -> void:
	if quit_requested:
		return
	if phase == Phase.GARAGE:
		_garage_command(command)
		return
	var action := String(command)
	if action.begins_with("stage_") and action.trim_prefix("stage_").is_valid_int():
		var index := action.trim_prefix("stage_").to_int()
		if index >= 0 and index < _stage_cache.size():
			if phase == Phase.RECORDS:
				records_stage_index = index
				_update_hud()
			else:
				_select_stage(index)
		return
	match command:
		&"settings":
			if phase in [Phase.MENU, Phase.PAUSED]:
				settings_return_phase = phase
				phase = Phase.SETTINGS
				_update_hud()
		&"records":
			if phase == Phase.MENU:
				records_stage_index = _requested_stage_index
				records_arcade = arcade_mode
				_refresh_arcade_summaries()
				phase = Phase.RECORDS
				_update_hud()
		&"records_time", &"records_arcade":
			if phase == Phase.RECORDS:
				records_arcade = command == &"records_arcade"
				_update_hud()
		&"records_start":
			if phase == Phase.RECORDS:
				arcade_mode = records_arcade
				_start_selected_stage(records_stage_index)
		&"next_stage":
			if phase == Phase.FINISHED and stage_index + 1 < _stage_cache.size():
				_start_selected_stage(stage_index + 1)
		&"back":
			if phase == Phase.SETTINGS and settings_return_phase == Phase.PAUSED:
				phase = Phase.PAUSED
				_update_hud()
			elif phase in [Phase.SETTINGS, Phase.RECORDS]:
				_go_to_menu()
		&"arcade":
			if phase == Phase.MENU and _requested_stage_index == stage_index:
				arcade_mode = true
				_save_settings()
				_start()
		&"mode_time", &"mode_arcade":
			if phase == Phase.MENU:
				arcade_mode = command == &"mode_arcade"
				_save_settings()
				_update_hud()
		&"interface_en", &"interface_ru", &"codriver_en", &"codriver_ru":
			if phase == Phase.SETTINGS:
				_change_language(command)
		&"stage_prev", &"stage_next":
			var step := 1 if command == &"stage_next" else -1
			if phase == Phase.RECORDS:
				records_stage_index = posmod(records_stage_index + step, Stage.STAGE_IDS.size())
				_update_hud()
			else:
				_select_stage(posmod(_requested_stage_index + step, Stage.STAGE_IDS.size()))
		&"screen_fullscreen", &"screen_windowed", &"resolution_prev", &"resolution_next":
			if phase == Phase.SETTINGS:
				_change_display_settings(command)
		&"input_keyboard", &"input_gamepad":
			if phase == Phase.SETTINGS:
				input_mode = "gamepad" if command == &"input_gamepad" else "keyboard"
				_haptics.stop()
				_register_input()
				_update_hud()
				_save_settings()
		&"vibration":
			if phase == Phase.SETTINGS and input_mode == "gamepad":
				vibration_enabled = not vibration_enabled
				_haptics.stop()
				_update_hud()
				_save_settings()
		&"hud_full", &"hud_minimal":
			if phase == Phase.SETTINGS:
				full_hud = command == &"hud_full"
				_update_hud()
				_save_settings()
		&"primary":
			match phase:
				Phase.MENU:
					if _requested_stage_index == stage_index:
						_start()
				Phase.RECORDS:
					arcade_mode = records_arcade
					_start_selected_stage(records_stage_index)
				Phase.FINISHED:
					_start()
				Phase.PAUSED:
					_resume()
		&"pause":
			match phase:
				Phase.RACING, Phase.COUNTDOWN:
					_pause()
				Phase.PAUSED:
					_resume()
				Phase.FINISHED, Phase.RECORDS:
					_go_to_menu()
		&"restart":
			if phase not in [Phase.MENU, Phase.SETTINGS, Phase.RECORDS]:
				_start()
		&"recover":
			if phase == Phase.RACING:
				_recover()
		&"menu":
			_go_to_menu()
		&"camera":
			bumper_camera = not bumper_camera
		&"mute":
			sound.muted = not sound.muted
		&"headlights":
			car.headlights_on = not car.headlights_on
		&"vehicle":
			if phase == Phase.MENU:
				phase = Phase.GARAGE
				garage_vehicle = car.vehicle
				hud.set_garage_selection(garage_vehicle, car.vehicle)
				_update_hud()
		&"quit":
			_quit_game()


func _garage_command(action: StringName) -> void:
	match action:
		&"garage_confirm", &"primary":
			car.select_vehicle(garage_vehicle)
			_selected_vehicle = car.vehicle
			_save_settings()
			_place_car(SPAWN_DISTANCE)
			hud.set_vehicle(car.spec.display_name, car.spec.model_credit)
			phase = Phase.MENU
			_update_hud()
		&"back", &"pause", &"vehicle", &"menu":
			phase = Phase.MENU
			_update_hud()
		&"garage_next", &"garage_prev":
			var step := 1 if action == &"garage_next" else -1
			var entries := Car.Catalog.SPECS
			for index in entries.size():
				if entries[index].id == garage_vehicle:
					garage_vehicle = entries[posmod(index + step, entries.size())].id
					hud.set_garage_selection(garage_vehicle, car.vehicle)
					break
		&"mute":
			sound.muted = not sound.muted
		_:
			if String(action).begins_with("garage_car_"):
				var id := String(action).trim_prefix("garage_car_").to_int()
				if Car.Catalog.has_vehicle(id):
					garage_vehicle = id
					hud.set_garage_selection(garage_vehicle, car.vehicle)


func _quit_game(exit_status := 0) -> void:
	if quit_requested:
		return
	quit_requested = true
	set_process_input(false)
	set_process(false)
	set_physics_process(false)
	car.drive_enabled = false
	_haptics.stop()
	await sound.drain_before_exit()
	get_tree().quit(exit_status)


func _start() -> void:
	_start_when_ready = false
	phase = Phase.COUNTDOWN
	sound.set_menu_active(false)
	_reset_run_state()
	previous_best = 0.0 if arcade_mode else best_time
	var summary := _stage_summaries[stage_index]
	if arcade_mode:
		var rows := arcade_records.results(Stage.STAGE_IDS[stage_index])
		if not rows.is_empty():
			previous_arcade_result = rows[0].duplicate()
			comparison_splits = _valid_arcade_splits(previous_arcade_result)
			if comparison_splits.size() == gates.size() and previous_arcade_result.get("finished", false):
				comparison_time = float(previous_arcade_result.get("total_time", 0.0))
	else:
		comparison_time = ghost.best_replay_time()
		comparison_splits = ghost.best_splits.duplicate()
		# A valid result table can still provide splits if a ghost is unavailable.
		for row in summary.time_attack_rows:
			if not row.splits.is_empty() and (comparison_time <= 0.0 or row.time < comparison_time):
				comparison_time = row.time
				comparison_splits = row.splits.duplicate()
	car.process_mode = Node.PROCESS_MODE_INHERIT
	car.drive_enabled = false
	dust.speed_scale = 1.0
	for spray in water_spray:
		spray.speed_scale = 1.0
	_place_car(SPAWN_DISTANCE)
	if arcade_mode:
		_arcade_name = effective_player_name()
		_arcade_car = car.spec.display_name
		_arcade_date = Time.get_date_string_from_system()
		ghost.hide()
	else:
		ghost.begin_run(car)
	sound.stop_note()
	sound.count(false)
	_update_hud()


func _start_selected_stage(index: int) -> void:
	_go_to_menu()
	_select_stage(index)
	_save_settings()
	if _requested_stage_index == stage_index:
		_start()
	else:
		_start_when_ready = true


func _reset_run_state() -> void:
	countdown = COUNTDOWN_SECONDS
	elapsed = 0.0
	penalty = 0.0
	new_record = false
	time_rank = -1
	previous_best = 0.0
	comparison_time = 0.0
	comparison_splits.clear()
	run_splits.clear()
	checkpoint_bonus = 0
	arcade_remaining = ARCADE_INITIAL_TIME
	arcade_distance = 0.0
	arcade_finished = false
	arcade_result = {}
	previous_arcade_result = {}
	arcade_rank = -1
	_arcade_low_time = false
	distance_along = SPAWN_DISTANCE
	lateral_distance = 0.0
	recovery_distance = SPAWN_DISTANCE
	off_route_seconds = 0.0
	next_gate = 0
	next_note = 0
	_voice_ready_at = 0.0
	spoken_notes.resize(pace_notes.size())
	spoken_notes.fill(0)
	has_split_delta = false
	last_split_delta = 0.0
	ghost_progress = 0.0
	ghost_progress_visible = false
	alert = ""
	alert_seconds = 0.0
	go_seconds = 0.0


func _pause() -> void:
	resume_phase = phase
	phase = Phase.PAUSED
	_haptics.stop()
	car.process_mode = Node.PROCESS_MODE_DISABLED
	dust.speed_scale = 0.0
	for spray in water_spray:
		spray.speed_scale = 0.0
	sound.pause_note(true)


func _resume() -> void:
	phase = resume_phase
	car.reset_physics_interpolation()
	car.process_mode = Node.PROCESS_MODE_INHERIT
	dust.speed_scale = 1.0
	for spray in water_spray:
		spray.speed_scale = 1.0
	sound.pause_note(false)


func _go_to_menu() -> void:
	phase = Phase.MENU
	settings_return_phase = Phase.MENU
	_start_when_ready = false
	sound.set_menu_active(true)
	car.process_mode = Node.PROCESS_MODE_INHERIT
	car.drive_enabled = false
	dust.speed_scale = 1.0
	for spray in water_spray:
		spray.speed_scale = 1.0
	ghost.hide()
	ghost_progress_visible = false
	sound.stop_note()
	_place_car(SPAWN_DISTANCE)
	var selected := _stage_cache[_requested_stage_index]
	hud.set_route(selected.points, selected.length)
	_update_hud()


func _place_car(distance: float) -> void:
	_haptics.stop()
	var forward := stage.tangent_at(distance)
	car.on_gravel = true
	car.surface_query = stage.surface_at
	car.reset_at(stage.sample_at(distance), forward)
	if arcade_mode or stage_index != 0:
		distance_along = distance
	_arcade_last_position = car.global_position
	car.in_water = stage.is_wet_at(car.global_position)
	frame_forward = Vector3(forward.x, 0.0, forward.z).normalized()
	_update_camera(1.0, true)
	dust.emitting = false
	for spray in water_spray:
		spray.restart()
		spray.emitting = false


func _recover() -> void:
	if not arcade_mode:
		ghost.capture(car, elapsed + penalty)
	penalty += RECOVERY_PENALTY
	if arcade_mode:
		arcade_remaining = maxf(0.0, arcade_remaining - RECOVERY_PENALTY)
		if arcade_remaining <= COUNTDOWN_EPSILON:
			_finish_arcade(false)
			return
	recovery_distance = stage.safe_recovery_distance(recovery_distance)
	_place_car(recovery_distance)
	if not arcade_mode:
		ghost.capture(car, elapsed + penalty, true)
		ghost.advance(elapsed + penalty, true)
	distance_along = recovery_distance
	lateral_distance = 0.0
	off_route_seconds = 0.0
	next_note = 0
	_voice_ready_at = elapsed
	sound.stop_note()
	# Approaching a bend again from outside its call zone warrants another cue.
	for index in pace_notes.size():
		if pace_notes[index].distance - distance_along > PACE_VOICE_MIN_DISTANCE:
			spoken_notes[index] = 0
	var notice := _localized("RECOVERED TO ROAD  −3 S", "ВОЗВРАТ НА ТРАССУ  −3 С") if arcade_mode \
		else _localized("RECOVERED TO ROAD  +3 S", "ВОЗВРАТ НА ТРАССУ  +3 С")
	_notify(notice, 2.5)


func _physics_process(delta: float) -> void:
	match phase:
		Phase.COUNTDOWN:
			_tick_countdown(delta)
		Phase.RACING:
			elapsed += delta
			if not arcade_mode:
				ghost.capture(car, elapsed + penalty)
			go_seconds = maxf(0.0, go_seconds - delta)
			alert_seconds = maxf(0.0, alert_seconds - delta)
			if arcade_mode:
				arcade_remaining = maxf(0.0, arcade_remaining - delta)
				if arcade_remaining <= COUNTDOWN_EPSILON:
					_finish_arcade(false)
			if phase == Phase.RACING:
				_update_stage(delta)
			if phase == Phase.RACING:
				if not arcade_mode:
					ghost.advance(elapsed + penalty)
					ghost_progress_visible = ghost.visible
					if ghost_progress_visible:
						ghost_progress = stage.project(ghost.replay_position()).x / finish_distance
				else:
					_update_arcade_warning()
				_update_codriver()
	if _haptics_allowed():
		match phase:
			Phase.RACING:
				_haptics.update(delta, car)
			Phase.FINISHED:
				_haptics.update(delta)
	else:
		_haptics.stop()


func _haptics_allowed() -> bool:
	return vibration_enabled and input_mode == "gamepad" and _window_focused


func _on_focus_entered() -> void:
	_window_focused = true


func _on_focus_exited() -> void:
	_window_focused = false
	_haptics.stop()


func _tick_countdown(delta: float) -> void:
	var previous_count := ceili(countdown - COUNTDOWN_EPSILON)
	countdown = maxf(0.0, countdown - delta)
	if countdown <= COUNTDOWN_EPSILON:
		phase = Phase.RACING
		car.drive_enabled = true
		if not arcade_mode:
			ghost.capture(car, 0.0)
			ghost.advance(0.0, true)
		go_seconds = 0.85
		sound.count(true)
		if _haptics_allowed():
			_haptics.play_cue(Haptics.Cue.GO)
	elif ceili(countdown - COUNTDOWN_EPSILON) < previous_count:
		sound.count(false)


func _update_stage(delta: float) -> void:
	var projection := stage.project(car.global_position)
	var previous_distance := distance_along
	# Adjacent mountain terraces may be close in world space but hundreds of
	# metres apart along the timed route. Crossing to one cannot advance a run.
	var invalid_projection := stage_index != 0 and absf(projection.x - distance_along) > 35.0
	if arcade_mode:
		var movement := car.global_position.distance_to(_arcade_last_position)
		var movement_limit := 2.0 + car.velocity.length() * delta * 1.7
		invalid_projection = invalid_projection or movement > movement_limit \
			or absf(projection.x - distance_along) > maxf(4.0, movement * 2.5 + 1.0)
		if not invalid_projection:
			_arcade_last_position = car.global_position
	if invalid_projection:
		lateral_distance = 39.0
		car.on_gravel = false
		car.in_water = false
		off_route_seconds += delta
		if off_route_seconds > 2.0:
			_recover()
		return
	distance_along = projection.x
	lateral_distance = projection.y
	if lateral_distance > 38.0 or car.global_position.y < -65.0:
		off_route_seconds += delta
		if off_route_seconds > 2.0:
			_recover()
			return
	else:
		off_route_seconds = 0.0

	var gate_distance := gates[next_gate]
	var in_corridor := lateral_distance <= stage.road_half_width + 2.1
	if in_corridor and distance_along < gate_distance:
		recovery_distance = maxf(SPAWN_DISTANCE, distance_along - 7.0)
	var in_gate_window := distance_along >= gate_distance and distance_along <= gate_distance + GATE_WINDOW
	if arcade_mode:
		if in_corridor and distance_along < gate_distance:
			arcade_distance = maxf(arcade_distance, distance_along - SPAWN_DISTANCE)
		# A gate only counts on a continuous forward crossing inside the road corridor.
		if in_corridor and in_gate_window and previous_distance < gate_distance:
			_arcade_checkpoint()
		return
	if not in_corridor or not in_gate_window:
		return
	var result := elapsed + penalty
	ghost.checkpoint(result)
	_record_split(result)
	next_gate += 1
	if next_gate == gates.size():
		_finish()
	else:
		if _haptics_allowed():
			_haptics.play_cue(Haptics.Cue.CHECKPOINT)
		var split := "%d/%d" % [next_gate, gates.size() - 1]
		_notify(_localized("CHECKPOINT  %s   %s", "ОТСЕЧКА  %s   %s")
			% [split, HUD.format_time(elapsed + penalty)], 1.9)


func arcade_checkpoint_bonus(index := -1, checkpoint_index := 0) -> float:
	return ARCADE_CHECKPOINT_BONUSES[stage_index if index < 0 else index][checkpoint_index]


func _arcade_checkpoint() -> void:
	arcade_distance = maxf(arcade_distance, minf(distance_along, finish_distance) - SPAWN_DISTANCE)
	_record_split(elapsed + penalty)
	next_gate += 1
	if next_gate == gates.size():
		checkpoint_bonus = 0
		arcade_distance = finish_distance - SPAWN_DISTANCE
		_finish_arcade(true)
		return
	var bonus := arcade_checkpoint_bonus(stage_index, next_gate - 1)
	checkpoint_bonus = roundi(bonus)
	arcade_remaining += bonus
	if _haptics_allowed():
		_haptics.play_cue(Haptics.Cue.CHECKPOINT)
	sound.checkpoint()
	_notify(_localized("CHECKPOINT  %d/%d   +%d S", "ОТСЕЧКА  %d/%d   +%d С")
		% [next_gate, gates.size() - 1, roundi(bonus)], 2.2)


func _record_split(result: float) -> void:
	run_splits.append(result)
	has_split_delta = next_gate < comparison_splits.size()
	if has_split_delta:
		last_split_delta = result - comparison_splits[next_gate]


func _valid_arcade_splits(row: Dictionary) -> PackedFloat32Array:
	var splits: Variant = row.get("splits")
	var completed: Variant = row.get("finished", false)
	var total: Variant = row.get("total_time", 0.0)
	if not completed is bool or not (total is float or total is int) or not is_finite(float(total)) or float(total) <= 0.0:
		return PackedFloat32Array()
	var expected_count: int = row.checkpoints + (1 if completed else 0)
	if not splits is PackedFloat32Array or splits.size() != expected_count:
		return PackedFloat32Array()
	var previous := 0.0
	for split in splits:
		if not is_finite(split) or split <= previous or split > float(total) + 0.01:
			return PackedFloat32Array()
		previous = split
	if completed and absf(previous - float(total)) > 0.01:
		return PackedFloat32Array()
	return splits.duplicate()


func _update_arcade_warning() -> void:
	var low := arcade_remaining <= 10.0
	if low and not _arcade_low_time:
		sound.low_time()
	_arcade_low_time = low


func _finish_arcade(completed: bool) -> void:
	if phase != Phase.RACING:
		return
	phase = Phase.FINISHED
	arcade_finished = completed
	if not completed:
		arcade_remaining = 0.0
	car.drive_enabled = false
	_haptics.stop()
	ghost.hide()
	sound.stop_note()
	sound.set_menu_active(true)
	arcade_result = {
		"name": _arcade_name,
		"car": _arcade_car,
		"date": _arcade_date,
		"distance": floori(arcade_distance),
		"checkpoints": mini(next_gate, gates.size() - 1),
		"remaining_ms": roundi(arcade_remaining * 1000.0),
		"total_time": elapsed + penalty,
		"penalty": penalty,
		"splits": run_splits.duplicate(),
		"finished": completed,
	}
	arcade_rank = arcade_records.submit(Stage.STAGE_IDS[stage_index], arcade_result)
	new_record = arcade_rank == 0
	_refresh_arcade_summaries()
	if _haptics_allowed():
		_haptics.play_cue(Haptics.Cue.FINISH)
	if completed:
		sound.count(true)
	else:
		sound.time_expired()
	if new_record:
		sound.play_ui_cue("record")
	_update_hud()


func _finish() -> void:
	phase = Phase.FINISHED
	car.drive_enabled = false
	_haptics.stop()
	ghost.hide()
	sound.stop_note()
	sound.set_menu_active(true)
	var result := elapsed + penalty
	new_record = best_time <= 0.0 or result < best_time
	if _haptics_allowed():
		_haptics.play_cue(Haptics.Cue.PERSONAL_BEST if new_record else Haptics.Cue.FINISH)
	var new_replay := not ghost.has_replay() or result + 0.0005 < ghost.best_replay_time()
	if new_record:
		best_time = result
	if new_replay:
		ghost.set_best(result)
	var summary := _stage_summaries[stage_index]
	var rows: Array[Dictionary] = summary.time_attack_rows
	time_rank = TimeRecords.submit(rows, {
		"name": effective_player_name(), "car": car.spec.display_name,
		"date": Time.get_date_string_from_system(), "time": result,
		"penalty": penalty, "splits": run_splits.duplicate(),
	})
	summary.best_time = best_time
	summary.ghost_time = ghost.best_replay_time()
	summary.ghost_splits = ghost.best_splits.duplicate()
	if new_record or new_replay or time_rank >= 0:
		var record := ConfigFile.new()
		record.load(record_path)
		var section: String = Stage.RECORD_SECTIONS[stage_index]
		record.set_value(section, "best_seconds", best_time)
		record.set_value(section, "time_results", rows.duplicate(true))
		ghost.write_replay(record, section)
		var temporary_path := "%s.%d.tmp" % [record_path, OS.get_process_id()]
		var status := record.save(temporary_path)
		if status == OK:
			status = DirAccess.rename_absolute(temporary_path, record_path)
		if status == OK:
			_record_config = record
		if status != OK:
			if FileAccess.file_exists(temporary_path):
				DirAccess.remove_absolute(temporary_path)
			push_warning("Could not save the stage record: " + error_string(status))
	sound.count(true)
	if new_record:
		sound.play_ui_cue("record")
	_update_hud()


func _load_record(reload := true) -> void:
	if reload:
		_record_config = ConfigFile.new()
		_record_config.load(record_path)
	var section: String = Stage.RECORD_SECTIONS[stage_index]
	best_time = TimeRecords.best_time(_record_config, section)
	ghost.load_replay(_record_config, best_time, gates.size(), section)
	if ghost.has_replay() and (best_time <= 0.0 or ghost.best_replay_time() < best_time):
		best_time = ghost.best_replay_time()
	if reload or _stage_summaries.is_empty():
		_refresh_stage_summaries()
	else:
		_refresh_stage_summary(stage_index)
		_refresh_arcade_summaries()


func _refresh_stage_summaries() -> void:
	_stage_summaries.resize(_stage_cache.size())
	for index in _stage_cache.size():
		_refresh_stage_summary(index)
	_refresh_arcade_summaries()


func _refresh_stage_summary(index: int) -> void:
	var candidate := _stage_cache[index]
	var section: String = Stage.RECORD_SECTIONS[index]
	var seconds := TimeRecords.best_time(_record_config, section)
	var replay: Dictionary = {}
	if index == stage_index:
		if ghost.has_replay():
			replay = {"seconds": ghost.best_replay_time(), "vehicle": ghost.best_vehicle, "splits": ghost.best_splits}
	else:
		replay = Ghost.validated_replay(_record_config, seconds, GATE_FRACTIONS.size(), section)
	var replay_time: float = replay.get("seconds", 0.0)
	var replay_splits: PackedFloat32Array = replay.get("splits", PackedFloat32Array())
	var best := seconds
	if replay_time > 0.0 and (best <= 0.0 or replay_time < best):
		best = replay_time
	_stage_summaries[index] = {
		"points": candidate.points, "length": candidate.length,
		"timed_length": candidate.length - FINISH_OFFSET - SPAWN_DISTANCE,
		"checkpoint_distances": _gate_distances(candidate.length),
		"best_time": best, "ghost_time": replay_time,
		"ghost_splits": replay_splits.duplicate(),
		"time_attack_rows": TimeRecords.results(_record_config, section, seconds, replay, GATE_FRACTIONS.size()),
		"arcade_distance": -1,
	}


func _refresh_arcade_summaries() -> void:
	for index in _stage_summaries.size():
		var rows := arcade_records.results(Stage.STAGE_IDS[index])
		_stage_summaries[index].arcade_distance = -1 if rows.is_empty() else rows[0].distance


func _prepare_resolutions() -> void:
	var native_size := Vector2i(1280, 720)
	if DisplayServer.get_name() != "headless":
		var detected := DisplayServer.screen_get_size(get_window().current_screen)
		if detected.x > 0 and detected.y > 0:
			native_size = detected
	screen_resolutions.clear()
	for resolution in BASE_RESOLUTIONS:
		if resolution.x <= native_size.x and resolution.y <= native_size.y:
			screen_resolutions.append(resolution)
	if native_size not in screen_resolutions:
		screen_resolutions.append(native_size)
	screen_resolution = native_size


func _apply_display_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var window := get_window()
	var window_mode := Window.MODE_FULLSCREEN if screen_mode == "fullscreen" else Window.MODE_WINDOWED
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	window.content_scale_size = screen_resolution
	window.mode = window_mode
	if window_mode == Window.MODE_WINDOWED:
		_resize_windowed.call_deferred()


func _resize_windowed() -> void:
	if screen_mode != "windowed" or not is_inside_tree():
		return
	var window := get_window()
	window.size = screen_resolution
	var rect := DisplayServer.screen_get_usable_rect(window.current_screen)
	window.position = rect.position + (rect.size - window.size) / 2


func _change_display_settings(command: StringName) -> void:
	match command:
		&"screen_fullscreen":
			screen_mode = "fullscreen"
		&"screen_windowed":
			screen_mode = "windowed"
		&"resolution_prev", &"resolution_next":
			var step := 1 if command == &"resolution_next" else -1
			var index := screen_resolutions.find(screen_resolution)
			screen_resolution = screen_resolutions[posmod(index + step, screen_resolutions.size())]
	_apply_display_settings()
	_update_hud()
	_save_settings()


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(settings_path) != OK:
		return
	var name_value: Variant = config.get_value("player", "name", "")
	if name_value is String:
		player_name = ArcadeRecords.clean_name(name_value)
	var interface_value: Variant = config.get_value("language", "interface", "en")
	var codriver_value: Variant = config.get_value("language", "codriver", "en")
	var input_value: Variant = config.get_value("controls", "input", "keyboard")
	var vibration_value: Variant = config.get_value("controls", "vibration", true)
	var mode_value: Variant = config.get_value("display", "mode", "fullscreen")
	var resolution_value: Variant = config.get_value("display", "resolution", screen_resolution)
	var hud_value: Variant = config.get_value("display", "full_hud", true)
	var stage_value: Variant = config.get_value("selection", "stage", 0)
	var vehicle_value: Variant = config.get_value("selection", "vehicle", Car.Vehicle.DELTA)
	var race_mode_value: Variant = config.get_value("selection", "mode", "time")
	if interface_value is String and interface_value in ["en", "ru"]:
		interface_language = interface_value
	if codriver_value is String and codriver_value in ["en", "ru"]:
		codriver_language = codriver_value
	if input_value is String and input_value in ["keyboard", "gamepad"]:
		input_mode = input_value
	if vibration_value is bool:
		vibration_enabled = vibration_value
	if mode_value is String and mode_value in ["fullscreen", "windowed"]:
		screen_mode = mode_value
	if resolution_value is Vector2i and resolution_value in screen_resolutions:
		screen_resolution = resolution_value
	if hud_value is bool:
		full_hud = hud_value
	if stage_value is int and stage_value >= 0 and stage_value < Stage.STAGE_IDS.size():
		stage_index = stage_value
	if vehicle_value is int and Car.Catalog.has_vehicle(vehicle_value):
		_selected_vehicle = vehicle_value
	if race_mode_value is String and race_mode_value in ["time", "arcade"]:
		arcade_mode = race_mode_value == "arcade"


func _change_language(command: StringName) -> void:
	var interface_choice := command == &"interface_en" or command == &"interface_ru"
	var language := "ru" if command == &"interface_ru" or command == &"codriver_ru" else "en"
	if interface_choice:
		if interface_language == language:
			return
		interface_language = language
	else:
		if codriver_language == language:
			return
		codriver_language = language
		sound.codriver_language = codriver_language
	_update_hud()
	_save_settings()


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("player", "name", player_name)
	config.set_value("language", "interface", interface_language)
	config.set_value("language", "codriver", codriver_language)
	config.set_value("controls", "input", input_mode)
	config.set_value("controls", "vibration", vibration_enabled)
	config.set_value("display", "mode", screen_mode)
	config.set_value("display", "resolution", screen_resolution)
	config.set_value("display", "full_hud", full_hud)
	config.set_value("selection", "stage", _requested_stage_index)
	config.set_value("selection", "vehicle", _selected_vehicle)
	config.set_value("selection", "mode", "arcade" if arcade_mode else "time")
	var temporary_path := "%s.%d.tmp" % [settings_path, OS.get_process_id()]
	var status := config.save(temporary_path)
	if status == OK:
		status = DirAccess.rename_absolute(temporary_path, settings_path)
	if status != OK:
		if FileAccess.file_exists(temporary_path):
			DirAccess.remove_absolute(temporary_path)
		push_warning("Could not save settings: " + error_string(status))


func effective_player_name() -> String:
	var name := ArcadeRecords.clean_name(player_name)
	return _localized("Player", "Игрок") if name.is_empty() else name


func _set_player_name(value: String) -> void:
	player_name = ArcadeRecords.clean_name(value)
	_save_settings()
	_update_hud()


func _localized(english: String, russian: String) -> String:
	return russian if interface_language == "ru" else english


func _notify(message: String, seconds: float) -> void:
	alert = message
	alert_seconds = seconds


func _build_notes() -> void:
	var peak_distance := 0.0
	var peak_turn := 0.0
	for cursor in range(36, floori(finish_distance) - 25, 8):
		var before := stage.tangent_at(cursor - 20.0).slide(Vector3.UP)
		var after := stage.tangent_at(cursor + 20.0).slide(Vector3.UP)
		var turn := rad_to_deg(before.signed_angle_to(after, Vector3.UP))
		if peak_turn != 0.0 and (absf(turn) < 15.0 or signf(turn) != signf(peak_turn)):
			_append_note(peak_distance, peak_turn)
			peak_turn = 0.0
		if absf(turn) >= 15.0 and absf(turn) > absf(peak_turn):
			peak_distance = cursor - 10.0
			peak_turn = turn
	if peak_turn != 0.0:
		_append_note(peak_distance, peak_turn)
	for feature in stage.features:
		var distance: float = feature["distance"]
		if distance > SPAWN_DISTANCE and distance < finish_distance:
			pace_notes.append(PaceNote.new(distance, false, 0, feature["kind"]))
	pace_notes.sort_custom(func(a: PaceNote, b: PaceNote) -> bool: return a.distance < b.distance)


func _append_note(distance: float, turn: float) -> void:
	var level := clampi(6 - floori((absf(turn) - 15.0) / 11.0), 1, 6)
	pace_notes.append(PaceNote.new(distance, turn > 0.0, level))


func _current_pace_note() -> PaceNote:
	while next_note < pace_notes.size() and pace_notes[next_note].distance < distance_along - 9.0:
		next_note += 1
	if next_note >= pace_notes.size():
		return null
	var note := pace_notes[next_note]
	return note if note.distance - distance_along <= PACE_NOTE_LOOKAHEAD else null


func _voice_distance(speed: float, seconds: float) -> float:
	return clampf(speed * seconds + PACE_VOICE_DISTANCE_RESERVE, PACE_VOICE_MIN_DISTANCE, PACE_NOTE_LOOKAHEAD)


func _normal_voice_distance(note: PaceNote, speed: float) -> float:
	var needs_braking := note.kind not in ["turn", "uphill", "downhill"] or (note.kind == "turn" and note.level <= 3)
	return _voice_distance(speed, PACE_HAZARD_LEAD if needs_braking else PACE_VOICE_LEAD)


func _voice_lookahead(index: int, speed: float) -> float:
	var note := pace_notes[index]
	var lookahead := _normal_voice_distance(note, speed)
	var speech_time := 0.0
	# Give a cluster of close notes enough time for each recording and a pause.
	for following_index in range(index + 1, pace_notes.size()):
		var following := pace_notes[following_index]
		var separation := following.distance - note.distance
		if separation > PACE_NOTE_LOOKAHEAD:
			break
		var previous := pace_notes[following_index - 1]
		speech_time += sound.cue_duration(previous.kind, previous.is_left, previous.level) + PACE_VOICE_PAUSE
		lookahead = maxf(lookahead, _normal_voice_distance(following, speed) + speed * speech_time - separation)
	return minf(lookahead, _voice_distance(speed, PACE_VOICE_MAX_LEAD))


func _update_codriver() -> void:
	if elapsed < _voice_ready_at or sound.muted or sound.codriver_player.playing:
		return
	var note := _current_pace_note()
	if note == null:
		return
	var speed := car.speed_kph / 3.6
	# The next unspoken note is announced at a speed-dependent distance.
	for index in range(next_note, pace_notes.size()):
		note = pace_notes[index]
		var remaining := note.distance - distance_along
		if remaining > _voice_distance(speed, PACE_VOICE_MAX_LEAD):
			break
		if remaining < 0.0 or spoken_notes[index] != 0:
			continue
		if remaining > _voice_lookahead(index, speed):
			break
		var spoke := sound.speak_note(note.is_left, note.level) if note.kind == "turn" else sound.speak_hazard(note.kind)
		if spoke:
			spoken_notes[index] = 1
			_voice_ready_at = elapsed + sound.codriver_player.stream.get_length() + PACE_VOICE_PAUSE
		break


func _process(delta: float) -> void:
	_update_stage_cache()
	if phase not in [Phase.MENU, Phase.SETTINGS, Phase.RECORDS, Phase.PAUSED, Phase.GARAGE]:
		_update_camera(delta)
	var driving := phase == Phase.RACING or phase == Phase.FINISHED
	dust.emitting = driving and car.speed_kph > 20.0 and not car.in_water
	var car_pose := car.get_global_transform_interpolated()
	ghost.update_opacity(car_pose.origin, camera.global_position)
	dust.global_position = car_pose * Vector3(0.0, 0.27, car.spec.body_length * 0.42)
	var wet_speed := car.speed_kph / 3.6 if driving and car.in_water else 0.0
	for i in water_spray.size():
		var wheel_position := car.spec.wheel_position(i)
		wheel_position.y = 0.08
		var tire := car_pose * wheel_position
		var spray := water_spray[i]
		spray.global_transform = Transform3D(car_pose.basis, tire)
		spray.emitting = wet_speed > 2.0 and stage.is_wet_at(tire)
		spray.amount_ratio = clampf(wet_speed / 14.0, 0.3, 1.0)
	stage.update_car_contact(car_pose, wet_speed)
	var load_amount := Input.get_action_strength(&"throttle") if phase == Phase.RACING else 0.0
	sound.update_car(delta, car.speed_kph, car.gear, load_amount, car.on_gravel,
			phase not in [Phase.PAUSED, Phase.MENU, Phase.SETTINGS, Phase.RECORDS, Phase.GARAGE], car.normalized_engine_rpm())
	_update_hud()


func _update_hud() -> void:
	_hud_display.phase = phase
	_hud_display.interface_language = interface_language
	_hud_display.codriver_language = codriver_language
	_hud_display.stage_index = records_stage_index if phase == Phase.RECORDS else (_requested_stage_index if phase == Phase.MENU else stage_index)
	_hud_display.arcade_mode = arcade_mode
	_hud_display.records_arcade = records_arcade
	_hud_display.full_hud = full_hud
	_hud_display.stage_summaries = _stage_summaries
	_hud_display.arcade_remaining = arcade_remaining
	_hud_display.arcade_checkpoint_bonus = roundi(arcade_checkpoint_bonus(_hud_display.stage_index))
	_hud_display.arcade_last_checkpoint_bonus = roundi(arcade_checkpoint_bonus(_hud_display.stage_index, 3))
	_hud_display.arcade_distance = floori(arcade_distance)
	_hud_display.arcade_finished = arcade_finished
	_hud_display.arcade_player_name = _arcade_name
	_hud_display.arcade_rank = arcade_rank
	_hud_display.time_rank = time_rank
	_hud_display.arcade_result = arcade_result
	_hud_display.previous_arcade_result = previous_arcade_result
	_hud_display.player_name = player_name
	if phase == Phase.RECORDS or (phase == Phase.FINISHED and arcade_mode):
		_hud_display.arcade_rows = arcade_records.results(Stage.STAGE_IDS[_hud_display.stage_index])
	else:
		_hud_display.arcade_rows.clear()
	var summary := _stage_summaries[_hud_display.stage_index]
	_hud_display.time_attack_rows = summary.time_attack_rows
	_hud_display.stage_names.assign(Stage.STAGE_NAMES_RU if interface_language == "ru" else Stage.STAGE_NAMES)
	_hud_display.stage_length = summary.length
	_hud_display.stage_loading = phase == Phase.MENU and _requested_stage_index != stage_index
	_hud_display.screen_mode = screen_mode
	_hud_display.screen_resolution = screen_resolution
	_hud_display.screen_resolutions = screen_resolutions
	_hud_display.input_mode = input_mode
	_hud_display.vibration_enabled = vibration_enabled
	_hud_display.total_time = maxf(0.0, elapsed + penalty)
	_hud_display.best_time = summary.best_time if phase in [Phase.MENU, Phase.RECORDS] else best_time
	_hud_display.previous_best = previous_best
	_hud_display.comparison_time = comparison_time
	_hud_display.comparison_splits = comparison_splits
	_hud_display.run_splits = run_splits
	_hud_display.checkpoint_bonus = checkpoint_bonus
	_hud_display.gates = summary.checkpoint_distances
	_hud_display.remaining_distance = maxf(0.0, gates[next_gate] - distance_along) if next_gate < gates.size() else 0.0
	_hud_display.penalty = penalty
	_hud_display.new_record = new_record
	_hud_display.countdown_number = maxi(1, ceili(countdown - COUNTDOWN_EPSILON))
	_hud_display.show_start_signal = go_seconds > 0.0
	_hud_display.speed_kph = car.speed_kph
	_hud_display.gear = car.gear
	_hud_display.engine_rpm = car.engine_rpm
	_hud_display.redline_rpm = car.spec.redline_rpm
	_hud_display.stage_progress = distance_along / finish_distance
	_hud_display.notice = _hud_notice()
	_hud_display.muted = sound.muted
	_hud_display.headlights = car.headlights_on
	var menu_mode := records_arcade if phase == Phase.RECORDS else arcade_mode
	_hud_display.has_ghost = not menu_mode and summary.ghost_time > 0.0
	_hud_display.ghost_time = summary.ghost_time
	_hud_display.ghost_progress = ghost_progress
	_hud_display.show_ghost_progress = ghost_progress_visible and (phase == Phase.RACING or phase == Phase.PAUSED)
	_hud_display.has_split_delta = has_split_delta
	_hud_display.split_delta = last_split_delta
	_hud_display.checkpoint = mini(next_gate, gates.size() - 1) if arcade_mode else next_gate

	var note := _current_pace_note() if phase == Phase.RACING else null
	if note == null:
		_hud_display.pace_note_level = 0
		_hud_display.pace_note_kind = ""
	else:
		_hud_display.pace_note_kind = note.kind
		_hud_display.pace_note_level = note.level
		_hud_display.pace_note_is_left = note.is_left
		_hud_display.pace_note_distance = note.distance - distance_along
	hud.present(_hud_display)


func _hud_notice() -> String:
	if alert_seconds > 0.0:
		return alert
	if phase != Phase.RACING:
		return ""
	var recover_key := "RB" if input_mode == "gamepad" else "BACKSPACE"
	if distance_along > gates[next_gate] + GATE_WINDOW:
		return _localized("MISSED CHECKPOINT  ·  ", "ПРОПУЩЕНА ОТСЕЧКА  ·  ") + recover_key
	if lateral_distance > stage.road_half_width + 5.0:
		return _localized("RETURN TO THE ROAD  ·  ", "ВЕРНИТЕСЬ НА ТРАССУ  ·  ") + recover_key
	return ""


func _update_camera(delta: float, snap := false) -> void:
	var pose := car.global_transform if snap else car.get_global_transform_interpolated()
	var forward := -pose.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	frame_forward = forward if snap else frame_forward.slerp(forward, 1.0 - exp(-5.0 * delta))
	var travel_speed := clampf(car.speed_kph / 150.0, 0.0, 1.0)
	var camera_back := 5.45 + travel_speed * 1.13
	var target_position := pose.origin - frame_forward * camera_back + Vector3.UP * 2.46
	var look_position := pose.origin + frame_forward * (9.5 + travel_speed * 5.0)
	look_position.y = stage.ground_height(look_position.x, look_position.z) + 1.45
	var desired_fov := 63.0 + travel_speed * 5.5
	if bumper_camera:
		target_position = pose.origin + forward * 1.75 + Vector3.UP * 1.08
		look_position = target_position + forward * 18.0
		look_position.y = stage.ground_height(look_position.x, look_position.z) + 1.5
		desired_fov = 75.0
	var blend := 1.0 if snap else 1.0 - exp(-10.0 * delta)
	camera.position = camera.position.lerp(target_position, blend)
	camera.position.y = maxf(camera.position.y,
			stage.ground_height(camera.position.x, camera.position.z) + 0.85)
	frame_target = frame_target.lerp(look_position, blend)
	camera.look_at(frame_target)
	camera.fov = lerpf(camera.fov, desired_fov, blend)


func _build_lighting() -> void:
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = SKY_PANORAMA
	sky_material.energy_multiplier = 1.15
	var sky := Sky.new()
	sky.sky_material = sky_material
	var atmosphere := Environment.new()
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.sky = sky
	atmosphere.sky_rotation.y = deg_to_rad(192.0)
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_color = Color("#cadcf2")
	atmosphere.ambient_light_energy = 0.53
	atmosphere.ambient_light_sky_contribution = 0.0
	atmosphere.fog_enabled = true
	atmosphere.fog_light_color = Color("#a7bdc2")
	atmosphere.fog_light_energy = 0.85
	atmosphere.fog_density = 0.00068
	atmosphere.fog_sky_affect = 0.18
	var world := WorldEnvironment.new()
	world.environment = atmosphere
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "AfternoonSun"
	sun.rotation_degrees = Vector3(-27.0, -55.0, 0.0)
	sun.light_color = Color("#ffead1")
	sun.light_energy = 0.94
	sun.shadow_enabled = true
	sun.shadow_bias = 0.065
	sun.shadow_normal_bias = 1.25
	sun.shadow_opacity = 0.88
	sun.directional_shadow_max_distance = 125.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.14
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.62
	add_child(sun)


func _build_dust() -> void:
	dust = GPUParticles3D.new()
	dust.amount = 34
	dust.lifetime = 0.68
	dust.emitting = false
	dust.visibility_aabb = AABB(Vector3(-15.0, -3.0, -40.0), Vector3(30.0, 14.0, 80.0))
	var motion := ParticleProcessMaterial.new()
	motion.direction = Vector3.UP
	motion.spread = 76.0
	motion.gravity = Vector3(0.0, 0.7, 0.0)
	motion.initial_velocity_min = 0.45
	motion.initial_velocity_max = 1.7
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(0.67, 0.08, 0.28)
	motion.scale_min = 0.48
	motion.scale_max = 1.35
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.14, 0.55, 1.0])
	fade.colors = PackedColorArray([
		Color(0.76, 0.6, 0.44, 0.0), Color(0.74, 0.61, 0.49, 0.36),
		Color(0.68, 0.57, 0.46, 0.19), Color(0.68, 0.57, 0.46, 0.0),
	])
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	motion.color_ramp = fade_texture
	dust.process_material = motion

	var softness := Gradient.new()
	softness.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	softness.offsets = PackedFloat32Array([0.0, 0.52])
	var texture := GradientTexture2D.new()
	texture.gradient = softness
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 1.0)
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1.65, 1.65)
	quad.material = material
	dust.draw_pass_1 = quad
	add_child(dust)


func _build_water_spray() -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.55, 1.0])
	fade.colors = PackedColorArray([Color(0.85, 0.90, 0.89, 0.0), Color(0.87, 0.93, 0.92, 0.73),
		Color(0.73, 0.76, 0.70, 0.48), Color(0.60, 0.64, 0.58, 0.0)])
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	var softness := Gradient.new()
	softness.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	softness.offsets = PackedFloat32Array([0.31, 0.61])
	var texture := GradientTexture2D.new()
	texture.gradient = softness
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.13, 0.24)
	quad.material = material
	for side in [-1.0, 1.0]:
		var spray := GPUParticles3D.new()
		spray.name = "WaterSprayLeft" if side < 0.0 else "WaterSprayRight"
		spray.amount = 96
		spray.lifetime = 0.50
		spray.emitting = false
		spray.visibility_aabb = AABB(Vector3(-7.0, -2.0, -7.0), Vector3(14.0, 7.0, 14.0))
		var motion := ParticleProcessMaterial.new()
		motion.direction = Vector3(side * 0.85, 0.9, 0.25).normalized()
		motion.spread = 31.0
		motion.gravity = Vector3(0.0, -14.0, 0.0)
		motion.initial_velocity_min = 2.9
		motion.initial_velocity_max = 8.0
		motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		motion.emission_box_extents = Vector3(0.1, 0.06, 0.24)
		motion.scale_min = 0.26
		motion.scale_max = 1.12
		motion.color_ramp = fade_texture
		spray.process_material = motion
		spray.draw_pass_1 = quad
		add_child(spray)
		water_spray.append(spray)
