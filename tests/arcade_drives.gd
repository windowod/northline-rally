extends "res://tests/smoke.gd"

const STAGE = preload("res://scripts/rally_stage.gd")
## Drives the real vehicle simulation with synthetic keyboard/gamepad input events.
## --series=stage:vehicle:safe|fast|wild:key|joy,... --shots --output=path
var options := {}
var output := "/tmp/northline-arcade-drives"
var keyboard := false
var aggressive := false
var reckless := false
var keys_down := {}
var key_error := {KEY_W: 0.0, KEY_S: 0.0, KEY_A: 0.0, KEY_D: 0.0}
var last_gate := 0
var captured: Dictionary = {}
var wet_entry_speed := 0.0
var was_wet := false
var latest_wet_distance := 0.0
var max_slip := 0.0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		options[pair[0]] = pair[1] if pair.size() == 2 else true
	output = str(options.get("output", output))
	DirAccess.make_dir_recursive_absolute(output)
	call_deferred("_run")

func _run() -> void:
	Input.use_accumulated_input = false
	var prefix := output.path_join("run-%d" % OS.get_process_id())
	game = MAIN.instantiate()
	game.record_path = prefix + "-time.cfg"
	game.settings_path = prefix + "-settings.cfg"
	game.arcade_records_path = output.path_join("arcade.cfg")
	var resolution := Vector2i(1600, 900) if options.has("full-size") else Vector2i(1280, 720)
	var config := ConfigFile.new()
	config.set_value("language", "interface", "ru")
	config.set_value("language", "codriver", "ru")
	config.set_value("display", "mode", "windowed")
	config.set_value("display", "resolution", resolution)
	config.save(game.settings_path)
	root.add_child(game)
	if DisplayServer.get_name() != "headless":
		game.screen_mode = "windowed"
		game.screen_resolution = resolution
		game._apply_display_settings()
	await _frames(4)
	await _process_update()
	var series := str(options.get("series", "0:0:safe:joy,0:0:fast:joy,0:1:safe:key,0:1:fast:joy,3:0:safe:joy,3:0:fast:joy,3:1:safe:joy,1:0:safe:joy,2:0:safe:joy,4:0:safe:joy"))
	if options.has("shots"):
		await _shot("menu")
	for entry in series.split(","):
		var args := entry.split(":")
		await _run_case(int(args[0]), int(args[1]), args[2], args[3] == "key")
	game._quit_game(failures)

func _run_case(index: int, vehicle: int, style: String, use_keyboard: bool) -> void:
	aggressive = style != "safe"
	reckless = style == "wild"
	keyboard = use_keyboard
	game.input_mode = "keyboard" if keyboard else "gamepad"
	game._register_input()
	game.player_name = "Газ в пол" if reckless else ("Аккуратно" if not aggressive else "Быстрый заезд")
	game._select_stage(index)
	var deadline := Time.get_ticks_msec() + 60000
	while game.stage_index != index and Time.get_ticks_msec() < deadline:
		await process_frame
	if game.stage_index != index:
		_check(false, "Stage selection timed out")
		return
	if game.car.vehicle != vehicle:
		game._command(&"vehicle")
		game._command(StringName("garage_car_%d" % vehicle))
		game._command(&"garage_confirm")
	await _process_update()
	var calibrating := options.has("calibrate")
	game._command(&"primary" if calibrating else &"arcade")
	await _frames(185)
	_check(game.phase == Rally.Phase.RACING and game.arcade_mode != calibrating, "Selected mode started")
	if game.phase != Rally.Phase.RACING:
		return
	var car_label := game.car.spec.display_name.to_lower().replace(" ", "-")
	if vehicle == 0:
		car_label = "delta"
	elif vehicle == 1:
		car_label = "coupe"
	var label := "%s-%s-%s-%s" % [STAGE.STAGE_IDS[index], car_label, style, "key" if keyboard else "joy"]
	print("DRIVE ", label, " route=", game.finish_distance - game.SPAWN_DISTANCE, " gates=", game.gates, " window=", root.size)
	last_gate = 0
	captured.clear()
	max_slip = 0.0
	top_speed = 0.0
	largest_road_offset = 0.0
	wet_ticks = 0
	was_wet = false
	wet_entry_speed = 0.0
	var gate_log := []
	var water_log := []
	var shot_count := 0
	var peak_slip := 0.0
	for tick in range(18000 if calibrating else 14400):
		if game.phase != Rally.Phase.RACING or (options.has("clip-only") and game.elapsed >= float(options.get("clip-duration", 27.0))):
			break
		_drive_input(tick)
		await physics_frame
		var distance := game.distance_along
		var remaining := game.arcade_remaining
		var speed := game.car.speed_kph
		var slip := game.car.slip_amount
		top_speed = maxf(top_speed, speed)
		largest_road_offset = maxf(largest_road_offset, game.lateral_distance)
		if game.next_gate > last_gate:
			gate_log.append([game.next_gate, snappedf(game.elapsed, 0.01), snappedf(remaining, 0.01), snappedf(speed, 0.1)])
			print("GATE ", label, " ", gate_log.back())
			last_gate = game.next_gate
			if options.has("shots") and last_gate == 1:
				await _shot(label + "-checkpoint")
		if game.car.in_water and not was_wet:
			wet_entry_speed = speed
			latest_wet_distance = distance
			print("WATER ENTER ", label, " distance=", snappedf(distance, 0.1), " speed=", snappedf(speed, 0.1), " time=", snappedf(remaining, 0.1))
			if options.has("shots") and not captured.has("water"):
				captured.water = true
				await _shot(label + "-water")
		if not game.car.in_water and was_wet:
			water_log.append([snappedf(latest_wet_distance, 0.1), snappedf(wet_entry_speed, 0.1), snappedf(speed, 0.1)])
		was_wet = game.car.in_water
		wet_ticks += int(was_wet)
		if options.has("shots") and not captured.has("ford") and game.car.in_water:
			for feature in game.stage.features:
				if feature.kind == "water_pit" and absf(distance - float(feature.distance)) < float(feature.span):
					captured.ford = true
					await _shot(label + "-ford")
					break
		if options.has("shots") and not captured.has("danger") and remaining <= 10.0 and remaining > 0.8:
			for feature in game.stage.features:
				if (feature.has("block_side") or feature.kind in ["pit", "water_pit", "puddle", "jump"]) and float(feature.distance) - distance > 4.0 and float(feature.distance) - distance < 28.0:
					captured.danger = true
					await _shot(label + "-danger")
					break
		if options.has("shots") and remaining <= 10.0 and game.car.in_water and not captured.has("urgent_water"):
			captured.urgent_water = true
			await _shot(label + "-urgent-water")
		# Capture authentic gravel slides with visible road and HUD, choosing from several frames.
		var drift := absf((-game.car.basis.z).slide(Vector3.UP).normalized().signed_angle_to(game.car.velocity.slide(Vector3.UP).normalized(), Vector3.UP))
		if speed > 34.0 and game.lateral_distance < game.stage.road_half_width and not was_wet:
			max_slip = maxf(max_slip, drift)
			if options.has("shots") and drift > 0.09 and drift > peak_slip + 0.055 and shot_count < 8:
				shot_count += 1
				peak_slip = drift
				await _shot(label + "-slide-%d" % shot_count)
	_release_controls()
	await _process_update()
	if options.has("clip-only"):
		return
	var result := game.arcade_result.duplicate(true)
	if calibrating:
		result = {"distance": floori(game.distance_along - game.SPAWN_DISTANCE), "checkpoints": mini(game.next_gate, 4), "finish": game.phase == Rally.Phase.FINISHED}
	print("RESULT ", JSON.stringify({"case":label,"data":result,"elapsed":snappedf(game.elapsed, 0.01),"penalty":game.penalty,"peak_kph":snappedf(top_speed, 0.1),"offset_m":snappedf(largest_road_offset, 0.1),"drift_deg":snappedf(rad_to_deg(max_slip), 0.1),"wet_s":snappedf(wet_ticks / 60.0, 0.1),"gates":gate_log,"water":water_log,"phase":game.phase}))
	_check(game.phase == Rally.Phase.FINISHED, "Run completed")
	if options.has("shots"):
		await _shot(label + "-results")
	game._go_to_menu()
	await _frames(5)
	if options.has("shots") and options.has("records-shot"):
		game._command(&"records")
		await _process_update()
		await _shot(label + "-records")
		game._command(&"back")
		await _process_update()

func _drive_input(_tick: int) -> void:
	var projection := game.stage.project(game.car.position)
	var speed := game.car.speed_kph / 3.6
	var lookahead := clampf(4.5 + speed * 0.36, 6.5, 16.0)
	var ahead := minf(game.stage.length, projection.x + lookahead)
	var target := game.stage.sample_at(ahead)
	var block_speed := INF
	for feature in game.stage.features:
		var distance_to_block := float(feature.distance) - projection.x
		if feature.kind in ["pit", "water_pit", "puddle"]:
			var hazard_speed := 10.0 if feature.kind == "water_pit" else (12.0 if feature.kind == "pit" else 15.0)
			if aggressive:
				hazard_speed *= 2.15 if reckless else 1.50
			var braking_distance := maxf(0.0, distance_to_block - float(feature.span) - 4.0)
			if distance_to_block > -float(feature.span) - 6.0:
				block_speed = minf(block_speed, sqrt(hazard_speed * hazard_speed + 2.0 * 3.8 * braking_distance))
		if not feature.has("block_side"):
			continue
		var target_to_block := float(feature.distance) - ahead
		if absf(target_to_block) < 30.0:
			var direction := game.stage.tangent_at(ahead)
			var right := Vector3(-direction.z, 0.0, direction.x).normalized()
			var shift := 1.0 - smoothstep(7.0, 30.0, absf(target_to_block))
			target -= right * float(feature.block_side) * game.stage.road_half_width * 0.63 * shift
		if absf(distance_to_block) < 55.0:
			var block_target := 16.0 if reckless else (10.0 if aggressive else 8.0)
			block_speed = minf(block_speed, sqrt(block_target * block_target + 2.0 * 3.0 * maxf(0.0, absf(distance_to_block) - 12.0)))
	var displacement := target - game.car.position
	displacement.y = 0.0
	var forward := (-game.car.basis.z).slide(Vector3.UP).normalized()
	var heading_error := -forward.signed_angle_to(displacement.normalized(), Vector3.UP)
	var steering_lock := lerpf(game.car.spec.max_steering_angle, game.car.spec.high_speed_steering_angle,
		clampf(speed / 38.0, 0.0, 1.0))
	var steering_angle := atan(2.0 * game.car.spec.wheelbase * sin(heading_error) / maxf(3.0, displacement.length()))
	var motion := game.car.velocity.slide(Vector3.UP)
	var drift_angle := -forward.signed_angle_to(motion.normalized(), Vector3.UP) if speed > 3.0 else 0.0
	var steer := clampf((steering_angle * 1.25 + drift_angle * 0.25 + game.car.angular_velocity.y * 0.045) / steering_lock, -1.0, 1.0)
	var limit := 40.0 if reckless else (32.0 if aggressive else 27.0)
	var desired_speed := minf(block_speed, limit)
	for offset in range(0, 61, 5):
		var location := projection.x + offset
		var before := game.stage.tangent_at(location - 3.0).slide(Vector3.UP).normalized()
		var after := game.stage.tangent_at(location + 3.0).slide(Vector3.UP).normalized()
		var curvature := before.angle_to(after) / 6.0
		var corner_speed := sqrt((8.0 if reckless else (5.3 if aggressive else 3.7)) / maxf(curvature, 0.002))
		desired_speed = minf(desired_speed, sqrt(corner_speed * corner_speed + 2.0 * (5.0 if reckless else (3.9 if aggressive else 3.2)) * offset))
	desired_speed = minf(desired_speed, lerpf(limit, 8.0, smoothstep(2.8, 5.0, projection.y)))
	_drive_controls(clampf((desired_speed - speed) * 0.30, 0.0, 1.0), clampf((speed - desired_speed - 0.35) * 0.30, 0.0, 1.0), steer)

func _drive_controls(throttle: float, brake: float, steer: float) -> void:
	if keyboard:
		_pulse_key(KEY_W, throttle)
		_pulse_key(KEY_S, brake)
		_pulse_key(KEY_A, maxf(0, -steer))
		_pulse_key(KEY_D, maxf(0, steer))
	else:
		_joy(JOY_AXIS_TRIGGER_RIGHT, throttle)
		_joy(JOY_AXIS_TRIGGER_LEFT, brake)
		_joy(JOY_AXIS_LEFT_X, steer)

func _pulse_key(code: Key, strength: float) -> void:
	key_error[code] += strength
	var pressed: bool = key_error[code] >= 1.0
	if pressed:
		key_error[code] -= 1.0
	_set_key(code, pressed)

func _set_key(code: Key, pressed: bool) -> void:
	if keys_down.get(code, false) == pressed:
		return
	keys_down[code] = pressed
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func _joy(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = axis
	var deadzone := 0.18 if axis == JOY_AXIS_LEFT_X else 0.06
	event.axis_value = signf(value) * lerpf(deadzone, 1.0, absf(value)) if absf(value) > 0.005 else 0.0
	Input.parse_input_event(event)

func _release_controls() -> void:
	for code in keys_down.keys():
		_set_key(code, false)
	_joy(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_joy(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_joy(JOY_AXIS_LEFT_X, 0.0)

func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var result := image.save_png(output.path_join(name + ".png"))
	print("SHOT ", name, " ", result, " progress=", game.distance_along, " movie_frame=", Engine.get_process_frames(), " remaining=", game.arcade_remaining, " speed=", game.car.speed_kph, " slip=", game.car.slip_amount, " angle=", rad_to_deg(absf((-game.car.basis.z).slide(Vector3.UP).normalized().signed_angle_to(game.car.velocity.slide(Vector3.UP).normalized(), Vector3.UP))))
