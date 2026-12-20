extends "res://tests/smoke.gd"

const Records := preload("res://scripts/rally_arcade_records.gd")
const TimeRecords := preload("res://scripts/rally_time_records.gd")
const Stage := preload("res://scripts/rally_stage.gd")
var prefix: String


func _run() -> void:
	prefix = OS.get_temp_dir().path_join("northline-arcade-test-%d" % OS.get_process_id())
	await _open_game()
	await _check_names_and_navigation()
	await _check_arcade_rules()
	_check_stage_bonuses()
	_check_rankings()
	_check_record_vehicle_names()
	await _check_records_screen()
	await _check_reload()
	await _check_reduced_last_bonuses()
	for extension in [".time.cfg", ".arcade.cfg", ".settings.cfg"]:
		if FileAccess.file_exists(prefix + extension):
			DirAccess.remove_absolute(prefix + extension)
	print("Arcade test failures: %d" % failures)
	game._quit_game(1 if failures else 0)


func _open_game() -> void:
	game = MAIN.instantiate()
	game.record_path = prefix + ".time.cfg"
	game.arcade_records_path = prefix + ".arcade.cfg"
	game.settings_path = prefix + ".settings.cfg"
	root.add_child(game)
	await _frames(4)
	await _process_update()


func _check_names_and_navigation() -> void:
	_check(game.effective_player_name() == "Player", "Blank name defaults to English Player")
	_check(game.hud.buttons[&"mode_arcade"].visible and game.hud.buttons[&"records"].visible, "Main menu offers an Arcade mode selector and records")
	_key(KEY_F1)
	await _process_update()
	game._command(&"interface_ru")
	_check(game.effective_player_name() == "Игрок", "Blank name follows the Russian interface")
	game.hud.buttons[&"tab_player"].pressed.emit()
	game.hud.buttons[&"edit_name"].pressed.emit()
	await _process_update()
	var muted := game.sound.muted
	for character in "Маша M":
		_type_character(character)
	await _process_update()
	_check(game.hud.name_field.text == "Маша M" and game.sound.muted == muted,
		"Unicode keyboard input supports Latin and Cyrillic including M without muting")
	_key(KEY_ENTER)
	await _process_update()
	_check(game.player_name == "Маша M", "Enter saves the edited player name")
	game.hud.buttons[&"edit_name"].pressed.emit()
	await _process_update()
	_joy(JOY_BUTTON_Y) # Latin from the Russian default.
	_joy(JOY_BUTTON_A)
	_joy(JOY_BUTTON_RIGHT_SHOULDER) # Lowercase.
	_joy(JOY_BUTTON_DPAD_RIGHT)
	_joy(JOY_BUTTON_A)
	_joy(JOY_BUTTON_X)
	_joy(JOY_BUTTON_START)
	await _process_update()
	_check(game.player_name == "Маша MA", "Gamepad selects letters, changes case, deletes and saves")
	game.hud.buttons[&"edit_name"].pressed.emit()
	game.hud.name_field.text = "Discarded"
	_joy(JOY_BUTTON_B)
	await _process_update()
	_check(game.player_name == "Маша MA", "Gamepad Back cancels edits consistently")
	game.hud.buttons[&"edit_name"].pressed.emit()
	game.hud.name_field.text = "Discarded"
	_key(KEY_ESCAPE)
	await _process_update()
	_check(game.player_name == "Маша MA", "Escape cancels name edits")
	game._command(&"interface_en")
	_key(KEY_F1)
	await _process_update()
	_check(game.phase == Rally.Phase.MENU, "Settings returns to main menu")


func _check_arcade_rules() -> void:
	game.hud.buttons[&"mode_arcade"].grab_focus()
	_key(KEY_ENTER)
	await _process_update()
	_check(game.phase == Rally.Phase.MENU and game.arcade_mode, "Selecting Arcade changes mode without launching")
	game.hud.buttons[&"primary"].grab_focus()
	_key(KEY_ENTER)
	await _frames(4)
	_check(game.arcade_mode and game.phase == Rally.Phase.COUNTDOWN and is_equal_approx(game.arcade_remaining, 60.0),
		"Keyboard selects the separate arcade countdown with 60 seconds banked")
	_key(KEY_ESCAPE)
	await _frames(3)
	var count := game.countdown
	await _frames(10)
	_check(game.phase == Rally.Phase.PAUSED and is_equal_approx(game.countdown, count) and is_equal_approx(game.arcade_remaining, 60.0),
		"Pausing the countdown freezes both clocks")
	_key(KEY_ESCAPE)
	await _frames(185)
	_check(game.phase == Rally.Phase.RACING and game.arcade_remaining < 60.0 and game.arcade_remaining > 59.0,
		"Arcade timer begins decreasing only after the countdown")
	_key(KEY_ESCAPE)
	await _frames(3)
	var before := game.arcade_remaining
	await _frames(30)
	_check(is_equal_approx(game.arcade_remaining, before), "Pause freezes remaining arcade time")
	_key(KEY_ESCAPE)
	await _frames(3)
	before = game.arcade_remaining
	game._recover()
	_check(is_equal_approx(game.arcade_remaining, before - 3.0) and game.penalty == 3.0, "Manual recovery subtracts exactly 3 seconds")
	var first_gate := game.gates[0]
	game.car.global_position = game.stage.sample_at(first_gate + 1.0)
	game._update_stage(1.0 / 60.0)
	_check(game.next_gate == 0 and game.arcade_distance < 5.0, "A teleport cannot grant score or a checkpoint")
	before = game.arcade_remaining
	game._update_stage(2.1)
	_check(game.penalty == 6.0 and is_equal_approx(game.arcade_remaining, before - 3.0), "Automatic recovery incurs the identical penalty")
	before = game.arcade_remaining
	_cross_gate(first_gate)
	_check(game.next_gate == 1 and is_equal_approx(game.arcade_remaining, before + 10.0), "A valid intermediate gate adds ten seconds")
	var scored := game.arcade_distance
	before = game.arcade_remaining
	_cross_gate(first_gate)
	_check(game.next_gate == 1 and is_equal_approx(game.arcade_remaining, before), "Recrossing the same gate cannot earn another bonus")
	game._place_car(game.gates[1] + 20.0)
	game._update_stage(1.0 / 60.0)
	_check(is_equal_approx(game.arcade_distance, scored), "Driving beyond a missed gate cannot increase the score")
	game._command(&"pause")
	await _process_update()
	var paused_time := game.arcade_remaining
	_key(KEY_F1)
	await _process_update()
	_check(game.phase == Rally.Phase.SETTINGS and is_equal_approx(game.arcade_remaining, paused_time), "Settings can be opened from a paused run")
	game.hud.buttons[&"tab_player"].pressed.emit()
	game.hud.buttons[&"edit_name"].pressed.emit()
	game.hud.name_field.text = "New Name"
	_key(KEY_ENTER)
	await _process_update()
	_key(KEY_F1)
	await _process_update()
	_check(game.phase == Rally.Phase.PAUSED and is_equal_approx(game.arcade_remaining, paused_time), "Name can be changed mid-run while the timer stays frozen")
	game._command(&"primary")
	game.arcade_remaining = 0.01
	await _frames(3)
	_check(game.phase == Rally.Phase.FINISHED and game.arcade_remaining == 0.0 and not game.arcade_finished,
		"Timeout ends the arcade run and locks the result")
	_check(game.arcade_result.name == "Маша MA" and game.arcade_result.checkpoints == 1 and game.arcade_result.remaining_ms == 0,
		"Result keeps the run-start name, distance, checkpoint count and zero remaining time")
	_check(game.arcade_rank == 0 and game.hud._display.arcade_rank == 0 and game.hud.buttons[&"primary"].visible,
		"Result screen highlights the current top-ten entry and offers retry")
	_check(not FileAccess.file_exists(game.record_path), "Arcade results leave the Time Attack record file untouched")
	game._command(&"primary")
	await _frames(185)
	_check(game.arcade_mode and game.next_gate == 0 and game.arcade_distance < 2.0 and game.penalty == 0.0,
		"Retry preserves mode and resets all run-specific counters")
	for index in game.gates.size():
		_cross_gate(game.gates[index])
	_check(game.phase == Rally.Phase.FINISHED and game.arcade_finished and game.arcade_result.checkpoints == 4,
		"Crossing all four checkpoints and finish ends the run successfully")
	_check(game.arcade_result.remaining_ms > 0 and game.arcade_result.name == "New Name" and game.arcade_rank == 0,
		"Finish retains remaining time, ranks ahead of partial runs and snapshots the renamed player")
	game._command(&"menu")
	await _process_update()
	_check(game.arcade_mode, "Returning to the menu remembers Arcade")
	game.hud.buttons[&"mode_time"].pressed.emit()
	game.hud.buttons[&"primary"].pressed.emit()
	await _frames(185)
	_check(not game.arcade_mode and game.phase == Rally.Phase.RACING, "The primary button starts the newly selected Time Attack mode")
	game._command(&"menu")
	await _process_update()


func _cross_gate(distance: float) -> void:
	game._place_car(distance - 0.3)
	game.car.global_position = game.stage.sample_at(distance + 0.3)
	game._update_stage(1.0 / 60.0)


func _check_stage_bonuses() -> void:
	var expected := [[10.0, 10.0, 10.0, 10.0], [30.0, 30.0, 30.0, 30.0],
		[40.0, 40.0, 40.0, 35.0], [40.0, 40.0, 40.0, 25.0], [35.0, 35.0, 35.0, 35.0]]
	for index in expected.size():
		for checkpoint_index in expected[index].size():
			_check(game.arcade_checkpoint_bonus(index, checkpoint_index) == expected[index][checkpoint_index],
				"Stage %d has the calibrated bonus at checkpoint %d" % [index + 1, checkpoint_index + 1])


func _check_rankings() -> void:
	var stage_id: String = Stage.STAGE_IDS[1]
	for index in 12:
		game.arcade_records.submit(stage_id, _row("Driver %d" % index, 100 + index, 1, 0))
	game.arcade_records.submit(stage_id, _row("Checkpoint tie", 111, 2, 0))
	game.arcade_records.submit(stage_id, _row("Time tie", 111, 2, 1000))
	game.arcade_records.submit(stage_id, _row("Distance priority", 112, 0, 0))
	var rows := game.arcade_records.results(stage_id)
	_check(rows.size() == 10 and rows[0].name == "Distance priority" and rows[1].name == "Time tie" and rows[2].name == "Checkpoint tie" and rows[3].name == "Driver 11" and rows[9].distance == 105,
		"Ranking trims to ten and sorts by distance, then checkpoints, then remaining time")
	_check(game.arcade_records.submit(stage_id, _row("Below top ten", 1, 4, 9000)) == -1,
		"A result outside the top ten receives no rank")
	_check(game.arcade_records.results(Stage.STAGE_IDS[0]).size() == 2 and game.arcade_records.results(Stage.STAGE_IDS[2]).is_empty(),
		"Arcade tables are independent by stage")


func _check_record_vehicle_names() -> void:
	# Historical on-disk aliases, including the earlier full-length display names.
	var aliases := ["LANCIA DELTA HF INTEGRALE EVO 2", "LANZIA DELTRA HF", "deltra hf",
		"LANCERRA EVO VI", "MITSUBARA LANCERRA EVO VI", " ESCORA RS ", "FORDE ESCORA RS",
		"NORTHLINE COUPÉ", "Unknown vehicle"]
	var expected := ["NORTHLINE R04", "NORTHLINE R04", "NORTHLINE R04",
		"NORTHLINE S03", "NORTHLINE S03", "NORTHLINE H05", "NORTHLINE H05",
		"NORTHLINE COUPÉ", ""]
	var arcade_rows: Array[Dictionary] = []
	var time_rows: Array[Dictionary] = []
	for index in aliases.size():
		arcade_rows.append({"name": str(index), "car": aliases[index], "date": "2026-12-20",
			"distance": 100 - index, "checkpoints": 1, "remaining_ms": 4000})
		time_rows.append({"name": str(index), "car": aliases[index], "date": "2026-12-20",
			"time": 70.0 + index, "penalty": 3.0})
	var config := ConfigFile.new()
	config.set_value("test", "results", arcade_rows)
	config.set_value("test", "time_results", time_rows)
	var path := prefix + ".vehicle-names.cfg"
	_check(config.save(path) == OK, "Save fixtures in the historical record format")
	var arcade := Records.new(path)
	var migrated_arcade := arcade.results("test")
	var migrated_time := TimeRecords.results(config, "test", 0.0, {}, 5)
	var all_match := migrated_arcade.size() == expected.size() and migrated_time.size() == expected.size()
	if all_match:
		for index in expected.size():
			all_match = all_match and migrated_arcade[index].car == expected[index] \
				and migrated_arcade[index].distance == 100 - index and migrated_time[index].car == expected[index] \
				and migrated_time[index].time == 70.0 + index and migrated_time[index].penalty == 3.0
	_check(all_match, "Both record tables migrate known vehicle names and preserve scores")
	arcade.submit("test", arcade_rows[0])
	TimeRecords.submit(migrated_time, time_rows[0])
	_check(arcade.results("test")[1].car == expected[0] and migrated_time[1].car == expected[0],
		"Record submissions normalize historical names as well")
	DirAccess.remove_absolute(path)


func _check_records_screen() -> void:
	game._command(&"records")
	game._command(&"records_arcade")
	await _process_update()
	_check(game.phase == Rally.Phase.RECORDS and game.hud._display.arcade_rows.size() == 2, "Menu records opens the selected stage's results")
	for stage_index in range(1, Stage.STAGE_IDS.size()):
		game.hud.buttons[StringName("stage_%d" % stage_index)].pressed.emit()
		await _process_update()
		_check(game.hud._stage_index == stage_index and game.hud._display.arcade_rows.size() == (10 if stage_index == 1 else 0)
			and game.hud._display.arcade_checkpoint_bonus == game.arcade_checkpoint_bonus(stage_index)
			and game.hud._display.arcade_last_checkpoint_bonus == game.arcade_checkpoint_bonus(stage_index, 3),
			"Records screen switches independently to stage %d" % (stage_index + 1))
	_joy(JOY_BUTTON_B)
	await _process_update()
	_check(game.phase == Rally.Phase.MENU and game.stage_index == 0, "Gamepad Back exits records without changing the selected race stage")


func _check_reload() -> void:
	game.queue_free()
	await _process_update()
	await _open_game()
	_check(game.player_name == "New Name" and game.arcade_records.results(Stage.STAGE_IDS[0])[1].name == "Маша MA",
		"Name and historical records survive a new game instance")
	var rows := game.arcade_records.results(Stage.STAGE_IDS[1])
	_check(rows.size() == 10 and rows[0].name == "Distance priority", "The second stage's sorted top ten is restored from disk")


func _check_reduced_last_bonuses() -> void:
	for stage_index in [2, 3]:
		var last_bonus := 35 if stage_index == 2 else 25
		game._select_stage(stage_index)
		var deadline := Time.get_ticks_msec() + 30000
		while game.stage_index != stage_index and Time.get_ticks_msec() < deadline:
			await process_frame
		if game.stage_index != stage_index:
			_check(false, "Reduced-bonus stage loads")
			return
		await _process_update()
		game.hud.buttons[&"mode_arcade"].pressed.emit()
		_check(game.hud._mode_description().contains("+40×3 / +%d s" % last_bonus),
			"Menu shows the reduced last bonus for stage %d" % (stage_index + 1))
		game._command(&"settings")
		game._command(&"interface_ru")
		game._command(&"back")
		await _process_update()
		_check(game.hud._mode_description().contains("+40×3 / +%d с" % last_bonus),
			"Russian menu shows the same bonus schedule")
		game._command(&"settings")
		game._command(&"interface_en")
		game._command(&"back")
		game.hud.buttons[&"primary"].pressed.emit()
		await _frames(185)
		for checkpoint_index in 4:
			var before := game.arcade_remaining
			_cross_gate(game.gates[checkpoint_index])
			var expected_bonus := last_bonus if checkpoint_index == 3 else 40
			_check(game.next_gate == checkpoint_index + 1 and is_equal_approx(game.arcade_remaining, before + expected_bonus),
				"Stage %d checkpoint %d awards %d seconds" % [stage_index + 1, checkpoint_index + 1, expected_bonus])
			_check(game.alert.contains("+%d S" % expected_bonus), "Checkpoint notice shows the awarded time")
		game._update_hud()
		_check(game.hud._display.checkpoint == 4 and game.hud._display.arcade_last_checkpoint_bonus == last_bonus,
			"HUD reflects the final checkpoint and reduced bonus")
		var before_finish := game.arcade_remaining
		_cross_gate(game.gates[4])
		_check(game.arcade_finished and is_equal_approx(game.arcade_remaining, before_finish)
			and game.arcade_result.remaining_ms == roundi(before_finish * 1000.0),
			"Finish adds no time and saves the actual remaining time")
		game._go_to_menu()
		await _process_update()


func _row(player: String, metres: int, checkpoints: int, remaining_ms: int) -> Dictionary:
	return {"name": player, "car": "Test car", "date": "2026-12-20", "distance": metres, "checkpoints": checkpoints, "remaining_ms": remaining_ms}


func _type_character(character: String) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.unicode = character.unicode_at(0)
	event.keycode = KEY_M if character == "M" else 0
	event.physical_keycode = KEY_M if character == "M" else 0
	root.push_input(event, true)


func _joy(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		root.push_input(event, true)
