extends "res://tests/smoke.gd"

var test_record_path := ""
var test_settings_path := ""


func _run() -> void:
	var prefix := OS.get_temp_dir().path_join("northline-settings-test-%d" % OS.get_process_id())
	test_record_path = prefix + "-record.cfg"
	test_settings_path = prefix + "-preferences.cfg"
	await _open_test_game()
	_check(game.phase == Rally.Phase.MENU, "Starts from the main menu")
	_check(game.interface_language == "en" and game.codriver_language == "en"
		and game.sound.codriver_language == "en", "Both languages default independently to English")
	_check(game.hud.buttons[&"settings"].visible and "SETTINGS" in game.hud.buttons[&"settings"].text,
		"English menu offers a separate Settings button")
	_check_layouts("English title")
	await _capture("title-en")
	_key(KEY_F1)
	await _process_update()
	_check(game.phase == Rally.Phase.SETTINGS and not game.car.drive_enabled,
		"F1 opens Settings without starting the car")
	_check_layouts("English settings")
	await _capture("settings-en")
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	await _process_update()
	_check(game.interface_language == "ru" and game.codriver_language == "en"
		and game.sound.codriver_language == "en", "Keyboard changes interface independently from voice")
	_check("НАЗАД" in game.hud.buttons[&"back"].text, "Settings immediately switches to Russian")
	_check_layouts("Russian settings")
	await _capture("settings-ru")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	await _process_update()
	_check(game.interface_language == "ru" and game.codriver_language == "ru"
		and game.sound.codriver_language == "ru", "Keyboard chooses Russian voice without altering interface")
	var focused := game.hud._settings_focus_index()
	_key(KEY_M)
	await _process_update()
	_check(game.sound.muted and game.hud._settings_focus_index() == focused, "M mutes in Settings and preserves focus")
	_key(KEY_M)
	await _process_update()
	_check(not game.sound.muted, "M unmutes in Settings")
	var vehicle := game.car.vehicle
	var bumper := game.bumper_camera
	var lamps := game.car.headlights_on
	for key in [KEY_R, KEY_C, KEY_V, KEY_H, KEY_BACKSPACE, KEY_W]:
		_key(key)
	await _process_update()
	_check(game.phase == Rally.Phase.SETTINGS and game.car.vehicle == vehicle and game.bumper_camera == bumper
		and game.car.headlights_on == lamps and not game.car.drive_enabled, "Driving shortcuts cannot affect the rally from Settings")
	_key(KEY_TAB)
	_key(KEY_ENTER)
	await _process_update()
	_check(game.phase == Rally.Phase.MENU and "НАЧАТЬ ЗАЕЗД" in game.hud.buttons[&"primary"].text,
		"Tab and Enter return to the translated main menu")
	_check_layouts("Russian title")
	await _capture("title-ru")
	_key(KEY_V)
	await _process_update()
	_check(game.phase == Rally.Phase.GARAGE and "ВЫБРАТЬ АВТО" in game.hud.buttons[&"garage_confirm"].text,
		"Garage uses the selected interface language")
	_check_layouts("Russian garage")
	await _capture("garage-ru")
	_key(KEY_ESCAPE)
	await _process_update()
	_check(game.phase == Rally.Phase.MENU and game.car.vehicle == vehicle, "Escape cancels the garage selection")
	if DisplayServer.get_name() != "headless":
		_click(game.hud.buttons[&"settings"].get_global_rect().get_center())
	else:
		game.hud.buttons[&"settings"].pressed.emit()
	await _process_update()
	_check(game.phase == Rally.Phase.SETTINGS, "Settings button opens the menu")
	if DisplayServer.get_name() != "headless":
		_click(game.hud.buttons[&"codriver_en"].get_global_rect().get_center())
	else:
		game.hud.buttons[&"codriver_en"].pressed.emit()
	await _process_update()
	_check(game.interface_language == "ru" and game.sound.codriver_language == "en",
		"Selecting English voice keeps the Russian interface")
	_key(KEY_ESCAPE)
	await _process_update()
	_check(game.phase == Rally.Phase.MENU, "Escape closes Settings")
	var saved := ConfigFile.new()
	_check(saved.load(test_settings_path) == OK and saved.get_value("language", "interface", "") == "ru"
		and saved.get_value("language", "codriver", "") == "en", "They persist as separate fields to the settings file")
	_check(not FileAccess.file_exists(test_record_path), "Changing settings does not create or overwrite a record")
	await _close_test_game()
	await _open_test_game()
	_check(game.interface_language == "ru" and game.codriver_language == "en"
		and game.sound.codriver_language == "en" and "НАЧАТЬ ЗАЕЗД" in game.hud.buttons[&"primary"].text,
		"A new game instance restores both independent settings")
	_key(KEY_ENTER)
	await _frames(185)
	_key(KEY_BACKSPACE)
	await _frames(2)
	_check("ВОЗВРАТ НА ТРАССУ" in game._hud_notice(), "Recovery notices use the configured Russian interface")
	_key(KEY_ESCAPE)
	await _frames(3)
	await _process_update()
	_check(game.phase == Rally.Phase.PAUSED and game.hud.buttons[&"primary"].text == "ПРОДОЛЖИТЬ",
		"Russian pause screen uses Russian controls")
	await _capture("pause-ru")
	await _close_test_game()
	saved.set_value("language", "interface", 99)
	saved.set_value("language", "codriver", "invalid")
	_check(saved.save(test_settings_path) == OK, "Create a settings file with unsupported languages")
	await _open_test_game()
	_check(game.interface_language == "en" and game.codriver_language == "en",
		"Unsupported saved languages fall back to English")
	_key(KEY_F1)
	await _process_update()
	game.hud.buttons[&"codriver_ru"].pressed.emit()
	await _process_update()
	_check(game.interface_language == "en" and game.sound.codriver_language == "ru",
		"English interface also supports a Russian co-driver")
	_key(KEY_ESCAPE)
	await _process_update()
	_key(KEY_ENTER)
	await _frames(185)
	_key(KEY_BACKSPACE)
	await _frames(2)
	_check("RECOVERED TO ROAD" in game._hud_notice(), "Recovery notices use the configured English interface")
	_key(KEY_ESCAPE)
	await _frames(3)
	await _process_update()
	_check(game.hud.buttons[&"primary"].text == "RESUME", "English pause screen uses English controls")
	await _capture("pause-en")
	DirAccess.remove_absolute(test_settings_path)
	print("Settings test failures: %d" % failures)
	game._quit_game(1 if failures else 0)


func _open_test_game() -> void:
	game = MAIN.instantiate()
	game.record_path = test_record_path
	game.settings_path = test_settings_path
	root.add_child(game)
	await _frames(4)
	await _process_update()


func _close_test_game() -> void:
	game.queue_free()
	await _process_update()


func _check_layouts(label: String) -> void:
	var original_size := game.hud.size
	for dimensions in [Vector2(800, 450), Vector2(1280, 720), Vector2(1920, 1080), Vector2(800, 1000)]:
		game.hud.size = dimensions
		game.hud._layout_buttons()
		var bounds := Rect2(Vector2.ZERO, game.hud.size)
		var occupied: Array[Rect2] = []
		var valid := true
		for button: Button in game.hud.buttons.values():
			if not button.visible:
				continue
			var rect := button.get_rect()
			valid = valid and bounds.encloses(rect) and rect.size.x >= button.get_combined_minimum_size().x
			for previous in occupied:
				valid = valid and not rect.intersects(previous)
			occupied.append(rect)
		_check(valid, "%s fits %.0fx%.0f without overlapping buttons" % [label, dimensions.x, dimensions.y])
	game.hud.size = original_size
	game.hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.hud._layout_buttons()
