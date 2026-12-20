extends SceneTree

const Rally := preload("res://scripts/rally.gd")
const MAIN := preload("res://main.tscn")
const FULL_HD := Vector2i(1920, 1080)
const DeltaModel := preload("res://scripts/rally_delta_model.gd")

var game: Rally
var failures := 0
var top_speed := 0.0
var largest_road_offset := 0.0
var worst_contact_gap := 0
var longest_jump := 0
var wet_ticks := 0
var capture_dir := ""
var frame_times := PackedFloat32Array()
var last_frame_usec := 0
var full_hd := false
var measure_drive := false


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture="):
			capture_dir = argument.trim_prefix("--capture=")
		elif argument == "--full-hd":
			full_hd = true
	call_deferred("_run")


func _run() -> void:
	var has_window := DisplayServer.get_name() != "headless"
	if full_hd and not has_window:
		printerr("--full-hd requires a display driver")
		quit(1)
		return
	game = MAIN.instantiate()
	game.record_path = OS.get_temp_dir().path_join("northline-test-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	if full_hd and has_window:
		game.screen_resolution = FULL_HD
		game._apply_display_settings()
	if has_window:
		process_frame.connect(_sample_render_time)
	await _frames(4)
	await _process_update()
	if has_window:
		var render_size := Vector2i(root.get_texture().get_size())
		print("Viewport: %d x %d | Window: %d x %d" % [
			render_size.x, render_size.y, root.size.x, root.size.y])
		if full_hd:
			_check(render_size == FULL_HD, "Renders a 1920 x 1080 framebuffer")
	await _check_title_and_vehicle_selection()
	await _check_countdown()
	await _check_camera_sound_and_headlights()
	await _check_transmission()
	await _check_recovery_pause_and_restart()
	await _check_handbrake_slide()
	await _check_full_stage_drive()
	var drive_time := game.elapsed
	if game.phase == Rally.Phase.FINISHED:
		await _check_record_and_return_to_menu(has_window)

	DirAccess.remove_absolute(game.record_path)
	_print_results(drive_time)
	_print_render_statistics()
	game._quit_game(1 if failures else 0)


func _check_title_and_vehicle_selection() -> void:
	_check(game.phase == Rally.Phase.MENU, "Starts at the title screen")
	var delta := game.car._model as DeltaModel
	_check(game.car.vehicle == Rally.Car.Vehicle.DELTA and delta != null and delta._delta != null,
		"The imported Lancia Delta is the default car")
	_check(delta != null and delta._wheel_spin.size() == 4 and delta._front_steering.size() == 2,
		"Lancia has four animated wheel pivots and two steering pivots")
	_check(not game.car.headlights_on, "Headlights start switched off")
	_check(game.stage.length > 1200.0 and game.gates.size() == 5, "Route and gates load")
	_check_environment()
	_check(game.pace_notes.size() >= 8, "The stage schedules pace notes")
	_check(game.stage.project(game.stage.sample_at(900.0)).distance_to(Vector2(900.0, 0.0)) < 0.4,
		"Stage distance projection follows the centerline")
	var contact: Vector4 = game.stage._road_material.get_shader_parameter("car_contact_pose")
	var shadow_strength: float = game.stage._road_material.get_shader_parameter("car_contact_strength")
	_check(Vector2(contact.x, contact.y).distance_to(Vector2(game.car.position.x, game.car.position.z)) < 0.3
		and shadow_strength > 0.8, "Contact shadow follows the car on the road")
	await _capture("menu")
	_key(KEY_V)
	await _process_update()
	_check(game.phase == Rally.Phase.GARAGE and game.car.vehicle == Rally.Car.Vehicle.DELTA
		and game.hud.showroom.preview_vehicle == game.car.vehicle, "V opens a separate vehicle showroom on the current car")
	await _capture("garage")
	for index in Rally.Car.Catalog.SPECS.size():
		var expected := Rally.Car.Catalog.next_vehicle(game.garage_vehicle)
		_key(KEY_RIGHT)
		await _process_update()
		_check(game.garage_vehicle == expected and game.hud.showroom.preview_vehicle == expected
			and game.hud.showroom.preview_model._wheel_spin.size() == 4 and game.car.vehicle == Rally.Car.Vehicle.DELTA,
			"Garage loads a separate 3D preview of catalog entry %d" % expected)
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	await _process_update()
	_check(game.phase == Rally.Phase.MENU and game.car.vehicle == Rally.Car.Vehicle.NORTHLINE
		and game.car.get_child_count() == 2 and game.hud.vehicle_name == game.car.spec.display_name
		and game.hud.showroom.preview_model == null, "Confirm applies Northline and unloads the showroom")
	_key(KEY_V)
	await _process_update()
	_joy_button(JOY_BUTTON_DPAD_LEFT)
	await _process_update()
	_check(game.garage_vehicle == Rally.Car.Vehicle.DELTA, "Controller D-pad browses back to Delta")
	_joy_button(JOY_BUTTON_B)
	await _process_update()
	_check(game.phase == Rally.Phase.MENU and game.car.vehicle == Rally.Car.Vehicle.NORTHLINE, "Controller cancel preserves the previous car")
	_key(KEY_V)
	await _process_update()
	_joy_button(JOY_BUTTON_DPAD_LEFT)
	_joy_button(JOY_BUTTON_A)
	await _process_update()
	_check(game.phase == Rally.Phase.MENU and game.car.vehicle == Rally.Car.Vehicle.DELTA, "Controller confirms and restores the Lancia")


func _check_countdown() -> void:
	_key(KEY_ENTER)
	await _frames(32)
	_check(game.phase == Rally.Phase.COUNTDOWN and not game.car.drive_enabled, "Enter starts a locked countdown")
	_key(KEY_ESCAPE)
	await _frames(2)
	var count_at_pause := game.countdown
	await _frames(12)
	_check(game.phase == Rally.Phase.PAUSED and is_equal_approx(game.countdown, count_at_pause),
		"Pause freezes the countdown")
	_key(KEY_R)
	await _frames(2)
	_check(game.phase == Rally.Phase.COUNTDOWN and game.dust.speed_scale == 1.0,
		"Restart from pause resumes dust simulation")
	await _frames(182)
	_check(game.phase == Rally.Phase.RACING and game.car.drive_enabled, "Countdown releases steering and throttle")


func _check_camera_sound_and_headlights() -> void:
	_key(KEY_C)
	await _frames(5)
	await _process_update()
	_check(game.bumper_camera and game.camera.position.distance_to(game.car.position) < 7.0,
		"Camera switches to bumper view")
	_key(KEY_C)
	_key(KEY_M)
	await _frames(2)
	_check(not game.bumper_camera and game.sound.muted, "Camera and mute toggles work")
	_key(KEY_M)
	_key(KEY_H)
	await _frames(2)
	await _process_update()
	_check(game.car.headlights_on and game.hud.headlights, "H lights the headlights and the HUD indicator")
	_key(KEY_H)
	await _frames(2)
	await _process_update()
	_check(not game.car.headlights_on and not game.hud.headlights, "H switches the headlights and indicator off")
	_key(KEY_H)


func _check_transmission() -> void:
	_movement(1.0, 0.0, 0.0)
	await _frames(210)
	var speed_at_brake := game.car.speed_kph
	_check(speed_at_brake > 60.0 and game.car.gear >= 2, "Car accelerates and upshifts")
	_check(not game.car._model._wheel_spin.is_empty() and absf(game.car._model._wheel_spin[0].rotation.x) > 0.01,
		"The Lancia wheels spin while driving")
	_movement(0.0, 1.0, 0.0)
	await _frames(225)
	_check(game.car.gear == -1 and game.car.speed_kph > 2.0, "Service brake stops the car and engages reverse")
	_movement(0.0, 0.0, 0.0)


func _check_recovery_pause_and_restart() -> void:
	_key(KEY_BACKSPACE)
	await _frames(2)
	_check(is_equal_approx(game.penalty, 3.0) and game.lateral_distance < 1.0, "Recovery returns to the road with a penalty")
	var remote := game.stage.sample_at(game.distance_along) + Vector3.RIGHT * 61.0
	remote.y = game.stage.ground_height(remote.x, remote.z)
	game.car.reset_at(remote, Vector3.FORWARD)
	await _frames(129)
	_check(is_equal_approx(game.penalty, 6.0) and game.lateral_distance < 1.0,
		"Leaving the stage triggers automatic recovery")
	_key(KEY_ESCAPE)
	await _frames(2)
	var time_at_pause := game.elapsed
	var position_at_pause := game.car.position
	await _frames(12)
	_check(game.phase == Rally.Phase.PAUSED and is_equal_approx(game.elapsed, time_at_pause)
		and game.car.position.is_equal_approx(position_at_pause), "Pause freezes the timer and vehicle")
	_key(KEY_ENTER)
	await _frames(2)
	_check(game.phase == Rally.Phase.RACING and game.elapsed > time_at_pause, "Resume continues the same run")

	game._place_car(game.gates[1] + 20.0)
	await _frames(4)
	_check(game.next_gate == 0 and game.phase == Rally.Phase.RACING, "Skipping a gate cannot advance the result")
	_key(KEY_R)
	await _frames(185)
	_check(is_zero_approx(game.penalty) and game.next_gate == 0, "Restart clears time penalties and gates")
	_check(game.car.headlights_on, "Headlights stay enabled across recovery, pause and restart")


func _check_handbrake_slide() -> void:
	_movement(1.0, 0.0, 0.0)
	await _frames(155)
	Input.action_press(&"handbrake")
	Input.action_press(&"steer_right")
	await _frames(24)
	Input.action_release(&"handbrake")
	_movement(0.0, 0.0, 0.0)
	_check(game.car.slip_amount > 0.1, "Handbrake and steering produce a slide")
	_check(not game.car._model._front_steering.is_empty() and absf(game.car._model._front_steering[0].rotation.y) > 0.01,
		"The Lancia front wheels turn while steering")


func _check_full_stage_drive() -> void:
	_key(KEY_R)
	await _frames(185)
	_check_running_headlights("Headlights illuminate the stage at the start of the timed drive")
	measure_drive = true
	await _drive_stage()
	measure_drive = false
	_check_running_headlights("Headlights remain enabled at the finish")
	_check(game.phase == Rally.Phase.FINISHED and game.next_gate == game.gates.size(),
		"Driving the complete route reaches the results screen")
	_check(game.new_record and absf(game.best_time - game.elapsed) < 0.01, "First valid finish sets the record")
	_check(worst_contact_gap < 12, "Car stays grounded through grades and terrain seams")
	_check(longest_jump >= 3 and longest_jump < 90, "The ramp launches the car and it lands safely")
	_check(wet_ticks > 0, "Driving through standing water activates the wet surface")


func _check_record_and_return_to_menu(has_window: bool) -> void:
	var config := ConfigFile.new()
	var load_status := config.load(game.record_path)
	_check(load_status == OK and is_equal_approx(
		float(config.get_value("high_pass", "best_seconds", 0.0)), game.best_time), "Record persists on disk")
	var recorded_time := game.best_time
	game.best_time = 0.0
	game._load_record()
	_check(is_equal_approx(game.best_time, recorded_time), "The saved record loads back into the game")
	await _capture("finish")
	_key(KEY_ESCAPE)
	await _frames(3)
	_check(game.phase == Rally.Phase.MENU, "Escape returns from results to the main menu")
	if has_window:
		await _process_update()
		var vehicle_button: Button = game.hud.buttons[&"vehicle"]
		_click(vehicle_button.get_global_rect().get_center())
		await _process_update()
		_click(game.hud.buttons[&"garage_car_1"].get_global_rect().get_center())
		await _process_update()
		_check(game.garage_vehicle == Rally.Car.Vehicle.NORTHLINE and game.car.vehicle == Rally.Car.Vehicle.DELTA,
			"Clicking a garage row previews the car without applying it")
		_click(game.hud.buttons[&"garage_confirm"].get_global_rect().get_center())
		await _process_update()
		_check(game.phase == Rally.Phase.MENU and game.car.vehicle == Rally.Car.Vehicle.NORTHLINE, "Mouse confirms the selected car")
		var start_button: Button = game.hud.buttons[&"primary"]
		_click(start_button.get_global_rect().get_center())
		await _frames(3)
		_check(game.phase == Rally.Phase.COUNTDOWN, "The title screen start button accepts mouse input")


func _print_results(drive_time: float) -> void:
	print("Stage %.1f m | Time %.3f s | Peak %.1f km/h | Max lateral %.2f m | Seam airtime %d ticks | Jump %d ticks | Wet %d ticks" %
		[game.stage.length, drive_time, top_speed, largest_road_offset, worst_contact_gap, longest_jump, wet_ticks])
	print("Smoke test failures: %d" % failures)


func _print_render_statistics() -> void:
	if frame_times.is_empty():
		return
	var sum := 0.0
	var missed_60 := 0
	var missed_30 := 0
	for duration in frame_times:
		sum += duration
		missed_60 += int(duration > 1000.0 / 60.0)
		missed_30 += int(duration > 1000.0 / 30.0)
	frame_times.sort()
	var p95 := frame_times[floori((frame_times.size() - 1) * 0.95)]
	var p99 := frame_times[floori((frame_times.size() - 1) * 0.99)]
	print("Render: %d frames | %.1f FPS mean | %.2f ms p95 | %.2f ms p99 | %.2f ms max" %
		[frame_times.size(), frame_times.size() * 1000.0 / sum, p95, p99, frame_times[-1]])
	print("Frame budget: %d over 16.67 ms | %d over 33.33 ms" % [missed_60, missed_30])


func _check_environment() -> void:
	var fir := game.stage.find_child("RoadsideFir", false, false) as MultiMeshInstance3D
	var forest := game.stage.find_child("DistantForest", false, false) as MultiMeshInstance3D
	_check(fir != null and forest != null and fir.multimesh.instance_count > 0,
		"Textured roadside conifers and their distant forest meshes load")
	_check(game.stage.find_child("ScannedCliff", false, false) is MeshInstance3D
		and game.stage.find_child("MossyStones", false, false) is MultiMeshInstance3D,
		"Scanned stones and cliffs are placed along the stage")
	var road: Texture2D = game.stage._road_material.get_shader_parameter("gravel")
	_check(road != null and road.get_width() == 2048
		and game.stage._mountain_height(220.0, -1830.0) > 430.0,
		"The stage uses the 2K gravel maps and the imported mountain relief")

	var space := game.stage.get_world_3d().direct_space_state
	var misses := 0
	for metre in range(48, floori(game.stage.length), 84):
		var center := game.stage.sample_at(metre)
		var direction := game.stage.tangent_at(metre)
		var right := Vector3(-direction.z, 0.0, direction.x).normalized()
		for offset in [-4.6, 0.0, 4.6]:
			var point: Vector3 = center + right * offset
			var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 3.0,
				point - Vector3.UP * 3.0, 1)
			var hit := space.intersect_ray(query)
			if hit.is_empty() or absf(hit.position.y - game.stage.ground_height(point.x, point.z)) > 0.19:
				misses += 1
	_check(misses == 0, "Roadside placements leave the drivable surface clear")


func _drive_stage() -> void:
	var frame_limit := maxi(8300, ceili(game.stage.length / 7.0 * 60.0))
	var air_ticks := 0
	var intentional_jump := false
	var screenshot_taken := false
	for tick in frame_limit:
		if game.phase != Rally.Phase.RACING:
			break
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
				block_speed = minf(block_speed, sqrt(8.0 * 8.0 + 2.0 * 3.0 * maxf(0.0, absf(distance_to_block) - 12.0)))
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
		var desired_speed := minf(block_speed, 27.0)
		# Look far enough ahead to brake before entering a bend at its grip limit.
		for offset in range(0, 61, 5):
			var location := projection.x + offset
			var before := game.stage.tangent_at(location - 3.0).slide(Vector3.UP).normalized()
			var after := game.stage.tangent_at(location + 3.0).slide(Vector3.UP).normalized()
			var curvature := before.angle_to(after) / 6.0
			var corner_speed := sqrt(3.7 / maxf(curvature, 0.002))
			desired_speed = minf(desired_speed, sqrt(corner_speed * corner_speed + 2.0 * 3.2 * offset))
		desired_speed = minf(desired_speed, lerpf(27.0, 8.0, smoothstep(2.8, 5.0, projection.y)))
		_movement(clampf((desired_speed - speed) * 0.30, 0.0, 1.0),
			clampf((speed - desired_speed - 0.35) * 0.30, 0.0, 1.0), steer)
		await physics_frame
		top_speed = maxf(top_speed, game.car.speed_kph)
		largest_road_offset = maxf(largest_road_offset, projection.y)
		wet_ticks += int(game.car.in_water)
		if game.car.is_on_floor():
			air_ticks = 0
			intentional_jump = false
		else:
			if air_ticks == 0:
				for feature in game.stage.features:
					if feature.kind == "jump" and absf(projection.x - float(feature.distance)) <= float(feature.span):
						intentional_jump = true
						break
			air_ticks += 1
			if intentional_jump:
				longest_jump = maxi(longest_jump, air_ticks)
			else:
				worst_contact_gap = maxi(worst_contact_gap, air_ticks)
		if not screenshot_taken and projection.x > 230.0 and not capture_dir.is_empty():
			screenshot_taken = true
			_check_running_headlights("Headlights and HUD indicator are active in the race capture")
			await _capture("race")
	_movement(0.0, 0.0, 0.0)


func _check_running_headlights(label: String) -> void:
	var beams := game.car._model._headlight_beams
	_check(game.car.headlights_on and game.hud.headlights and beams.size() == 2
		and beams[0].is_visible_in_tree() and beams[1].is_visible_in_tree(), label)


func _movement(throttle: float, brake: float, steer: float) -> void:
	_axis(&"throttle", throttle)
	_axis(&"brake", brake)
	_axis(&"steer_left", -steer)
	_axis(&"steer_right", steer)


func _axis(action: StringName, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)


func _joy_button(code: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = pressed
		Input.parse_input_event(event)


func _click(position: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _process_update() -> void:
	# The signal precedes _process, so the second emission marks a completed update.
	await process_frame
	await process_frame


func _capture(name: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(capture_dir.path_join(name + ".png")) == OK, "Captured " + name)
	last_frame_usec = 0


func _sample_render_time() -> void:
	if not measure_drive or game.phase != Rally.Phase.RACING:
		last_frame_usec = 0
		return
	var now := Time.get_ticks_usec()
	if last_frame_usec != 0:
		frame_times.append((now - last_frame_usec) / 1000.0)
	last_frame_usec = now


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		printerr("FAIL  " + label)
