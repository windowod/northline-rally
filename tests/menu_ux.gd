extends "res://tests/smoke.gd"

const Stage := preload("res://scripts/rally_stage.gd")
var prefix: String


func _run() -> void:
	prefix = OS.get_temp_dir().path_join("northline-menu-ux-%d" % OS.get_process_id())
	await _open_game()
	await _check_launch_setup()
	await _check_restored_setup()
	await _check_records_and_results()
	for suffix in [".times.cfg", ".arcade.cfg", ".settings.cfg"]:
		var path: String = prefix + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("Menu UX test failures: %d" % failures)
	game._quit_game(1 if failures else 0)


func _open_game() -> void:
	game = MAIN.instantiate()
	game.record_path = prefix + ".times.cfg"
	game.arcade_records_path = prefix + ".arcade.cfg"
	game.settings_path = prefix + ".settings.cfg"
	root.add_child(game)
	await _frames(4)
	await _process_update()


func _check_launch_setup() -> void:
	_check(game.phase == Rally.Phase.MENU and not game.arcade_mode and game.stage_index == 0,
		"A new player sees the default Time Attack setup")
	var summaries: Array = game.hud._display.stage_summaries
	_check(summaries.size() == Stage.STAGE_IDS.size(), "All stage previews are available before building every scene")
	for index in summaries.size():
		_check(summaries[index].points.size() >= 2 and summaries[index].length > 0.0,
			"Stage %d preview has real route geometry and distance" % (index + 1))
		var action := StringName("stage_%d" % index)
		_check(game.hud.buttons.has(action) and game.hud.buttons[action].visible,
			"Stage %d is directly selectable" % (index + 1))
	game.hud.buttons[&"stage_4"].pressed.emit()
	_check(game.hud._display.stage_index == 4, "Direct selection updates the intended stage immediately")
	game.hud.buttons[&"mode_arcade"].pressed.emit()
	_check(game.phase == Rally.Phase.MENU and game.hud._display.arcade_mode,
		"The mode selector changes mode while leaving Start as a separate action")
	_key(KEY_V)
	await _process_update()
	game.hud.buttons[&"garage_car_1"].pressed.emit()
	game.hud.buttons[&"garage_confirm"].pressed.emit()
	_check(game.car.vehicle == Rally.Car.Vehicle.NORTHLINE and game.phase == Rally.Phase.MENU,
		"Garage selection applies Northline and returns to the same setup")
	_key(KEY_F1)
	await _process_update()
	game.hud.buttons[&"tab_screen"].pressed.emit()
	_check(game.hud.buttons[&"hud_minimal"].visible, "Screen settings offer a minimal HUD option")
	game.hud.buttons[&"hud_minimal"].pressed.emit()
	_check(not game.hud._display.full_hud, "Minimal HUD is an accessible persisted preference")
	_key(KEY_ESCAPE)
	await _process_update()
	await _await_stage(4)
	_check(game.hud._display.arcade_mode and game.hud._display.stage_index == 4,
		"Settings preserves the selected stage and mode")


func _check_restored_setup() -> void:
	game.queue_free()
	await _process_update()
	await _open_game()
	_check(game.stage_index == 4 and game.arcade_mode and game.car.vehicle == Rally.Car.Vehicle.NORTHLINE
		and not game.hud._display.full_hud, "Stage, car, mode and HUD survive a fresh game instance")
	_key(KEY_ENTER)
	await _frames(4)
	_check(game.phase == Rally.Phase.COUNTDOWN and game.arcade_mode and is_equal_approx(game.arcade_remaining, 60.0),
		"Enter immediately starts the restored Arcade selection")
	game._command(&"menu")
	await _process_update()


func _check_records_and_results() -> void:
	game.hud.buttons[&"records"].pressed.emit()
	game._command(&"records_time")
	game._command(&"stage_0")
	_check(game.phase == Rally.Phase.RECORDS and game.hud._display.stage_index == 0
		and not game.hud._display.records_arcade, "Records can switch independently to Time Attack and a different stage")
	_joy_button(JOY_BUTTON_B)
	await _process_update()
	_check(game.phase == Rally.Phase.MENU and game.hud._display.stage_index == 4 and game.arcade_mode,
		"Leaving records restores the race setup")
	game.hud.buttons[&"records"].pressed.emit()
	game.hud.buttons[&"records_time"].pressed.emit()
	game.hud.buttons[&"stage_0"].pressed.emit()
	game.hud.buttons[&"records_start"].pressed.emit()
	await _await_stage(0)
	await _process_update()
	await _frames(185)
	_check(game.phase == Rally.Phase.RACING and not game.arcade_mode, "Records' Start launches the chosen stage and Time Attack mode")
	for index in game.gates.size():
		game.elapsed = (index + 1) * 12.0
		game._place_car(game.gates[index] - 0.3)
		game.car.global_position = game.stage.sample_at(game.gates[index] + 0.3)
		game._update_stage(1.0 / 60.0)
	game._update_hud()
	_check(game.phase == Rally.Phase.FINISHED and game.new_record, "A valid finish saves a Time Attack record")
	_check(game.hud._display.run_splits.size() == game.gates.size()
		and is_equal_approx(game.hud._display.run_splits[-1], 60.0),
		"Finish displays the actual cumulative checkpoint and finish times")
	game.hud.buttons[&"next_stage"].pressed.emit()
	await _await_stage(1)
	_check(game.stage_index == 1 and not game.arcade_mode and game.car.vehicle == Rally.Car.Vehicle.NORTHLINE,
		"Next stage advances the course and retains mode and car")


func _await_stage(index: int) -> void:
	var deadline := Time.get_ticks_msec() + 30000
	while game.stage_index != index and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(game.stage_index == index, "Stage %d preparation completes" % (index + 1))
