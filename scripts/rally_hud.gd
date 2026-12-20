extends Control

signal command(action: StringName)
signal player_name_changed(value: String)
signal ui_cue(kind: String)

const COVER := preload("res://assets/high-pass-cover.jpg")
const Catalog := preload("res://scripts/vehicles/vehicle_catalog.gd")
const VehicleSpec := preload("res://scripts/vehicles/vehicle_spec.gd")
const Showroom := preload("res://scripts/rally_showroom.gd")
const INK := Color("#202322")
const PAPER := Color("#f4f0de")
const SUBTLE := Color("#c2c3b8")
const GOLD := Color("#f7d451")
const HAIRLINE := Color(0.92, 0.95, 0.88, 0.22)
const PANEL := Color(0.09, 0.10, 0.10, 0.94)
const GHOST_CYAN := Color("#a3dce1")
const UI_HEIGHT := 720.0
const SETTINGS_TABS: Array[StringName] = [&"tab_language", &"tab_screen", &"tab_controls", &"tab_player"]
const LANGUAGE_BUTTONS: Array[StringName] = [&"interface_en", &"interface_ru", &"codriver_en", &"codriver_ru", &"back"]
const SCREEN_BUTTONS: Array[StringName] = [&"screen_fullscreen", &"screen_windowed", &"resolution_prev", &"resolution_next", &"hud_full", &"hud_minimal", &"back"]
const CONTROLS_BUTTONS: Array[StringName] = [&"input_keyboard", &"input_gamepad", &"back"]
const GAMEPAD_BUTTONS: Array[StringName] = [&"input_keyboard", &"input_gamepad", &"vibration", &"back"]
const PLAYER_BUTTONS: Array[StringName] = [&"edit_name", &"back"]
const MENU_BUTTONS: Array[StringName] = [&"primary", &"mode_time", &"mode_arcade", &"vehicle", &"stage_0", &"stage_1", &"stage_2", &"stage_3", &"stage_4", &"records", &"settings", &"quit"]
const STAGE_IDS := ["high_pass", "pine_ridge", "slate_gorge", "clearwater_basin", "summit_run"]
const NAME_COLUMNS := 12
const NAME_CELL := Vector2(58, 36)

enum Phase { MENU, COUNTDOWN, RACING, PAUSED, FINISHED, SETTINGS, RECORDS, GARAGE }

class DisplayState:
	var phase := Phase.MENU
	var interface_language := "en"
	var codriver_language := "en"
	var total_time := 0.0
	var best_time := 0.0
	var penalty := 0.0
	var new_record := false
	var countdown_number := 3
	var show_start_signal := false
	var speed_kph := 0.0
	var gear := 1
	var stage_progress := 0.0
	var pace_note_level := 0
	var pace_note_is_left := false
	var pace_note_distance := 0.0
	var notice := ""
	var muted := false
	var headlights := false
	var has_ghost := false
	var ghost_time := 0.0
	var ghost_progress := 0.0
	var show_ghost_progress := false
	var has_split_delta := false
	var split_delta := 0.0
	var checkpoint := 0
	var stage_index := 0
	var stage_names: Array[String] = ["High Pass"]
	var stage_length := 0.0
	var stage_loading := false
	var pace_note_kind := ""
	var screen_mode := "windowed"
	var screen_resolution := Vector2i(1280, 720)
	var screen_resolutions: Array[Vector2i] = []
	var input_mode := "keyboard"
	var vibration_enabled := true
	var arcade_mode := false
	var arcade_remaining := 60.0
	var arcade_checkpoint_bonus := 10
	var arcade_last_checkpoint_bonus := 10
	var arcade_distance := 0
	var arcade_finished := false
	var arcade_player_name := ""
	var arcade_rank := -1
	var arcade_rows: Array[Dictionary] = []
	var player_name := ""
	var stage_summaries: Array[Dictionary] = []
	var records_arcade := false
	var full_hud := true
	var engine_rpm := 0.0
	var redline_rpm := 6200.0
	var run_splits := PackedFloat32Array()
	var previous_best := 0.0
	var gates := PackedFloat32Array()
	var checkpoint_bonus := 0
	var comparison_splits := PackedFloat32Array()
	var comparison_time := 0.0
	var arcade_result: Dictionary = {}
	var previous_arcade_result: Dictionary = {}
	var time_attack_rows: Array[Dictionary] = []
	var time_rank := -1
	var remaining_distance := 0.0

var _display: DisplayState
var _phase := -1
var _muted := false
var _interface_language := "en"
var _codriver_language := "en"
var _stage_index := 0
var _stage_loading := false
var _screen_mode := "windowed"
var _screen_resolution := Vector2i.ZERO
var _input_mode := "keyboard"
var _vibration_enabled := true
var _settings_tab := 0
var _arcade_mode := false
var _player_name := ""
var _editing_name := false
var _name_russian := false
var _name_lowercase := false
var _name_selected := 0
var name_field: LineEdit
var _stick_navigation := Vector2i.ZERO
var headlights := false
var vehicle_name := ""
var vehicle_credit := ""
var garage_spec: VehicleSpec
var garage_applied_id := -1
var showroom: Showroom
var title_font: Font
var normal_font: Font
var bold_font: Font
var mono_font: Font
var dimmer: GradientTexture2D
var route := PackedVector2Array()
var route_distances := PackedFloat32Array()
var route_length := 1.0
var buttons: Dictionary[StringName, Button] = {}
var _stage_images: Array[Texture2D] = []
var _car_images: Dictionary[int, Texture2D] = {}
var _card_routes: Array[PackedVector2Array] = []
var _card_heights: Array[PackedVector2Array] = []
var _saved_focus: Dictionary = {}
var _records_arcade := false
var _full_hud := true
var _checkpoint := 0
var _bonus_animation := 0.0
var _record_animation := 0.0
var _transition: ColorRect
var _transition_time := 0.0
var _background_from := -1
var _background_blend := 0.0
var _garage_preview := Rect2()
var _dragging := false
var _rotation_axis := 0.0
var _layout_in_progress := false



func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	normal_font = ThemeDB.fallback_font
	var bold := SystemFont.new()
	bold.font_names = PackedStringArray(["Arial", "Liberation Sans", "Noto Sans"])
	bold.font_weight = 700
	bold_font = bold
	var title := SystemFont.new()
	title.font_names = PackedStringArray(["DIN Condensed", "Arial Narrow", "Liberation Sans Narrow"])
	title.font_weight = 800
	title_font = title
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Menlo", "Consolas", "DejaVu Sans Mono"])
	mono_font = mono
	title_font = _optional_font("display", title_font)
	normal_font = _optional_font("regular", normal_font)
	bold_font = _optional_font("bold", bold_font)
	mono_font = _optional_font("mono", mono_font)
	for stage_id in STAGE_IDS:
		_stage_images.append(_optional_texture("res://assets/ui/stages/%s.jpg" % stage_id))
	for spec in Catalog.SPECS:
		_car_images[spec.id] = _optional_texture("res://assets/ui/cars/%d.png" % spec.id)

	var scrim := Gradient.new()
	scrim.offsets = PackedFloat32Array([0.0, 0.36, 0.68, 1.0])
	scrim.colors = PackedColorArray([
		Color(0.025, 0.034, 0.03, 0.94), Color(0.025, 0.034, 0.03, 0.83),
		Color(0.025, 0.034, 0.03, 0.13), Color(0.025, 0.034, 0.03, 0.0),
	])
	dimmer = GradientTexture2D.new()
	dimmer.gradient = scrim
	dimmer.width = 256
	dimmer.height = 2
	_create_button(&"primary", true)
	_create_button(&"arcade", false)
	for action: StringName in [&"mode_time", &"mode_arcade", &"records_time", &"records_arcade", &"records_start",
		&"hud_full", &"hud_minimal", &"next_stage"]:
		_create_button(action, action == &"records_start")
	for i in STAGE_IDS.size():
		_create_button(_stage_action(i), false)
	_create_button(&"records", false)
	_create_button(&"pause", false)
	_create_button(&"mute", false)
	_create_button(&"menu", false)
	_create_button(&"quit", false)
	_create_button(&"restart", false)
	_create_button(&"vehicle", false)
	_create_button(&"garage_confirm", true)
	for spec in Catalog.SPECS:
		_create_button(_garage_car_action(spec.id), false)
	_create_button(&"settings", false)
	for action: StringName in [&"interface_en", &"interface_ru", &"codriver_en", &"codriver_ru", &"back",
		&"screen_fullscreen", &"screen_windowed", &"resolution_prev", &"resolution_next",
		&"input_keyboard", &"input_gamepad", &"vibration", &"stage_prev", &"stage_next",
		&"edit_name", &"save_name", &"cancel_name"] + SETTINGS_TABS:
		_create_button(action, false)
	name_field = LineEdit.new()
	name_field.max_length = 24
	name_field.add_theme_font_override("font", normal_font)
	name_field.add_theme_color_override("font_color", PAPER)
	name_field.add_theme_stylebox_override("normal", _button_style(Color("#202a25")))
	name_field.hide()
	add_child(name_field)
	_transition = ColorRect.new()
	_transition.color = Color.TRANSPARENT
	_transition.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition.z_index = 100
	add_child(_transition)
	_transition.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition.hide()
	resized.connect(_layout_buttons)


func _create_button(action: StringName, primary: bool) -> void:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", bold_font)
	button.add_theme_color_override("font_color", INK if primary else PAPER)
	button.add_theme_color_override("font_hover_color", INK if primary else PAPER)
	button.add_theme_color_override("font_focus_color", INK if primary else PAPER)
	button.add_theme_color_override("font_pressed_color", INK if primary else GOLD)
	button.add_theme_stylebox_override("normal", _button_style(GOLD if primary else PANEL))
	button.add_theme_stylebox_override("hover", _button_style(
		Color("#fff09a") if primary else Color(0.15, 0.20, 0.17, 0.97)))
	button.add_theme_stylebox_override("pressed", _button_style(
		Color("#d4ad32") if primary else Color(0.08, 0.12, 0.10, 0.97)))
	var focus := _button_style(Color.TRANSPARENT)
	focus.border_color = Color("#ffffff")
	focus.set_border_width_all(3)
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(func() -> void: _press(action))
	button.focus_entered.connect(func() -> void:
		if not _layout_in_progress:
			_saved_focus[_phase] = action
			ui_cue.emit("move"))
	button.hide()
	buttons[action] = button
	add_child(button)


func _button_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(1)
	style.set_border_width_all(1)
	style.border_color = Color(0.96, 0.98, 0.88, 0.22)
	return style


func set_route(points: PackedVector3Array, metres: float) -> void:
	route_length = metres
	route.clear()
	route_distances.clear()
	if points.is_empty():
		queue_redraw()
		return
	# Keep the plan view oriented consistently with the world, including roads
	# that return south or traverse east/west between adjacent valleys.
	var bounds := Rect2(Vector2(points[0].x, points[0].z), Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(Vector2(point.x, point.z))
	var scale_to_fit := minf(132.0 / maxf(bounds.size.x, 1.0), 81.0 / maxf(bounds.size.y, 1.0))
	var cumulative := 0.0
	for i in points.size():
		if i > 0:
			cumulative += points[i].distance_to(points[i - 1])
		if i % 3 == 0 or i == points.size() - 1:
			route.append((Vector2(points[i].x, points[i].z) - bounds.get_center()) * scale_to_fit)
			route_distances.append(cumulative)
	queue_redraw()


func present(display: DisplayState) -> void:
	# The caller reuses the snapshot, so keep the last values that affect the layout.
	var phase_changed := _phase != display.phase
	if phase_changed and _phase >= 0 and display.phase in [Phase.MENU, Phase.SETTINGS, Phase.RECORDS, Phase.GARAGE, Phase.PAUSED, Phase.FINISHED]:
		_transition_time = 0.15
		_transition.color = Color(INK, 0.55)
		_transition.show()
	if not phase_changed and _phase in [Phase.MENU, Phase.RECORDS] and _stage_index != display.stage_index:
		_background_from = _stage_index
		_background_blend = 0.18
	if _card_routes.is_empty() and not display.stage_summaries.is_empty():
		_prepare_card_routes(display.stage_summaries)
	if phase_changed or display.checkpoint < _checkpoint:
		_bonus_animation = 0.0
	if display.phase == Phase.RACING and display.arcade_mode and display.checkpoint > _checkpoint and display.checkpoint_bonus > 0:
		_bonus_animation = 1.8
	if phase_changed and display.phase == Phase.FINISHED:
		_record_animation = 3.2 if display.new_record else 0.0
	_checkpoint = display.checkpoint
	var layout_changed := phase_changed or _muted != display.muted \
		or _interface_language != display.interface_language or _codriver_language != display.codriver_language \
		or _stage_index != display.stage_index or _stage_loading != display.stage_loading or _screen_mode != display.screen_mode \
		or _screen_resolution != display.screen_resolution or _input_mode != display.input_mode \
		or _vibration_enabled != display.vibration_enabled or _arcade_mode != display.arcade_mode \
		or _player_name != display.player_name or _records_arcade != display.records_arcade or _full_hud != display.full_hud
	var headlights_changed := headlights != display.headlights
	_display = display
	_phase = display.phase
	_muted = display.muted
	_interface_language = display.interface_language
	_codriver_language = display.codriver_language
	_stage_index = display.stage_index
	_stage_loading = display.stage_loading
	_screen_mode = display.screen_mode
	_screen_resolution = display.screen_resolution
	_input_mode = display.input_mode
	_vibration_enabled = display.vibration_enabled
	_arcade_mode = display.arcade_mode
	_records_arcade = display.records_arcade
	_full_hud = display.full_hud
	_player_name = display.player_name
	if phase_changed and _phase == Phase.SETTINGS:
		_settings_tab = 0
		_editing_name = false
	if phase_changed:
		if _phase in [Phase.MENU, Phase.PAUSED, Phase.FINISHED, Phase.SETTINGS, Phase.GARAGE]:
			_saved_focus.erase(_phase)
		_stick_navigation = Vector2i.ZERO
		_dragging = false
		_rotation_axis = 0.0
		if _phase != Phase.GARAGE and is_instance_valid(showroom):
			showroom.close()
	headlights = display.headlights
	if layout_changed:
		_layout_buttons()
	if layout_changed or headlights_changed or _phase in [Phase.COUNTDOWN, Phase.RACING, Phase.GARAGE, Phase.FINISHED, Phase.MENU, Phase.RECORDS]:
		queue_redraw()


func set_vehicle(model_name: String, credit: String) -> void:
	vehicle_name = model_name
	vehicle_credit = credit
	_layout_buttons()
	queue_redraw()


func set_garage_selection(id: int, applied_id: int) -> void:
	if not is_instance_valid(showroom):
		showroom = Showroom.new()
		add_child(showroom)
	garage_spec = Catalog.create_spec(id)
	garage_applied_id = applied_id
	showroom.show_vehicle(id)
	_layout_buttons()
	queue_redraw()


func _garage_car_action(id: int) -> StringName:
	return StringName("garage_car_%d" % id)


func _ui_scale() -> float:
	return minf(size.y / UI_HEIGHT, size.x / 970.0)


func _layout_buttons() -> void:
	if buttons.is_empty():
		return
	_layout_in_progress = true
	for button: Button in buttons.values():
		button.hide()
		button.focus_mode = Control.FOCUS_NONE
	if not _editing_name or _settings_tab != 3 or _phase != Phase.SETTINGS:
		name_field.hide()
	buttons[&"primary"].disabled = _phase == Phase.MENU and _stage_loading
	buttons[&"arcade"].disabled = _phase == Phase.MENU and _stage_loading
	buttons[&"next_stage"].disabled = _display == null or _stage_index >= STAGE_IDS.size() - 1
	var ui_scale := _ui_scale()
	if ui_scale <= 0.0:
		_layout_in_progress = false
		return
	var view := size / ui_scale
	var menu_top := (view.y - UI_HEIGHT) * 0.5
	var center := view * 0.5
	match _phase:
		Phase.MENU:
			var area := _menu_area(view)
			var left := area.position.x
			var right := area.end.x
			_position_button(&"records", _localized("RECORDS", "РЕКОРДЫ"), Rect2(right - 350, menu_top + 37, 117, 42), 16)
			_position_button(&"settings", _localized("SETTINGS", "НАСТРОЙКИ"), Rect2(right - 225, menu_top + 37, 139, 42), 16)
			_position_button(&"quit", _localized("EXIT", "ВЫХОД"), Rect2(right - 78, menu_top + 37, 78, 42), 16)
			_position_choice(&"mode_time", _localized("TIME ATTACK", "ГОНКА НА ВРЕМЯ"), Rect2(left + 18, menu_top + 143, 180, 39), not _arcade_mode, 16)
			_position_choice(&"mode_arcade", _localized("ARCADE", "АРКАДА"), Rect2(left + 206, menu_top + 143, 180, 39), _arcade_mode, 16)
			var start := _localized("PREPARING…", "ПОДГОТОВКА…") if _stage_loading else _localized("START STAGE  ›", "НАЧАТЬ ЗАЕЗД  ›")
			_position_button(&"primary", start, Rect2(left + 18, menu_top + 256, 368, 49), 22)
			var car_label := _localized("GARAGE  /  ", "ГАРАЖ  /  ") + vehicle_name + "  ›"
			_position_button(&"vehicle", car_label, Rect2(left + 18, menu_top + 315, 368, 40), _fit_text(car_label, 344, 16, bold_font))
			for i in STAGE_IDS.size():
				_position_card(_stage_action(i), _stage_rect(view, i))
		Phase.RECORDS:
			_position_choice(&"records_time", _localized("TIME ATTACK", "ГОНКА НА ВРЕМЯ"), Rect2(center.x - 428, center.y - 232, 171, 39), not _records_arcade, 15)
			_position_choice(&"records_arcade", _localized("ARCADE", "АРКАДА"), Rect2(center.x - 249, center.y - 232, 153, 39), _records_arcade, 15)
			for i in STAGE_IDS.size():
				var stage_name: String = _display.stage_names[i]
				_position_choice(_stage_action(i), stage_name, Rect2(center.x - 428 + i * 173, center.y - 182, 164, 38), _stage_index == i,
					_fit_text(stage_name, 150, 15, bold_font))
			_position_button(&"back", _localized("‹  BACK", "‹  НАЗАД"), Rect2(center.x - 428, center.y + 239, 170, 42), 16)
			_position_button(&"records_start", _localized("START STAGE  ›", "НАЧАТЬ ЗАЕЗД  ›"), Rect2(center.x + 218, center.y + 239, 210, 42), 17)
		Phase.SETTINGS:
			_layout_settings(center)
		Phase.GARAGE:
			_layout_garage(center)
		Phase.PAUSED:
			_position_button(&"primary", _localized("RESUME", "ПРОДОЛЖИТЬ"), Rect2(center.x - 190.0, center.y + 53.0, 380.0, 53.0))
			_position_button(&"restart", _localized("RESTART", "ЗАНОВО"), Rect2(center.x - 190.0, center.y + 116.0, 185.0, 45.0))
			_position_button(&"menu", _localized("MAIN MENU", "В МЕНЮ"), Rect2(center.x + 5.0, center.y + 116.0, 185.0, 45.0))
			_position_button(&"mute", _localized("UNMUTE", "ВКЛЮЧИТЬ ЗВУК") if _muted else _localized("MUTE", "ОТКЛЮЧИТЬ ЗВУК"),
				Rect2(center.x - 190.0, center.y + 171.0, 185.0, 41.0))
			_position_button(&"settings", _localized("SETTINGS", "НАСТРОЙКИ"), Rect2(center.x + 5.0, center.y + 171.0, 185.0, 41.0))
		Phase.FINISHED:
			var buttons_y := center.y + 239.0
			_position_button(&"primary", _localized("RETRY", "ПОВТОРИТЬ"), Rect2(center.x - 276.0, buttons_y, 174.0, 45.0), 16)
			_position_button(&"next_stage", _localized("NEXT STAGE  ›", "СЛЕД. ЭТАП  ›"), Rect2(center.x - 92.0, buttons_y, 184.0, 45.0), 16)
			_position_button(&"menu", _localized("CHANGE / MENU", "ВЫБОР / МЕНЮ"), Rect2(center.x + 102.0, buttons_y, 174.0, 45.0), 16)
		Phase.COUNTDOWN, Phase.RACING:
			_position_button(&"pause", "II", Rect2(view.x - 79.0, 27.0, 47.0, 43.0), 22)
	if _editing_name:
		_layout_in_progress = false
		return
	var active := _focus_actions()
	for action: StringName in active:
		buttons[action].focus_mode = Control.FOCUS_ALL
	var preferred: StringName = _saved_focus.get(_phase, &"")
	if preferred in active and not buttons[preferred].disabled:
		buttons[preferred].grab_focus()
	elif not active.is_empty():
		var first := &"interface_ru" if _phase == Phase.SETTINGS and _settings_tab == 0 and _interface_language == "ru" else active[0]
		buttons[first].grab_focus()
	_layout_in_progress = false


func _layout_garage(center: Vector2) -> void:
	if garage_spec == null:
		return
	_garage_preview = Rect2(center + Vector2(-430, -242), Vector2(560, 342))
	var card_width := 208.0
	for index in Catalog.SPECS.size():
		var spec: VehicleSpec = Catalog.SPECS[index]
		_position_card(_garage_car_action(spec.id), Rect2(center + Vector2(-430 + index * (card_width + 9), 115), Vector2(card_width, 113)))
	_position_button(&"back", _localized("‹  BACK", "‹  НАЗАД"), Rect2(center + Vector2(-430, 253), Vector2(155, 44)), 16)
	_position_button(&"garage_confirm", _localized("SELECT CAR  ›", "ВЫБРАТЬ АВТО  ›"), Rect2(center + Vector2(207, 253), Vector2(220, 44)), 17)


func _layout_settings(center: Vector2) -> void:
	var labels := [_localized("LANGUAGE", "ЯЗЫК"), _localized("SCREEN", "ЭКРАН"), _localized("CONTROLS", "УПРАВЛЕНИЕ"), _localized("PLAYER", "ИГРОК")]
	for index in SETTINGS_TABS.size():
		_position_choice(SETTINGS_TABS[index], labels[index], Rect2(center.x - 402 + 204 * index, center.y - 203, 192, 44), index == _settings_tab, 15)
	var left := center.x - 224.0
	var right := center.x + 8.0
	match _settings_tab:
		0:
			_position_choice(&"interface_en", "English", Rect2(left, center.y - 64, 216, 49), _interface_language == "en")
			_position_choice(&"interface_ru", "Русский", Rect2(right, center.y - 64, 216, 49), _interface_language == "ru")
			_position_choice(&"codriver_en", "English", Rect2(left, center.y + 67, 216, 49), _codriver_language == "en")
			_position_choice(&"codriver_ru", "Русский", Rect2(right, center.y + 67, 216, 49), _codriver_language == "ru")
		1:
			_position_choice(&"screen_fullscreen", _localized("Fullscreen", "Полный экран"), Rect2(left, center.y - 64, 216, 49), _screen_mode == "fullscreen")
			_position_choice(&"screen_windowed", _localized("Windowed", "В окне"), Rect2(right, center.y - 64, 216, 49), _screen_mode == "windowed")
			_position_button(&"resolution_prev", "‹", Rect2(left, center.y + 13, 62, 49), 23)
			_position_button(&"resolution_next", "›", Rect2(center.x + 162, center.y + 13, 62, 49), 23)
			_position_choice(&"hud_full", _localized("Full", "Полный"), Rect2(left, center.y + 132, 216, 44), _full_hud)
			_position_choice(&"hud_minimal", _localized("Minimal", "Минимальный"), Rect2(right, center.y + 132, 216, 44), not _full_hud)
		2:
			_position_choice(&"input_keyboard", _localized("Keyboard", "Клавиатура"), Rect2(left, center.y - 127, 216, 44), _input_mode == "keyboard")
			_position_choice(&"input_gamepad", _localized("Gamepad", "Геймпад"), Rect2(right, center.y - 127, 216, 44), _input_mode == "gamepad")
			if _input_mode == "gamepad":
				var label := _localized("Rumble: on", "Вибрация: вкл.") if _vibration_enabled else _localized("Rumble: off", "Вибрация: выкл.")
				_position_choice(&"vibration", label, Rect2(center.x + 237, center.y - 127, 165, 44), _vibration_enabled, 14)
		3:
			if _editing_name:
				_layout_name_editor(center)
				return
			var effective := _localized("Player", "Игрок") if _player_name.is_empty() else _player_name
			var label := effective + _localized("   ·   EDIT  ›", "   ·   ИЗМЕНИТЬ  ›")
			_position_button(&"edit_name", label, Rect2(center.x - 224, center.y - 64, 448, 52), _fit_text(label, 424, 17, bold_font))
	_position_button(&"back", _localized("‹  BACK", "‹  НАЗАД"), Rect2(center.x - 402, center.y + 237, 200, 42), 14)


func _position_button(action: StringName, label: String, rect: Rect2, font_size := 14) -> void:
	var button := buttons[action]
	var ui_scale := _ui_scale()
	button.text = label
	button.add_theme_font_size_override("font_size", roundi(font_size * ui_scale))
	button.position = rect.position * ui_scale
	button.size = rect.size * ui_scale
	button.show()


func _position_choice(action: StringName, label: String, rect: Rect2, selected: bool, font_size := 17) -> void:
	var button := buttons[action]
	button.add_theme_color_override("font_color", INK if selected else PAPER)
	button.add_theme_color_override("font_hover_color", INK if selected else PAPER)
	button.add_theme_color_override("font_focus_color", INK if selected else PAPER)
	button.add_theme_color_override("font_pressed_color", INK if selected else GOLD)
	button.add_theme_stylebox_override("normal", _button_style(GOLD if selected else PANEL))
	button.add_theme_stylebox_override("hover", _button_style(
		Color("#fff09a") if selected else Color(0.15, 0.20, 0.17, 0.97)))
	button.add_theme_stylebox_override("pressed", _button_style(
		Color("#d4ad32") if selected else Color(0.08, 0.12, 0.10, 0.97)))
	_position_button(action, label, rect, font_size)


func _settings_focus_index() -> int:
	return _focus_index(_focus_actions())


func _focus_actions() -> Array[StringName]:
	match _phase:
		Phase.MENU:
			return MENU_BUTTONS.slice(1) if _stage_loading else MENU_BUTTONS
		Phase.RECORDS:
			return [&"records_time", &"records_arcade", &"stage_0", &"stage_1", &"stage_2", &"stage_3", &"stage_4", &"records_start", &"back"]
		Phase.GARAGE:
			return [&"garage_confirm", &"back"]
		Phase.SETTINGS:
			match _settings_tab:
				1: return SCREEN_BUTTONS + SETTINGS_TABS
				2:
					return (GAMEPAD_BUTTONS if _input_mode == "gamepad" else CONTROLS_BUTTONS) + SETTINGS_TABS
				3: return PLAYER_BUTTONS + SETTINGS_TABS
			return LANGUAGE_BUTTONS + SETTINGS_TABS
		Phase.PAUSED:
			return [&"primary", &"restart", &"menu", &"mute", &"settings"]
		Phase.FINISHED:
			if _stage_index >= STAGE_IDS.size() - 1:
				return [&"primary", &"menu"]
			return [&"primary", &"next_stage", &"menu"]
	return []


func _focus_index(actions: Array[StringName]) -> int:
	var owner := get_viewport().gui_get_focus_owner()
	for index in actions.size():
		if buttons[actions[index]] == owner:
			return index
	return -1


func _press(action: StringName) -> void:
	ui_cue.emit("confirm")
	var tab := SETTINGS_TABS.find(action)
	if action == &"edit_name":
		_begin_name_edit()
	elif action in [&"save_name", &"cancel_name"]:
		_end_name_edit(action == &"save_name")
	elif tab >= 0:
		if _editing_name:
			_end_name_edit(true)
		_settings_tab = tab
		_layout_buttons()
		queue_redraw()
	else:
		var select_race := _phase == Phase.MENU and (action in [&"mode_time", &"mode_arcade", &"stage_prev", &"stage_next"] or String(action).begins_with("stage_"))
		if select_race:
			_saved_focus[Phase.MENU] = &"primary"
		command.emit(action)
		if select_race and _phase == Phase.MENU and not buttons[&"primary"].disabled:
			buttons[&"primary"].grab_focus()


func _move_focus(actions: Array[StringName], direction: Vector2) -> void:
	var focused := maxi(0, _focus_index(actions))
	var current := buttons[actions[focused]].get_rect()
	var perpendicular := Vector2(absf(direction.y), absf(direction.x))
	var nearest := focused
	var best_score := INF
	for index in actions.size():
		var candidate := buttons[actions[index]].get_rect()
		var difference := candidate.get_center() - current.get_center()
		var forward := difference.dot(direction)
		if forward <= 2.0:
			continue
		var off_axis := absf(difference.cross(direction))
		var aligned := off_axis < (current.size + candidate.size).dot(perpendicular) * 0.5
		var score := forward + off_axis * 0.15 if aligned else forward + 1000.0 + off_axis * 2.6
		if score < best_score:
			best_score = score
			nearest = index
	buttons[actions[nearest]].grab_focus()


func _handle_navigation(event: InputEvent) -> bool:
	var actions := _focus_actions()
	if actions.is_empty():
		return false
	var direction := Vector2.ZERO
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var axis_value := signi(roundi(event.axis_value)) if absf(event.axis_value) >= 0.65 else 0
		if event.axis == JOY_AXIS_LEFT_X:
			if _stick_navigation.x != axis_value:
				_stick_navigation.x = axis_value
				direction.x = float(axis_value)
		else:
			if _stick_navigation.y != axis_value:
				_stick_navigation.y = axis_value
				direction.y = float(axis_value)
		if direction != Vector2.ZERO:
			_move_focus(actions, direction)
		return true
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: direction = Vector2.LEFT
			JOY_BUTTON_DPAD_RIGHT: direction = Vector2.RIGHT
			JOY_BUTTON_DPAD_UP: direction = Vector2.UP
			JOY_BUTTON_DPAD_DOWN: direction = Vector2.DOWN
			JOY_BUTTON_A:
				buttons[actions[maxi(0, _focus_index(actions))]].pressed.emit()
				return true
			JOY_BUTTON_START:
				if _phase == Phase.MENU:
					if not buttons[&"primary"].disabled:
						_press(&"primary")
					return true
				return false
			JOY_BUTTON_B:
				match _phase:
					Phase.SETTINGS, Phase.RECORDS: command.emit(&"back")
					Phase.PAUSED: command.emit(&"primary")
					Phase.FINISHED: command.emit(&"menu")
				return true
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				if _phase == Phase.MENU:
					_press(&"mode_time" if event.button_index == JOY_BUTTON_LEFT_SHOULDER else &"mode_arcade")
					return true
				if _phase != Phase.SETTINGS:
					return false
				var step := -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
				_press(SETTINGS_TABS[posmod(_settings_tab + step, SETTINGS_TABS.size())])
				buttons[SETTINGS_TABS[_settings_tab]].grab_focus()
				return true
			_:
				return false
		_move_focus(actions, direction)
		return true
	return false


func handle_menu_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed:
		var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		var actions := _focus_actions()
		var focused := _focus_index(actions)
		if _phase == Phase.MENU and key in [KEY_LEFT, KEY_RIGHT] and (focused < 0 or actions[focused] == &"primary"):
			if not event.echo:
				_press(&"stage_prev" if key == KEY_LEFT else &"stage_next")
			return true
		if _phase == Phase.MENU and key == KEY_T:
			_press(&"mode_time")
			return true
		if _phase == Phase.MENU and key == KEY_F2:
			_press(&"mode_arcade")
			return true
		if key == KEY_ESCAPE and _phase == Phase.RECORDS:
			command.emit(&"back")
			return true
		if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and focused >= 0:
			if not event.echo:
				buttons[actions[focused]].pressed.emit()
			return true
		if _keyboard_navigation(event, actions):
			return true
	return _handle_navigation(event)


func handle_garage_input(event: InputEvent) -> bool:
	var step := 0
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _garage_preview.has_point(event.position / _ui_scale()):
			_dragging = true
			return true
		elif _dragging:
			_dragging = false
			return true
	if event is InputEventMouseMotion and _dragging:
		showroom.rotate_preview(event.relative.x * 0.012)
		return true
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_RIGHT_X:
		_rotation_axis = event.axis_value if absf(event.axis_value) > 0.18 else 0.0
		return true
	if event is InputEventKey and event.pressed:
		var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		match key:
			KEY_LEFT, KEY_UP, KEY_A, KEY_W:
				step = -1
			KEY_RIGHT, KEY_DOWN, KEY_D, KEY_S:
				step = 1
			KEY_ESCAPE, KEY_V:
				if not event.echo:
					command.emit(&"back")
				return true
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not event.echo:
					_press_garage_focused()
				return true
			KEY_M:
				if not event.echo:
					command.emit(&"mute")
				return true
			KEY_TAB:
				return _keyboard_navigation(event, _focus_actions())
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var value := signi(roundi(event.axis_value)) if absf(event.axis_value) >= 0.65 else 0
		if event.axis == JOY_AXIS_LEFT_X:
			if _stick_navigation.x != value:
				_stick_navigation.x = value
				step = value
		elif _stick_navigation.y != value:
			_stick_navigation.y = value
			step = value
		if step == 0:
			return true
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_LEFT_SHOULDER:
				step = -1
			JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_RIGHT_SHOULDER:
				step = 1
			JOY_BUTTON_A:
				_press_garage_focused()
				return true
			JOY_BUTTON_B, JOY_BUTTON_START:
				command.emit(&"back")
				return true
	if step != 0:
		if buttons[&"back"].has_focus():
			buttons[&"garage_confirm"].grab_focus()
		_press(&"garage_prev" if step < 0 else &"garage_next")
		return true
	return false


func _press_garage_focused() -> void:
	_press(&"back" if buttons[&"back"].has_focus() else &"garage_confirm")


func handle_settings_input(event: InputEvent) -> bool:
	if _editing_name:
		return _handle_name_input(event)
	if _handle_navigation(event):
		return true
	if not event is InputEventKey or not event.pressed:
		return false
	var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	var actions := _focus_actions()
	match key:
		KEY_ESCAPE, KEY_F1:
			if not event.echo:
				command.emit(&"back")
			return true
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not event.echo:
				buttons[actions[maxi(0, _focus_index(actions))]].pressed.emit()
			return true
	return _keyboard_navigation(event, actions)


func _keyboard_navigation(event: InputEventKey, actions: Array[StringName]) -> bool:
	if actions.is_empty():
		return false
	var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	match key:
		KEY_TAB:
			var focused := _focus_index(actions)
			if focused < 0 and event.shift_pressed:
				focused = 0
			focused = posmod(focused + (-1 if event.shift_pressed else 1), actions.size())
			buttons[actions[focused]].grab_focus()
		KEY_LEFT:
			_move_focus(actions, Vector2.LEFT)
		KEY_RIGHT:
			_move_focus(actions, Vector2.RIGHT)
		KEY_UP:
			_move_focus(actions, Vector2.UP)
		KEY_DOWN:
			_move_focus(actions, Vector2.DOWN)
		_:
			return false
	return true


func is_editing_player_name() -> bool:
	return _editing_name


func _begin_name_edit() -> void:
	_editing_name = true
	_name_russian = _interface_language == "ru"
	_name_lowercase = false
	_name_selected = 0
	name_field.text = _player_name
	name_field.placeholder_text = _localized("Player", "Игрок")
	_layout_buttons()
	name_field.grab_focus()
	name_field.caret_column = name_field.text.length()
	queue_redraw()


func _end_name_edit(save: bool) -> void:
	var value := name_field.text
	_editing_name = false
	name_field.release_focus()
	if save:
		player_name_changed.emit(value)
	_layout_buttons()
	buttons[&"edit_name"].grab_focus()
	queue_redraw()


func _layout_name_editor(center: Vector2) -> void:
	var scale := _ui_scale()
	name_field.position = (center + Vector2(-348, -104)) * scale
	name_field.size = Vector2(696, 49) * scale
	name_field.add_theme_font_size_override("font_size", roundi(21 * scale))
	name_field.show()
	_position_button(&"save_name", _localized("SAVE", "СОХРАНИТЬ"), Rect2(center.x - 348, center.y + 164, 225, 40), 13)
	_position_button(&"cancel_name", _localized("CANCEL", "ОТМЕНА"), Rect2(center.x + 123, center.y + 164, 225, 40), 13)


func _name_characters() -> String:
	var alphabet := "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ" if _name_russian else "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	if _name_lowercase:
		alphabet = alphabet.to_lower()
	return alphabet + "0123456789 -_"


func _append_name_character() -> void:
	var character := _name_characters()[_name_selected]
	name_field.insert_text_at_caret(character)


func _handle_name_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed:
		var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if key in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_F1]:
			if not event.echo:
				_end_name_edit(key in [KEY_ENTER, KEY_KP_ENTER])
			return true
		return false # Let the LineEdit process Unicode text and ordinary editing keys.
	if event is InputEventJoypadButton and event.pressed:
		var step := 0
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: step = -1
			JOY_BUTTON_DPAD_RIGHT: step = 1
			JOY_BUTTON_DPAD_UP: step = -NAME_COLUMNS
			JOY_BUTTON_DPAD_DOWN: step = NAME_COLUMNS
			JOY_BUTTON_A: _append_name_character()
			JOY_BUTTON_B: _end_name_edit(false)
			JOY_BUTTON_START: _end_name_edit(true)
			JOY_BUTTON_X:
				name_field.text = name_field.text.substr(0, maxi(0, name_field.text.length() - 1))
				name_field.caret_column = name_field.text.length()
			JOY_BUTTON_Y: _name_russian = not _name_russian
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER: _name_lowercase = not _name_lowercase
		_name_selected = posmod(_name_selected + step, _name_characters().length())
		queue_redraw()
		return true
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var value := signi(roundi(event.axis_value)) if absf(event.axis_value) >= 0.65 else 0
		var previous := _stick_navigation.x if event.axis == JOY_AXIS_LEFT_X else _stick_navigation.y
		if event.axis == JOY_AXIS_LEFT_X:
			_stick_navigation.x = value
		else:
			_stick_navigation.y = value
		if value != 0 and value != previous:
			_name_selected = posmod(_name_selected + value * (1 if event.axis == JOY_AXIS_LEFT_X else NAME_COLUMNS), _name_characters().length())
			queue_redraw()
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var view := size / _ui_scale()
		var point: Vector2 = event.position / _ui_scale() - (view * 0.5 + Vector2(-348, -13))
		if point.x >= 0 and point.x < NAME_CELL.x * NAME_COLUMNS and point.y >= 0:
			var index := floori(point.y / NAME_CELL.y) * NAME_COLUMNS + floori(point.x / NAME_CELL.x)
			if index < _name_characters().length():
				_name_selected = index
				_append_name_character()
				queue_redraw()
				return true
	return false


func _localized(english: String, russian: String) -> String:
	return russian if _interface_language == "ru" else english


func _draw() -> void:
	var ui_scale := _ui_scale()
	if ui_scale <= 0.0 or _display == null:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * ui_scale)
	var view := size / ui_scale
	if _phase == Phase.MENU:
		_draw_title(view)
	elif _phase == Phase.SETTINGS:
		_draw_settings(view)
	elif _phase == Phase.RECORDS:
		if _records_arcade:
			_draw_arcade_table(view, false)
		else:
			_draw_time_records(view)
	elif _phase == Phase.GARAGE:
		_draw_garage(view)
	else:
		_draw_instruments(view)
		match _phase:
			Phase.PAUSED:
				_draw_pause(view)
			Phase.FINISHED:
				if _arcade_mode:
					_draw_arcade_table(view, true)
				else:
					_draw_results(view)


func _draw_cover(view: Vector2) -> void:
	var texture: Texture2D = COVER
	if _stage_index >= 0 and _stage_index < _stage_images.size() and _stage_images[_stage_index] != null:
		texture = _stage_images[_stage_index]
	_draw_crop(texture, Rect2(Vector2.ZERO, view), Vector2(0.5, 0.48))
	if _background_blend > 0.0 and _background_from >= 0 and _background_from < _stage_images.size():
		var old := _stage_images[_background_from]
		if old != null:
			_draw_crop(old, Rect2(Vector2.ZERO, view), Vector2(0.5, 0.48), Color(1.0, 1.0, 1.0, _background_blend / 0.18))
	_panel(Rect2(Vector2.ZERO, view), Color(0.06, 0.065, 0.06, 0.36))
	draw_texture_rect(dimmer, Rect2(Vector2.ZERO, view), false)


func _draw_garage(view: Vector2) -> void:
	_draw_cover(view)
	_panel(Rect2(Vector2.ZERO, view), Color(0.025, 0.035, 0.03, 0.78))
	var center := view * 0.5
	var frame := Rect2(center - Vector2(458, 322), Vector2(916, 644))
	_panel(frame, INK)
	_panel(Rect2(frame.position, Vector2(frame.size.x, 3)), GOLD)
	_text(center + Vector2(-430, -266), _localized("Garage", "Гараж"), 43, PAPER, title_font)
	if garage_spec == null:
		return
	_panel(_garage_preview, Color("#343937"))
	if is_instance_valid(showroom):
		draw_texture_rect(showroom.get_texture(), _garage_preview, false)
	draw_rect(_garage_preview, HAIRLINE, false)
	var rotate_hint := _localized("DRAG TO ROTATE", "ПОТЯНИТЕ ДЛЯ ВРАЩЕНИЯ") if _input_mode == "keyboard" else _localized("R STICK  ROTATE", "R STICK  ВРАЩЕНИЕ")
	_text(_garage_preview.position + Vector2(15, 23), rotate_hint, 13, PAPER, bold_font)

	var info := center + Vector2(146, -239)
	var status := _localized("CURRENT CAR", "ТЕКУЩЕЕ АВТО") if garage_spec.id == garage_applied_id else _localized("PREVIEW", "ПРОСМОТР")
	_text(info + Vector2(0, 16), status, 13, GOLD, mono_font)
	_text(info + Vector2(0, 47), garage_spec.display_name, _fit_text(garage_spec.display_name, 282, 29, bold_font), PAPER, bold_font)
	var description := _handling_description(garage_spec.id)
	for i in description.size():
		_text(info + Vector2(0, 71 + i * 19), description[i], _fit_text(description[i], 285, 15, normal_font), SUBTLE, normal_font)

	var peak_torque := 0.0
	var peak_power := 0.0
	for point in garage_spec.torque_curve:
		peak_torque = maxf(peak_torque, point.y)
	for rpm in range(roundi(garage_spec.idle_rpm), roundi(garage_spec.redline_rpm) + 1, 25):
		peak_power = maxf(peak_power, garage_spec.engine_torque(rpm) * rpm)
	var horsepower := roundi(peak_power / (7023.5 if _interface_language == "ru" else 7127.0))
	var driven := _localized("AWD", "4×4") if garage_spec.front_torque_fraction > 0 else _localized("RWD", "ЗАДНИЙ")
	var specs := _localized("%d hp  ·  %d Nm  ·  %d kg", "%d л.с.  ·  %d Нм  ·  %d кг") % [horsepower, roundi(peak_torque), roundi(garage_spec.mass_kg)]
	_text(info + Vector2(0, 123), specs, _fit_text(specs, 285, 18, mono_font), PAPER, mono_font)
	_text(info + Vector2(0, 145), driven + _localized("  ·  %d gears", "  ·  %d передач") % garage_spec.forward_ratios.size(), 16, PAPER, bold_font)

	var drive_force := peak_torque * garage_spec.gear_ratio(1) * garage_spec.final_drive * garage_spec.drivetrain_efficiency / garage_spec.wheel_radius
	var traction := garage_spec.surface_grip.x * 9.81
	if is_zero_approx(garage_spec.front_torque_fraction):
		traction *= 1.0 - garage_spec.front_weight_fraction
	var acceleration := minf(drive_force / garage_spec.mass_kg, traction)
	var stability := (garage_spec.track_front + garage_spec.track_rear) / (4.0 * garage_spec.center_of_mass_height)
	var turning_radius := garage_spec.wheelbase / tan(garage_spec.max_steering_angle)
	var metrics := [
		[_localized("Acceleration", "Разгон"), _localized("%.1f m/s²", "%.1f м/с²") % acceleration, clampf(acceleration / 10.0, 0, 1)],
		[_localized("Stability", "Устойчивость"), "%.2f" % stability, clampf(stability / 1.8, 0, 1)],
		[_localized("Turning radius", "Радиус поворота"), _localized("%.1f m", "%.1f м") % turning_radius, clampf(3.5 / turning_radius, 0, 1)]
	]
	var metric_basis := [_localized("1st gear, estimated gravel traction", "1-я передача, оценка сцепления"), _localized("Half track / CG height", "Полуколея / высота центра масс"), _localized("Wheelbase / tan(max lock)", "База / tan(угла руления)")]
	for i in metrics.size():
		var item: Array = metrics[i]
		var origin := info + Vector2(0, 170 + i * 50)
		_text(origin, item[0], 15, PAPER, bold_font)
		_text(origin + Vector2(188, 0), item[1], 15, GOLD, mono_font)
		_panel(Rect2(origin + Vector2(0, 6), Vector2(284, 4)), HAIRLINE)
		_panel(Rect2(origin + Vector2(0, 6), Vector2(284 * item[2], 4)), GOLD)
		_text(origin + Vector2(0, 25), metric_basis[i], _fit_text(metric_basis[i], 284, 12, normal_font), SUBTLE, normal_font)
	if not garage_spec.model_credit.is_empty():
		var credit := _localized("MODEL  ", "МОДЕЛЬ  ") + garage_spec.model_credit
		_text(info + Vector2(0, 331), credit, _fit_text(credit, 284, 11, bold_font), SUBTLE, bold_font)

	for i in Catalog.SPECS.size():
		var spec: VehicleSpec = Catalog.SPECS[i]
		var rect := Rect2(center + Vector2(-430 + i * 217, 115), Vector2(208, 113))
		var selected := spec.id == garage_spec.id
		_panel(rect, Color("#2c302e") if selected else PANEL)
		var texture: Texture2D = _car_images.get(spec.id)
		if texture != null:
			var img_size := texture.get_size()
			var fit := minf(184.0 / img_size.x, 78.0 / img_size.y)
			var target := img_size * fit
			draw_texture_rect(texture, Rect2(rect.get_center() - Vector2(target.x / 2.0, 48), target), false)
		_text(rect.position + Vector2(10, 103), spec.display_name, _fit_text(spec.display_name, 176, 16, bold_font), PAPER, bold_font)
		if spec.id == garage_applied_id:
			_text(rect.position + Vector2(184, 19), "✓", 18, GOLD, bold_font)
		draw_rect(rect, GOLD if selected else HAIRLINE, false, 3.0 if selected else 1.0)
	draw_line(center + Vector2(-430, 240), center + Vector2(430, 240), HAIRLINE)
	var controls := _localized("ARROWS  Browse  ·  ENTER  Select  ·  ESC  Back", "СТРЕЛКИ  Обзор  ·  ENTER  Выбор  ·  ESC  Назад")
	if _input_mode == "gamepad":
		controls = _localized("D-PAD  Browse  ·  A  Select  ·  B  Back", "D-PAD  Обзор  ·  A  Выбор  ·  B  Назад")
	_center(center + Vector2(-32, 280), controls, _fit_text(controls, 430, 13, bold_font), SUBTLE, bold_font)


func _handling_description(id: int) -> Array[String]:
	match id:
		1:
			return [_localized("Rear-wheel drive, lively rear axle.", "Задний привод, подвижная корма."), _localized("Use gentle throttle in tight bends.", "Плавнее газ в крутых поворотах.")]
		3:
			return [_localized("All-wheel drive, strong gravel grip.", "Полный привод, высокий зацеп."), _localized("Quick steering response.", "Быстрая реакция на руль.")]
		5:
			return [_localized("All-wheel drive, responsive turn-in.", "Полный привод, точный вход."), _localized("Balanced gravel traction.", "Сбалансированный зацеп.")]
		_:
			return [_localized("All-wheel drive, progressive power.", "Полный привод, плавная тяга."), _localized("Stable on long gravel bends.", "Устойчивость в длинных дугах.")]


func _draw_settings(view: Vector2) -> void:
	_draw_cover(view)
	_panel(Rect2(Vector2.ZERO, view), Color(0.025, 0.035, 0.03, 0.62))
	var center := view * 0.5
	_panel(Rect2(center - Vector2(438, 310), Vector2(876, 620)), INK)
	_panel(Rect2(center - Vector2(438, 310), Vector2(876, 3)), GOLD)
	_text(center + Vector2(-402, -249), _localized("Settings", "Настройки"), 38, PAPER, bold_font)
	draw_line(center + Vector2(-402, -144), center + Vector2(402, -144), HAIRLINE)
	draw_line(center + Vector2(-402, 220), center + Vector2(402, 220), HAIRLINE)
	match _settings_tab:
		0:
			_text(center + Vector2(-224, -84), _localized("INTERFACE LANGUAGE", "ЯЗЫК ИНТЕРФЕЙСА"), 14, SUBTLE, bold_font)
			_text(center + Vector2(-224, 47), _localized("CO-DRIVER LANGUAGE", "ЯЗЫК ШТУРМАНА"), 14, SUBTLE, bold_font)
		1:
			_text(center + Vector2(-224, -84), _localized("DISPLAY MODE", "РЕЖИМ ЭКРАНА"), 14, SUBTLE, bold_font)
			_text(center + Vector2(-224, -3), _localized("RESOLUTION", "РАЗРЕШЕНИЕ"), 14, SUBTLE, bold_font)
			_panel(Rect2(center + Vector2(-150, 13), Vector2(300, 49)), Color("#202a25"))
			_center(center + Vector2(0, 44), "%d × %d" % [_screen_resolution.x, _screen_resolution.y], 22, PAPER, mono_font)
			if not _display.screen_resolutions.is_empty():
				var resolution_index := _display.screen_resolutions.find(_screen_resolution)
				_center(center + Vector2(0, 85), "%d / %d" % [resolution_index + 1, _display.screen_resolutions.size()], 12, SUBTLE, mono_font)
			_text(center + Vector2(-224, 119), _localized("RACE HUD", "ИНТЕРФЕЙС ГОНКИ"), 14, SUBTLE, bold_font)
		2:
			if _input_mode == "gamepad":
				_draw_controller_scheme(center + Vector2(0, 45))
			else:
				_draw_keyboard_scheme(center + Vector2(0, 45))
		3:
			_text(center + Vector2(-224 if not _editing_name else -348, -119 if _editing_name else -84), _localized("PLAYER NAME", "ИМЯ ИГРОКА"), 14, SUBTLE, bold_font)
			if _editing_name:
				_draw_name_keyboard(center)
			else:
				_center(center + Vector2(0, 37), _localized("Used for new records", "Используется в новых рекордах"), 16, SUBTLE, normal_font)
				_center(center + Vector2(0, 64), _localized("An empty name uses the language default.", "Пустое имя заменяется именем по умолчанию."), 14, SUBTLE, normal_font)
	if _editing_name:
		return
	var sound_label := _localized("M  ·  SOUND OFF", "M  ·  ЗВУК ВЫКЛ.") if _muted else _localized("M  ·  SOUND ON", "M  ·  ЗВУК ВКЛ.")
	var nav_label := _localized("ARROWS / D-PAD   ·   ENTER / A   ·   ESC / B", "СТРЕЛКИ / D-PAD   ·   ENTER / A   ·   ESC / B")
	if _input_mode == "gamepad":
		nav_label = _localized("D-PAD   ·   A SELECT   ·   B BACK   ·   LB/RB TABS", "D-PAD   ·   A ВЫБОР   ·   B НАЗАД   ·   LB/RB ВКЛАДКИ")
		sound_label = sound_label.replace("M  ·", "R3  ·")
	_text(center + Vector2(-182, 262), nav_label, 12, SUBTLE, bold_font)
	var sound_width := bold_font.get_string_size(sound_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	_text(center + Vector2(402 - sound_width, 262), sound_label, 12, SUBTLE, bold_font)


func _draw_name_keyboard(center: Vector2) -> void:
	var characters := _name_characters()
	_text(center + Vector2(-348, -27), _localized("ON-SCREEN KEYBOARD", "ЭКРАННАЯ КЛАВИАТУРА") + ("   ·   RU" if _name_russian else "   ·   EN"), 13, GOLD, bold_font)
	for index in characters.length():
		@warning_ignore("integer_division")
		var cell := Vector2(index % NAME_COLUMNS, index / NAME_COLUMNS) * NAME_CELL
		var rect := Rect2(center + Vector2(-348, -13) + cell, NAME_CELL - Vector2(4, 4))
		_panel(rect, GOLD if index == _name_selected else Color("#202a25"))
		var character := characters[index]
		_center(rect.get_center() + Vector2(0, 6), "␣" if character == " " else character, 18, INK if index == _name_selected else PAPER, normal_font)
	var hint := _localized("D-PAD MOVE · A ADD · X DELETE · Y EN/RU · LB/RB CASE · START SAVE · B CANCEL", "D-PAD ВЫБОР · A ДОБ. · X УДАЛ. · Y EN/RU · LB/RB РЕГ. · START СОХР. · B ОТМЕНА")
	_center(center + Vector2(0, 148), hint, _fit_text(hint, 696, 13, bold_font), SUBTLE, bold_font)


func _diagram_part(rect: Rect2, fill: Color, radius: int, border := HAIRLINE) -> void:
	var part := StyleBoxFlat.new()
	part.bg_color = fill
	part.set_corner_radius_all(radius)
	part.set_border_width_all(1)
	part.border_color = border
	draw_style_box(part, rect)


func _keycap(origin: Vector2, position: Vector2, width: float, label: String, active := false) -> void:
	var fill := Color("#293a32") if active else Color("#202a25")
	_diagram_part(Rect2(origin + position, Vector2(width, 29)), fill, 4, GOLD if active else HAIRLINE)
	_center(origin + position + Vector2(width * 0.5, 19), label, 12, GOLD if active else PAPER, bold_font)


func _callout(origin: Vector2, target: Vector2, y: float, left: bool, title: String, binding: String) -> void:
	var side := -1.0 if left else 1.0
	var edge := Vector2(side * 215, y)
	var start := Vector2(side * 186, y)
	draw_polyline(PackedVector2Array([origin + target, origin + start, origin + edge]), Color("#8c9b90"), 1.15, true)
	draw_circle(origin + target, 3, GOLD, true, -1, true)
	var label_x := -402.0 if left else 230.0
	_text(origin + Vector2(label_x, y - 3), title, 14, PAPER, bold_font)
	_text(origin + Vector2(label_x, y + 15), binding, 12, GOLD, mono_font)


func _draw_controller_scheme(origin: Vector2) -> void:
	# Shoulder controls are drawn behind the front shell, as on a standard dual-stick controller.
	for side in [-1.0, 1.0]:
		var shoulder_x: float = -130 if side < 0 else 55
		_diagram_part(Rect2(origin + Vector2(shoulder_x, -81), Vector2(75, 29)), Color("#26382e"), 9, HAIRLINE)
		_center(origin + Vector2(shoulder_x + 37.5, -63), "LT" if side < 0 else "RT", 11, GOLD, bold_font)
		_diagram_part(Rect2(origin + Vector2(shoulder_x, -52), Vector2(75, 24)), Color("#35463c"), 5, HAIRLINE)
		_center(origin + Vector2(shoulder_x + 37.5, -36), "LB" if side < 0 else "RB", 11, SUBTLE, bold_font)
	var shell := PackedVector2Array([
		Vector2(-130, -30), Vector2(-112, -43), Vector2(-58, -43), Vector2(-33, -34),
		Vector2(33, -34), Vector2(58, -43), Vector2(112, -43), Vector2(130, -30),
		Vector2(147, 6), Vector2(166, 65), Vector2(165, 91), Vector2(151, 107),
		Vector2(134, 109), Vector2(117, 96), Vector2(84, 55), Vector2(42, 54),
		Vector2(-42, 54), Vector2(-84, 55), Vector2(-117, 96), Vector2(-134, 109),
		Vector2(-151, 107), Vector2(-165, 91), Vector2(-166, 65), Vector2(-147, 6),
	])
	for i in shell.size():
		shell[i] += origin
	draw_colored_polygon(shell, Color("#28382e"))
	shell.append(shell[0])
	draw_polyline(shell, Color("#9ca99c"), 2.0, true)
	for stick in [Vector2(-89, -5), Vector2(48, 28)]:
		draw_circle(origin + stick, 22, Color("#0b110e"), true, -1, true)
		draw_circle(origin + stick, 16, Color("#42534a"), true, -1, true)
		draw_circle(origin + stick, 12, HAIRLINE, false, 1.1, true)
	var dpad := origin + Vector2(-48, 29)
	_diagram_part(Rect2(dpad - Vector2(7, 20), Vector2(14, 40)), Color("#101813"), 3)
	_diagram_part(Rect2(dpad - Vector2(20, 7), Vector2(40, 14)), Color("#101813"), 3)
	for i in 2:
		var utility_x := -28.0 + 56 * i
		_diagram_part(Rect2(origin + Vector2(utility_x - 15, -25), Vector2(30, 16)), INK, 6)
		_center(origin + Vector2(utility_x, -13), "◀" if i == 0 else "▶", 9, SUBTLE, bold_font)
	var face_buttons := [Vector2(95, -24), Vector2(72, -1), Vector2(118, -1), Vector2(95, 22)]
	var face_labels := ["Y", "X", "B", "A"]
	for i in face_buttons.size():
		var face: Vector2 = origin + face_buttons[i]
		draw_circle(face, 11, INK, true, -1, true)
		draw_circle(face, 11, HAIRLINE, false, 1.3, true)
		_center(face + Vector2(0, 4), face_labels[i], 12, GOLD if i < 2 else PAPER, bold_font)
	_callout(origin, Vector2(-125, -67), -76, true, _localized("Brake / reverse", "Тормоз / назад"), "LT")
	_callout(origin, Vector2(-125, -45), -23, true, _localized("Headlights", "Фары"), "LB")
	_callout(origin, Vector2(-105, -5), 30, true, _localized("Steering", "Руль"), "LEFT STICK")
	_callout(origin, Vector2(-43, -17), 83, true, _localized("Restart", "Перезапуск"), "SELECT")
	_callout(origin, Vector2(125, -67), -76, false, _localized("Throttle", "Газ"), "RT")
	_callout(origin, Vector2(125, -45), -23, false, _localized("Recover", "Возврат на трассу"), "RB")
	_callout(origin, Vector2(105, -24), 30, false, _localized("Camera", "Камера"), "Y")
	_callout(origin, Vector2(76, -2), 83, false, _localized("Handbrake", "Ручник"), "X")
	_callout(origin, Vector2(63, 29), 136, false, _localized("Mute / unmute", "Вкл. / выкл. звук"), "R STICK PRESS")
	draw_polyline(PackedVector2Array([origin + Vector2(28, -9), origin + Vector2(16, 65), origin + Vector2(16, 112)]), SUBTLE, 1.1, true)
	draw_circle(origin + Vector2(28, -9), 3, GOLD, true, -1, true)
	_center(origin + Vector2(16, 132), _localized("START   ·   Pause", "START   ·   Пауза"), 13, PAPER, bold_font)


func _draw_keyboard_scheme(origin: Vector2) -> void:
	_diagram_part(Rect2(origin + Vector2(-176, -90), Vector2(352, 208)), Color("#26322a"), 9, Color("#87958a"))
	_keycap(origin, Vector2(-125, -72), 34, "W", true)
	_keycap(origin, Vector2(-163, -38), 34, "A", true)
	_keycap(origin, Vector2(-125, -38), 34, "S", true)
	_keycap(origin, Vector2(-87, -38), 34, "D", true)
	_keycap(origin, Vector2(-37, -21), 30, "↑", true)
	_keycap(origin, Vector2(-71, 13), 30, "←", true)
	_keycap(origin, Vector2(-37, 13), 30, "↓", true)
	_keycap(origin, Vector2(-3, 13), 30, "→", true)
	_keycap(origin, Vector2(-163, 54), 190, "SPACE", true)
	_keycap(origin, Vector2(-37, 88), 64, "R")
	_keycap(origin, Vector2(69, -74), 94, "ESC")
	_keycap(origin, Vector2(69, -40), 94, "BACKSPACE")
	_keycap(origin, Vector2(69, -6), 94, "C")
	_keycap(origin, Vector2(69, 28), 94, "H")
	_keycap(origin, Vector2(69, 62), 94, "M")
	_callout(origin, Vector2(-125, -57), -76, true, _localized("Throttle", "Газ"), "W / ↑")
	_callout(origin, Vector2(-163, -23), -23, true, _localized("Steering", "Руль"), "A / D  ·  ← / →")
	_callout(origin, Vector2(-108, -9), 30, true, _localized("Brake / reverse", "Тормоз / назад"), "S / ↓")
	_callout(origin, Vector2(-163, 68), 83, true, _localized("Handbrake", "Ручник"), "SPACE")
	_callout(origin, Vector2(163, -59), -76, false, _localized("Pause", "Пауза"), "ESC")
	_callout(origin, Vector2(163, -25), -23, false, _localized("Recover", "Возврат на трассу"), "BACKSPACE")
	_callout(origin, Vector2(163, 9), 30, false, _localized("Camera", "Камера"), "C")
	_callout(origin, Vector2(163, 43), 83, false, _localized("Headlights", "Фары"), "H")
	_callout(origin, Vector2(163, 77), 136, false, _localized("Mute / unmute", "Вкл. / выкл. звук"), "M")
	draw_line(origin + Vector2(-5, 117), origin + Vector2(-5, 132), SUBTLE, 1.1, true)
	draw_circle(origin + Vector2(-5, 117), 3, GOLD, true, -1, true)
	_center(origin + Vector2(-5, 153), _localized("R   ·   Restart", "R   ·   Перезапуск"), 13, PAPER, bold_font)


func _draw_title(view: Vector2) -> void:
	_draw_cover(view)
	var area := _menu_area(view)
	var left := area.position.x
	var right := area.end.x
	var top := area.position.y
	_panel(Rect2(left, top + 32, 6, 52), GOLD)
	_text(Vector2(left + 17, top + 75), "NORTHLINE", 60, PAPER, title_font)
	var brand_width := title_font.get_string_size("NORTHLINE", HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x
	_text(Vector2(left + 27 + brand_width, top + 75), "RALLY", 60, GOLD, title_font)
	draw_line(Vector2(left, top + 96), Vector2(right, top + 96), HAIRLINE, 1)

	_panel(Rect2(left, top + 114, 404, 254), PANEL)
	_panel(Rect2(left, top + 114, 4, 254), GOLD)
	_text(Vector2(left + 18, top + 132), _localized("RACE MODE", "РЕЖИМ ГОНКИ"), 13, SUBTLE, bold_font)
	var description := _mode_description()
	var description_lines := description.split("\n")
	for i in description_lines.size():
		var line: String = description_lines[i]
		_text(Vector2(left + 20, top + 209 + 20 * i), line, _fit_text(line, 364, 16, normal_font), PAPER if i == 0 else SUBTLE, normal_font)

	var detail := Rect2(right - 324, top + 114, 324, 254)
	_panel(detail, Color(0.09, 0.10, 0.10, 0.94))
	_text(detail.position + Vector2(15, 24), _localized("SELECTED STAGE  %02d", "ВЫБРАННЫЙ ЭТАП  %02d") % (_stage_index + 1), 13, GOLD, mono_font)
	_text(detail.position + Vector2(15, 54), _stage_name(), _fit_text(_stage_name(), 294, 27, bold_font), PAPER, bold_font)
	_text(detail.position + Vector2(15, 76), _surface(_stage_index) + _localized("  ·  %.2f km", "  ·  %.2f км") % (_stage_length(_stage_index) / 1000.0), 15, SUBTLE, bold_font)
	_draw_stage_contour(_stage_index, Rect2(detail.position + Vector2(16, 84), Vector2(143, 97)), GOLD)
	_draw_stage_profile(_stage_index, Rect2(detail.position + Vector2(173, 106), Vector2(135, 67)))
	_text(detail.position + Vector2(177, 99), _localized("ELEVATION", "ВЫСОТА"), 11, SUBTLE, bold_font)
	var summary := _summary(_stage_index)
	var best := float(summary.get("best_time", 0.0))
	var ghost_time := float(summary.get("ghost_time", 0.0))
	var distance := int(summary.get("arcade_distance", -1))
	draw_line(detail.position + Vector2(15, 191), detail.position + Vector2(309, 191), HAIRLINE)
	var record_line := _localized("PB  ", "РЕКОРД  ") + (format_time(best) if best > 0 else "—")
	if _arcade_mode:
		record_line = _localized("BEST DISTANCE  ", "ЛУЧШАЯ ДИСТ.  ") + (_localized("%d m", "%d м") % distance if distance >= 0 else "—")
	_text(detail.position + Vector2(15, 217), record_line, 17, PAPER, mono_font)
	if not _arcade_mode:
		_text(detail.position + Vector2(15, 239), _ghost_label(ghost_time), 14, GHOST_CYAN if ghost_time > 0 else SUBTLE, bold_font)
	elif distance < 0:
		_text(detail.position + Vector2(15, 239), _localized("No Arcade run recorded", "Нет заездов аркады"), 14, SUBTLE, bold_font)

	_text(Vector2(left, top + 398), _localized("SELECT STAGE", "ВЫБЕРИТЕ ЭТАП"), 18, PAPER, bold_font)
	for i in STAGE_IDS.size():
		_draw_stage_card(view, i)
	var hint := _localized("ARROWS / TAB  Navigate   ·   ENTER  Select   ·   T / F2  Mode   ·   V  Garage", "СТРЕЛКИ / TAB  Обзор   ·   ENTER  Выбор   ·   T / F2  Режим   ·   V  Гараж")
	if _input_mode == "gamepad":
		hint = _localized("D-PAD / L STICK  Navigate   ·   A  Select   ·   LB / RB  Mode   ·   START  Race", "D-PAD / L STICK  Обзор   ·   A  Выбор   ·   LB / RB  Режим   ·   START  Заезд")
	_text(Vector2(left, top + 690), hint, _fit_text(hint, area.size.x, 15, bold_font), PAPER, bold_font)


func _optional_font(name: String, fallback: Font) -> Font:
	var path := "res://assets/ui/fonts/%s.ttf" % name
	return load(path) as Font if ResourceLoader.exists(path) else fallback


func _optional_texture(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _draw_crop(texture: Texture2D, rect: Rect2, anchor := Vector2(0.5, 0.5), tint := Color.WHITE) -> void:
	var source := texture.get_size()
	var scale_to_cover := maxf(rect.size.x / source.x, rect.size.y / source.y)
	var cropped := rect.size / scale_to_cover
	draw_texture_rect_region(texture, rect, Rect2((source - cropped) * anchor, cropped), tint)


func _stage_action(index: int) -> StringName:
	return StringName("stage_%d" % index)


func _menu_area(view: Vector2) -> Rect2:
	var width := minf(1200, view.x - 54)
	return Rect2((view.x - width) / 2.0, (view.y - UI_HEIGHT) / 2.0, width, UI_HEIGHT)


func _stage_rect(view: Vector2, index: int) -> Rect2:
	var area := _menu_area(view)
	var width := (area.size.x - 4 * 10) / 5.0
	return Rect2(area.position + Vector2(index * (width + 10), 415), Vector2(width, 244))


func _position_card(action: StringName, rect: Rect2) -> void:
	var button := buttons[action]
	var clear_style := _button_style(Color.TRANSPARENT)
	clear_style.border_color = Color.TRANSPARENT
	var hover := _button_style(Color(1, 1, 1, 0.04))
	hover.border_color = SUBTLE
	hover.set_border_width_all(2)
	button.add_theme_stylebox_override("normal", clear_style)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	_position_button(action, "", rect)


func _summary(index: int) -> Dictionary:
	return _display.stage_summaries[index] if index >= 0 and index < _display.stage_summaries.size() else {}


func _stage_length(index: int) -> float:
	var summary := _summary(index)
	return float(summary.get("timed_length", summary.get("length", 0.0)))


func _surface(index: int) -> String:
	var en := ["Mountain gravel", "Forest gravel", "Rocky gravel", "Wet gravel", "Uphill gravel"]
	var ru := ["Горный гравий", "Лесной гравий", "Каменистый гравий", "Мокрый гравий", "Горный серпантин"]
	return (ru if _interface_language == "ru" else en)[index]


func _mode_description() -> String:
	if not _arcade_mode:
		return _localized("Race against the clock. Beat your best time.\nChase your personal ghost on every stage.", "Гонка на время. Побейте свой рекорд.\nСоревнуйтесь со своим призраком на этапе.")
	var bonus := _display.arcade_checkpoint_bonus
	var last := _display.arcade_last_checkpoint_bonus
	var rules := _localized("+%d s per checkpoint", "+%d с за отсечку") % bonus
	if bonus != last:
		rules = _localized("+%d×3 / +%d s", "+%d×3 / +%d с") % [bonus, last]
	return _localized("Start with 60 seconds. Drive as far as you can.\nCheckpoint bonus: ", "60 секунд на старте. Проедьте как можно дальше.\nБонусы за отсечки: ") + rules


func _ghost_label(ghost_time: float) -> String:
	return _localized("Ghost available", "Призрак доступен") if ghost_time > 0 else _localized("No ghost recorded", "Призрака пока нет")


func _prepare_card_routes(summaries: Array[Dictionary]) -> void:
	_card_routes.clear()
	_card_heights.clear()
	for summary in summaries:
		var points: PackedVector3Array = summary.get("points", PackedVector3Array())
		var contour := PackedVector2Array()
		var elevation := PackedVector2Array()
		if not points.is_empty():
			var bounds := Rect2(Vector2(points[0].x, points[0].z), Vector2.ZERO)
			var low := points[0].y
			var high := low
			for point in points:
				bounds = bounds.expand(Vector2(point.x, point.z))
				low = minf(low, point.y)
				high = maxf(high, point.y)
			var maximum := maxf(1.0, maxf(bounds.size.x, bounds.size.y))
			var distance := 0.0
			var length := maxf(float(summary.get("length", 1.0)), 1.0)
			var step := maxi(1, points.size() / 96)
			for i in points.size():
				if i > 0:
					distance += points[i].distance_to(points[i - 1])
				if i % step != 0 and i != points.size() - 1:
					continue
				var point := points[i]
				contour.append((Vector2(point.x, point.z) - bounds.get_center()) / maximum)
				elevation.append(Vector2(clampf(distance / length, 0, 1), 1.0 - (point.y - low) / maxf(high - low, 1.0)))
		_card_routes.append(contour)
		_card_heights.append(elevation)


func _draw_stage_contour(index: int, rect: Rect2, color: Color) -> void:
	if index >= _card_routes.size() or _card_routes[index].size() < 2:
		return
	var points := PackedVector2Array()
	var scale_to_fit := minf(rect.size.x, rect.size.y) * 0.91
	for point in _card_routes[index]:
		points.append(rect.get_center() + point * scale_to_fit)
	draw_polyline(points, Color(0.06, 0.06, 0.06, 0.88), 5.5, true)
	draw_polyline(points, color, 2.4, true)
	draw_circle(points[0], 3.4, PAPER, true, -1, true)
	draw_circle(points[-1], 3.4, GOLD, false, 1.6, true)


func _draw_stage_profile(index: int, rect: Rect2) -> void:
	if index >= _card_heights.size() or _card_heights[index].size() < 2:
		return
	var points := PackedVector2Array()
	for point in _card_heights[index]:
		points.append(rect.position + point * rect.size)
	var filled := points.duplicate()
	filled.append(Vector2(points[-1].x, rect.end.y + 1))
	filled.append(Vector2(points[0].x, rect.end.y + 1))
	draw_colored_polygon(filled, Color(0.97, 0.83, 0.32, 0.18))
	draw_polyline(points, GOLD, 1.8, true)
	draw_line(Vector2(rect.position.x, rect.end.y), rect.end, HAIRLINE)


func _draw_stage_card(view: Vector2, index: int) -> void:
	var rect := _stage_rect(view, index)
	var selected := index == _stage_index
	_panel(rect, Color("#252827") if selected else Color("#1c1f1e"))
	var scenic := Rect2(rect.position + Vector2(3, 3), Vector2(rect.size.x - 6, 100))
	var texture := _stage_images[index] if index < _stage_images.size() else null
	_draw_crop(texture if texture != null else COVER, scenic)
	_panel(scenic, Color(0.025, 0.03, 0.03, 0.23))
	_draw_stage_contour(index, Rect2(scenic.position + Vector2(scenic.size.x - 75, 11), Vector2(64, 80)), PAPER)
	var name: String = _display.stage_names[index]
	var left := rect.position.x + 10
	var y := rect.position.y
	_text(Vector2(left, y + 21), "%02d" % (index + 1), 18, GOLD, mono_font)
	_text(Vector2(left, y + 126), name, _fit_text(name, rect.size.x - 20, 21, bold_font), PAPER, bold_font)
	_text(Vector2(left, y + 146), _surface(index), _fit_text(_surface(index), rect.size.x - 20, 14, normal_font), SUBTLE, normal_font)
	_text(Vector2(left, y + 165), _localized("%.2f km", "%.2f км") % (_stage_length(index) / 1000.0), 14, GOLD, mono_font)
	_draw_stage_profile(index, Rect2(Vector2(left, y + 174), Vector2(rect.size.x - 20, 22)))
	var summary := _summary(index)
	var pb := float(summary.get("best_time", 0.0))
	var ghost_time := float(summary.get("ghost_time", 0.0))
	var best := _localized("PB  ", "РЕКОРД  ") + (format_time(pb) if pb > 0 else "—")
	if _arcade_mode:
		var distance := int(summary.get("arcade_distance", -1))
		best = _localized("BEST  ", "РЕКОРД  ") + (_localized("%d m", "%d м") % distance if distance >= 0 else "—")
		if distance < 0:
			_text(Vector2(left, y + 233), _localized("No Arcade runs", "Нет заездов аркады"), 14, SUBTLE, bold_font)
	else:
		var ghost_label := _ghost_label(ghost_time)
		_text(Vector2(left, y + 233), ghost_label, _fit_text(ghost_label, rect.size.x - 20, 14, bold_font), GHOST_CYAN if ghost_time > 0 else SUBTLE, bold_font)
	_text(Vector2(left, y + 214), best, _fit_text(best, rect.size.x - 20, 15, mono_font), PAPER, mono_font)
	draw_rect(rect, GOLD if selected else HAIRLINE, false, 3.0 if selected else 1.0)
	if selected:
		_panel(Rect2(rect.position, Vector2(rect.size.x, 4)), GOLD)


func _process(delta: float) -> void:
	if _transition_time > 0.0:
		_transition_time = maxf(0.0, _transition_time - delta)
		_transition.color = Color(INK, _transition_time / 0.15 * 0.55)
		if _transition_time <= 0.0:
			_transition.hide()
	if _background_blend > 0.0:
		_background_blend = maxf(0.0, _background_blend - delta)
		queue_redraw()
	if _phase == Phase.GARAGE and absf(_rotation_axis) > 0.0 and is_instance_valid(showroom):
		showroom.rotate_preview(_rotation_axis * delta * 2.2)
	if _bonus_animation > 0.0:
		_bonus_animation = maxf(0.0, _bonus_animation - delta)
		queue_redraw()
	if _record_animation > 0.0:
		_record_animation = maxf(0.0, _record_animation - delta)
		queue_redraw()


func _stage_name() -> String:
	if _stage_index >= 0 and _stage_index < _display.stage_names.size():
		return _display.stage_names[_stage_index]
	return _localized("High Pass", "Высокий перевал")


func _fit_text(value: String, max_width: float, points: int, font: Font) -> int:
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	return floori(points * minf(1.0, max_width / maxf(width, 1.0)))


func _draw_instruments(view: Vector2) -> void:
	var top := Vector2(32, 27)
	_panel(Rect2(top, Vector2(216, 84)), PANEL)
	_panel(Rect2(top, Vector2(3, 84)), GOLD)
	_text(top + Vector2(15, 24), _stage_name().to_upper(), _fit_text(_stage_name().to_upper(), 182, 12, bold_font), GOLD, bold_font)
	if _arcade_mode:
		var low := _display.arcade_remaining <= 10.0
		var timer_color := Color("#f39984") if low else GOLD
		_text(top + Vector2(12, 58), format_arcade_time(_display.arcade_remaining), 32, timer_color, mono_font)
		_text(top + Vector2(131, 57), _localized("LEFT", "ОСТАЛОСЬ"), 10, timer_color, bold_font)
	else:
		_text(top + Vector2(12, 58), format_time(_display.total_time), 28, PAPER, mono_font)
	_panel(Rect2(top + Vector2(13, 71), Vector2(190, 3)), HAIRLINE)
	var progress_width := 190.0 * clampf(_display.stage_progress, 0.0, 1.0)
	_panel(Rect2(top + Vector2(13, 71), Vector2(progress_width, 3)), GOLD)
	if _arcade_mode and _full_hud:
		_panel(Rect2(top + Vector2(0, 92), Vector2(216, 78)), PANEL)
		_text(top + Vector2(12, 111), _localized("DISTANCE", "ДИСТАНЦИЯ"), 12, SUBTLE, bold_font)
		var next_bonus := _display.arcade_last_checkpoint_bonus if _display.checkpoint == 3 else _display.arcade_checkpoint_bonus
		var bonus_label := _localized("FINISH", "ФИНИШ") if _display.checkpoint == 4 else _localized("NEXT +%d S", "СЛЕД. +%d С") % next_bonus
		_text(top + Vector2(126, 111), bonus_label, 10, GOLD, bold_font)
		_text(top + Vector2(12, 134), _localized("%d M", "%d М") % _display.arcade_distance, 23, PAPER, mono_font)
		_text(top + Vector2(12, 158), _localized("CHECKPOINTS   %d / 4", "ОТСЕЧКИ   %d / 4") % _display.checkpoint, 13, GOLD, bold_font)
		if _display.arcade_remaining <= 10.0 and _phase == Phase.RACING:
			_panel(Rect2(top + Vector2(0, 174), Vector2(216, 27)), Color("#8d3c31"))
			_center(top + Vector2(108, 192), _localized("TIME RUNNING OUT", "ВРЕМЯ НА ИСХОДЕ"), 12, PAPER, bold_font)
	elif _display.has_split_delta and _full_hud:
		_panel(Rect2(top + Vector2(0, 92), Vector2(216, 58)), PANEL)
		var split_label := _localized("VS PRIOR RUN  %d/4", "К ПРЕД. ЗАЕЗДУ  %d/4") % _display.checkpoint \
			if _display.checkpoint <= 4 else _localized("VS PRIOR RUN  ·  FINISH", "К ПРЕД. ЗАЕЗДУ  ·  ФИНИШ")
		_text(top + Vector2(15, 110), split_label, 12, SUBTLE, bold_font)
		_text(top + Vector2(12, 138), format_delta(_display.split_delta), 20,
			_delta_color(_display.split_delta), mono_font)
	elif _display.has_ghost and _full_hud and (_phase == Phase.RACING or _phase == Phase.COUNTDOWN):
		_panel(Rect2(top + Vector2(0, 92), Vector2(216, 26)), PANEL)
		_text(top + Vector2(12, 110), _localized("GHOST", "ПРИЗРАК") + "   " + format_time(_display.ghost_time), 12, GHOST_CYAN, bold_font)
	if headlights:
		var lamp := Vector2(view.x - 170.0, 27.0)
		_panel(Rect2(lamp, Vector2(82.0, 43.0)), PANEL)
		var light_label := _localized("LB  LIGHTS", "LB  ФАРЫ") if _input_mode == "gamepad" else _localized("H  LIGHTS", "H  ФАРЫ")
		_text(lamp + Vector2(11.0, 27.0), light_label, 12, Color("#b9dba7"), bold_font)
	var counting_down := _phase == Phase.COUNTDOWN
	var racing := _phase == Phase.RACING
	if counting_down or (_display.show_start_signal and racing):
		var start_text := str(_display.countdown_number) if counting_down else _localized("GO!", "СТАРТ!")
		_center(view * Vector2(0.5, 0.443), start_text,
			101 if counting_down else 55, GOLD, title_font if counting_down else bold_font, true)
	elif racing and (_display.pace_note_level > 0 or _display.pace_note_kind not in ["", "turn"]):
		_draw_note(view.x * 0.5)
	var notice := _display.notice
	if racing and not notice.is_empty() and _bonus_animation <= 0.0:
		var label_size := bold_font.get_string_size(notice, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var banner := Rect2(view.x * 0.5 - (label_size + 36.0) * 0.5, 102, label_size + 36.0, 31)
		_panel(banner, PANEL)
		_center(Vector2(view.x * 0.5, banner.position.y + 20), notice, 14, GOLD, bold_font)
	if _bonus_animation > 0.0 and racing:
		var fraction := 1.0 - _bonus_animation / 1.8
		var rise := 14.0 * minf(1.0, fraction * 2.0)
		var alpha := minf(1.0, _bonus_animation * 3.0)
		var bonus := _localized("+%d S", "+%d С") % _display.checkpoint_bonus
		var color := Color(GOLD, alpha)
		_center(Vector2(view.x / 2.0, 151 - rise), bonus, 37, color, title_font, true)
		_center(Vector2(view.x / 2.0, 175 - rise), _localized("CHECKPOINT", "ОТСЕЧКА"), 15, Color(PAPER, alpha), bold_font, true)
	if _full_hud:
		_draw_map(Vector2(32, view.y - 136))
	_draw_speed(Vector2(view.x - 222, view.y - 136))


func _draw_note(mid_x: float) -> void:
	if _display.pace_note_kind not in ["", "turn"]:
		_draw_hazard_note(mid_x, _display.pace_note_kind)
		return
	var left := _display.pace_note_is_left
	var start := Vector2(mid_x - 89, 26)
	_panel(Rect2(start, Vector2(178, 65)), PANEL)
	_panel(Rect2(start, Vector2(3, 65)), GOLD)
	var sign_x := -1.0 if left else 1.0
	var severity := clampi(_display.pace_note_level, 1, 6)
	var caution := Color("#ec806a") if severity <= 2 else (GOLD if severity <= 4 else Color("#c9d8af"))
	var angle := deg_to_rad(lerpf(160.0, 22.0, (severity - 1) / 5.0)) * sign_x
	var arrow_origin := start + Vector2(32 - sign_x * 8, 41)
	var tip_dir := Vector2.UP.rotated(angle)
	var bend := arrow_origin + Vector2(0, -15)
	var tip := bend + tip_dir * 19
	draw_polyline(PackedVector2Array([arrow_origin, bend, tip]), caution, 4.4, true)
	draw_polyline(PackedVector2Array([tip - tip_dir.rotated(0.55) * 10, tip, tip - tip_dir.rotated(-0.55) * 10]),
		caution, 4.4, true)
	var direction := _localized("LEFT", "ЛЕВЫЙ") if left else _localized("RIGHT", "ПРАВЫЙ")
	var rounded_distance := maxi(0, roundi(_display.pace_note_distance / 10.0)) * 10
	_text(start + Vector2(65, 25), "%s %d" % [direction, _display.pace_note_level], 15, PAPER, bold_font)
	_text(start + Vector2(65, 48), _localized("%d M", "%d М") % rounded_distance, 16, GOLD, mono_font)


func _draw_hazard_note(mid_x: float, kind: String) -> void:
	var start := Vector2(mid_x - 114, 26)
	var icon := start + Vector2(35, 33)
	_panel(Rect2(start, Vector2(228, 65)), PANEL)
	_panel(Rect2(start, Vector2(3, 65)), GOLD)
	var label := ""
	var profile := PackedVector2Array()
	match kind:
		"jump":
			label = _localized("JUMP", "ПРЫЖОК")
			profile = PackedVector2Array([Vector2(-20, 12), Vector2(-8, 12), Vector2(8, -3), Vector2(20, 12)])
			draw_arc(icon + Vector2(3, 9), 22, -2.65, -0.54, 14, GOLD, 2, true)
		"pit", "water_pit":
			label = _localized("PIT", "ЯМА") if kind == "pit" else _localized("WATER PIT", "ЯМА С ВОДОЙ")
			profile = PackedVector2Array([Vector2(-22, -7), Vector2(-12, -7), Vector2(-6, 10), Vector2(6, 10), Vector2(12, -7), Vector2(22, -7)])
			if kind == "water_pit":
				_water_icon(icon + Vector2(0, 0), 12)
		"uphill", "downhill":
			label = _localized("UPHILL", "ПОДЪЁМ") if kind == "uphill" else _localized("DOWNHILL", "СПУСК")
			var sign_y := -1.0 if kind == "uphill" else 1.0
			profile = PackedVector2Array([Vector2(-21, -sign_y * 10 + 7), Vector2(21, sign_y * 10 + 7)])
			draw_polyline(PackedVector2Array([icon + Vector2(-15, -sign_y * 8 - 5), icon + Vector2(15, sign_y * 8 - 5),
				icon + Vector2(7, sign_y * 8 - 5)]), GOLD, 2.5, true)
			draw_line(icon + Vector2(15, sign_y * 8 - 5), icon + Vector2(13, sign_y * 8 - 13), GOLD, 2.5, true)
		"puddle":
			label = _localized("PUDDLE", "ЛУЖА")
			_water_icon(icon, 42)
		"keep_left", "keep_right":
			var side := -1.0 if kind == "keep_left" else 1.0
			label = _localized("ROCKS: KEEP LEFT", "КАМНИ: ЛЕВЕЕ") if side < 0.0 else _localized("ROCKS: KEEP RIGHT", "КАМНИ: ПРАВЕЕ")
			profile = PackedVector2Array([Vector2(-side * 10, 16), Vector2(side * 12, -8), Vector2(side * 12, -18)])
			draw_polyline(PackedVector2Array([icon + Vector2(side * 3, -9), icon + Vector2(side * 12, -18),
				icon + Vector2(side * 21, -9)]), GOLD, 3.0, true)
			draw_circle(icon + Vector2(-side * 10, -4), 6.0, SUBTLE, true, -1, true)
		_:
			label = _localized("CAUTION", "ВНИМАНИЕ")
			profile = PackedVector2Array([Vector2(-19, 14), Vector2(0, -18), Vector2(19, 14), Vector2(-19, 14)])
	for index in profile.size():
		profile[index] += icon
	if profile.size() >= 2:
		draw_polyline(profile, GOLD, 3.0, true)
	_text(start + Vector2(69, 25), label, _fit_text(label, 150, 14, bold_font), PAPER, bold_font)
	var rounded_distance := maxi(0, roundi(_display.pace_note_distance / 10.0)) * 10
	_text(start + Vector2(69, 48), _localized("%d M", "%d М") % rounded_distance, 16, GOLD, mono_font)


func _water_icon(origin: Vector2, width: float) -> void:
	for row in 2:
		var wave := PackedVector2Array()
		for index in 7:
			wave.append(origin + Vector2((index / 6.0 - 0.5) * width, (index % 2) * 3 + row * 6 - 3))
		draw_polyline(wave, GHOST_CYAN, 1.8, true)


func _draw_map(position: Vector2, preview := false) -> void:
	if route.size() < 2:
		return
	_panel(Rect2(position, Vector2(157, 106)), PANEL)
	var origin := position + Vector2(78.5, 48.0)
	var progress := 0.0 if preview else _display.stage_progress
	var timed_length := float(_display.gates[-1]) if not _display.gates.is_empty() else route_length
	var current_distance := progress * timed_length
	for i in range(1, route.size()):
		var road_color := GOLD if route_distances[i] <= current_distance else Color("#aab9ae")
		draw_line(origin + route[i - 1], origin + route[i], road_color, 2.2, true)
	if not preview:
		for i in _display.gates.size():
			var checkpoint_distance := _display.gates[i]
			var gate_point := origin + _route_point(checkpoint_distance)
			var color := GOLD if i == _display.checkpoint else (Color("#b9dba7") if i < _display.checkpoint else PAPER)
			draw_circle(gate_point, 5.0 if i == _display.checkpoint else 3.0, INK, true, -1, true)
			draw_circle(gate_point, 4.5 if i == _display.checkpoint else 2.8, color, false, 2.0, true)
	var cursor := clampi(route_distances.bsearch(current_distance), 1, route_distances.size() - 1)
	var fraction := inverse_lerp(route_distances[cursor - 1], route_distances[cursor], current_distance)
	var point := route[cursor - 1].lerp(route[cursor], clampf(fraction, 0.0, 1.0))
	draw_circle(origin + route[0], 2.8, SUBTLE, true, -1, true)
	draw_circle(origin + route[-1], 2.8, PAPER, true, -1, true)
	if _display.show_ghost_progress and not preview:
		var ghost_distance := _display.ghost_progress * timed_length
		var ghost_cursor := clampi(route_distances.bsearch(ghost_distance), 1, route_distances.size() - 1)
		var ghost_fraction := inverse_lerp(route_distances[ghost_cursor - 1], route_distances[ghost_cursor], ghost_distance)
		var ghost_point := route[ghost_cursor - 1].lerp(route[ghost_cursor], clampf(ghost_fraction, 0.0, 1.0))
		draw_circle(origin + ghost_point, 6.2, GHOST_CYAN, false, 1.7, true)
	draw_circle(origin + point, 4.1, GOLD, true, -1, true)
	var map_label := _localized("ROUTE", "МАРШРУТ") if preview else _localized("NEXT %d m", "ДО %d м") % roundi(_display.remaining_distance)
	_text(position + Vector2(9, 98), map_label, 12, PAPER, mono_font)


func _route_point(distance: float) -> Vector2:
	var cursor := clampi(route_distances.bsearch(distance), 1, route_distances.size() - 1)
	var fraction := inverse_lerp(route_distances[cursor - 1], route_distances[cursor], distance)
	return route[cursor - 1].lerp(route[cursor], clampf(fraction, 0.0, 1.0))


func _draw_speed(position: Vector2) -> void:
	_panel(Rect2(position, Vector2(190, 106)), PANEL)
	var speed := _display.speed_kph
	var speed_text := "%03d" % roundi(speed)
	_text(position + Vector2(11, 60), speed_text, 49, PAPER, title_font)
	_text(position + Vector2(12, 80), _localized("KM/H", "КМ/Ч"), 12, SUBTLE, bold_font)
	var gear := _display.gear
	var gear_text := "R" if gear < 0 else ("N" if gear == 0 else str(gear))
	_center(position + Vector2(151, 63), gear_text, 36, GOLD, title_font)
	_center(position + Vector2(151, 80), _localized("GEAR", "ПЕР."), 11, SUBTLE, bold_font)
	if not _full_hud:
		return
	_text(position + Vector2(10, 15), "RPM", 10, SUBTLE, mono_font)
	_text(position + Vector2(77, 15), "%04d" % roundi(_display.engine_rpm), 12, PAPER, mono_font)
	var rpm_ratio := clampf(_display.engine_rpm / maxf(_display.redline_rpm, 1.0), 0.0, 1.0)
	for i in 12:
		var active := (i + 1) / 12.0 <= rpm_ratio
		var color := Color("#f39984") if i >= 10 else GOLD
		_panel(Rect2(position + Vector2(12 + i * 14, 93), Vector2(11, 4)), color if active else HAIRLINE)


func _draw_pause(view: Vector2) -> void:
	_panel(Rect2(Vector2.ZERO, view), Color(0.025, 0.035, 0.03, 0.67))
	var center := view * 0.5
	_panel(Rect2(center - Vector2(219, 156), Vector2(438, 397)), INK)
	_panel(Rect2(center - Vector2(219, 156), Vector2(438, 3)), GOLD)
	_center(center + Vector2(0, -111), _stage_name().to_upper(), 13, GOLD, bold_font)
	_center(center + Vector2(0, -41), _localized("Paused", "Пауза"), 53, PAPER, bold_font)
	var shortcuts := _localized("R  restart   ·   C  camera   ·   H  lights   ·   M  sound", "R  заново   ·   C  камера   ·   H  фары   ·   M  звук")
	if _input_mode == "gamepad":
		shortcuts = _localized("SELECT  restart   ·   Y  camera   ·   LB  lights", "SELECT  заново   ·   Y  камера   ·   LB  фары")
	_center(center + Vector2(0, 9), shortcuts, 15, SUBTLE, normal_font)


func _draw_results(view: Vector2) -> void:
	_panel(Rect2(Vector2.ZERO, view), Color(0.025, 0.035, 0.03, 0.76))
	var center := view * 0.5
	var frame := Rect2(center - Vector2(323, 310), Vector2(646, 620))
	_panel(frame, INK)
	_panel(Rect2(frame.position, Vector2(frame.size.x, 3)), GOLD)
	var heading := _localized("NEW RECORD", "НОВЫЙ РЕКОРД") if _display.new_record else _stage_name().to_upper()
	_center(center + Vector2(0, -257), heading, 21, GOLD, bold_font)
	var rank := _localized("RANK %d / 10", "МЕСТО %d / 10") % (_display.time_rank + 1) if _display.time_rank >= 0 else _localized("OUTSIDE TOP 10", "ВНЕ ТОП-10")
	_text(center + Vector2(-288, -230), rank, 14, GOLD if _display.time_rank >= 0 else SUBTLE, mono_font)
	if _display.new_record:
		_draw_celebration(center + Vector2(0, -267), 291)
	_center(center + Vector2(0, -197), _localized("FINISHED", "ФИНИШ"), 48, PAPER, title_font)
	_center(center + Vector2(0, -125), format_time(_display.total_time), 61, PAPER, mono_font)
	var pb := _localized("PERSONAL BEST  ", "РЕКОРД  ") + format_time(_display.best_time)
	_center(center + Vector2(0, -89), pb, 18, GOLD, mono_font)
	if _display.previous_best > 0.0:
		var delta_time := _display.total_time - _display.previous_best
		var comparison := _localized("VS PREVIOUS BEST  ", "К ПРЕЖНЕМУ РЕКОРДУ  ") + format_delta(delta_time)
		_center(center + Vector2(0, -59), comparison, 16, _delta_color(delta_time), mono_font)
	if _display.penalty > 0.0:
		_center(center + Vector2(0, -31), _localized("PENALTY +%.0f S", "ШТРАФ +%.0f С") % _display.penalty, 14, SUBTLE, bold_font)
	_draw_sectors(center + Vector2(-286, -2), 572, _display.run_splits, _display.comparison_splits)
	draw_line(center + Vector2(-291, 218), center + Vector2(291, 218), HAIRLINE)


func _draw_sectors(origin: Vector2, width: float, splits: PackedFloat32Array, comparison: PackedFloat32Array) -> void:
	var reference := not comparison.is_empty()
	var left_title := _localized("SECTOR TIMES", "ВРЕМЯ СЕКТОРОВ")
	_text(origin, left_title, 15, SUBTLE, bold_font)
	_text(origin + Vector2(width * 0.40, 0), _localized("ELAPSED", "СУММАРНО"), 13, SUBTLE, bold_font)
	if reference:
		_text(origin + Vector2(width * 0.70, 0), _localized("VS PRIOR RUN", "К ПРЕЖНЕМУ"), 13, SUBTLE, bold_font)
	if splits.is_empty():
		_text(origin + Vector2(0, 38), _localized("No timed sectors available.", "Нет записанных отсечек."), 18, PAPER, normal_font)
		return
	for i in splits.size():
		var y := 12 + i * 35
		var sector_time := splits[i] - (splits[i - 1] if i > 0 else 0.0)
		_panel(Rect2(origin + Vector2(0, y), Vector2(width, 32)), Color("#2b302e") if i % 2 == 0 else INK)
		_text(origin + Vector2(8, y + 23), "%02d" % (i + 1), 16, GOLD, mono_font)
		_text(origin + Vector2(44, y + 23), format_time(sector_time), 17, PAPER, mono_font)
		_text(origin + Vector2(width * 0.40, y + 23), format_time(splits[i]), 17, PAPER, mono_font)
		if i < comparison.size():
			var reference_section := comparison[i] - (comparison[i - 1] if i > 0 else 0.0)
			var delta_time := sector_time - reference_section
			_text(origin + Vector2(width * 0.70, y + 23), format_delta(delta_time), 16, _delta_color(delta_time), mono_font)


func _draw_celebration(origin: Vector2, extent: float) -> void:
	var pulse := 0.65 + 0.35 * sin(_record_animation * 8.0) if _record_animation > 0.0 else 1.0
	for side in [-1.0, 1.0]:
		for row in 2:
			for column in 4:
				if (row + column) % 2 != 0:
					continue
				var p := origin + Vector2(side * (extent - 10 * column) - 3, row * 9)
				_panel(Rect2(p, Vector2(8, 8)), Color(GOLD, pulse))


func _draw_time_records(view: Vector2) -> void:
	_draw_cover(view)
	_panel(Rect2(Vector2.ZERO, view), Color(0.025, 0.035, 0.03, 0.76))
	var center := view * 0.5
	_panel(Rect2(center - Vector2(464, 310), Vector2(928, 620)), INK)
	_panel(Rect2(center - Vector2(464, 310), Vector2(928, 3)), GOLD)
	_text(center + Vector2(-428, -254), _localized("Records", "Рекорды"), 42, PAPER, title_font)
	var summary := _summary(_stage_index)
	var best := float(summary.get("best_time", 0.0))
	var ghost_time := float(summary.get("ghost_time", 0.0))
	_text(center + Vector2(-428, -115), _localized("PERSONAL BEST  ", "РЕКОРД  ") + (format_time(best) if best > 0.0 else "—"), 20, PAPER, mono_font)
	_text(center + Vector2(133, -115), _ghost_label(ghost_time), 16, GHOST_CYAN if ghost_time > 0 else SUBTLE, bold_font)
	var cols := [-428.0, -365.0, -111.0, 141.0, 285.0]
	var headers := [_localized("POS", "МЕСТО"), _localized("PLAYER", "ИГРОК"), _localized("CAR", "АВТОМОБИЛЬ"), _localized("DATE", "ДАТА"), _localized("TIME", "ВРЕМЯ")]
	for i in cols.size():
		_text(center + Vector2(cols[i], -87), headers[i], 14, SUBTLE, bold_font)
	var rows := _display.time_attack_rows
	if rows.is_empty():
		_center(center + Vector2(0, 24), _localized("No timed runs on this stage yet", "На этом этапе пока нет результатов"), 25, PAPER, bold_font)
		_center(center + Vector2(0, 58), _localized("Finish a Time Attack run to set a record and unlock your ghost.", "Финишируйте, чтобы установить рекорд и записать призрака."), 17, SUBTLE, normal_font)
	for index in mini(rows.size(), 10):
		var row := rows[index]
		var y := -75.0 + index * 28.0
		var player := String(row.get("name", ""))
		var own := not player.is_empty() and player == _effective_player_name()
		var shade := Color("#473e24") if own else (Color("#2b302e") if index % 2 == 0 else INK)
		_panel(Rect2(center + Vector2(-435, y), Vector2(870, 26)), shade)
		var color := GOLD if index < 3 or own else PAPER
		var car := String(row.get("car", ""))
		var date := String(row.get("date", ""))
		_text(center + Vector2(cols[0], y + 19), "%02d" % (index + 1), 15, color, mono_font)
		for i in 3:
			var value: String = [player, car, date][i]
			if value.is_empty():
				value = "—"
			var available: float = cols[i + 2] - cols[i + 1] - 14
			_text(center + Vector2(cols[i + 1], y + 19), _ellipsis(value, available, 17, bold_font), 17, color, bold_font)
		_text(center + Vector2(cols[4], y + 19), format_time(float(row.time)), 17, color, mono_font)
	draw_line(center + Vector2(-428, 222), center + Vector2(428, 222), HAIRLINE)
	_center(center + Vector2(-12, 266), _records_hint(), 14, SUBTLE, bold_font)
	_record_hover(center, rows, -75.0, 28.0, 240.0, 238.0)


func _effective_player_name() -> String:
	return _localized("Player", "Игрок") if _player_name.is_empty() else _player_name


func _records_hint() -> String:
	return _localized("D-PAD · A Select · B Back", "D-PAD · A Выбор · B Назад") if _input_mode == "gamepad" else _localized("TAB / ARROWS · ENTER · ESC", "TAB / СТРЕЛКИ · ENTER · ESC")


func _draw_arcade_table(view: Vector2, finished: bool) -> void:
	if not finished:
		_draw_cover(view)
	_panel(Rect2(Vector2.ZERO, view), Color(0.025, 0.035, 0.03, 0.76))
	var center := view * 0.5
	_panel(Rect2(center - Vector2(464, 310), Vector2(928, 620)), INK)
	_panel(Rect2(center - Vector2(464, 310), Vector2(928, 3)), GOLD)
	var heading := _localized("Records", "Рекорды")
	if finished:
		heading = _localized("Finished", "Финиш") if _display.arcade_finished else _localized("Time's up", "Время вышло")
	_text(center + Vector2(-428, -254), heading, 42, PAPER, title_font)
	var rules := _localized("60 S START  ·  +%d S / CHECKPOINT", "60 С НА СТАРТЕ  ·  +%d С / ОТСЕЧКА") % _display.arcade_checkpoint_bonus
	if _display.arcade_checkpoint_bonus != _display.arcade_last_checkpoint_bonus:
		rules = _localized("60 S START  ·  +%d S × 3  ·  LAST +%d S", "60 С НА СТАРТЕ  ·  +%d С × 3  ·  ПОСЛ. +%d С") % [_display.arcade_checkpoint_bonus, _display.arcade_last_checkpoint_bonus]
	var rules_size := bold_font.get_string_size(rules, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	_text(center + Vector2(428 - rules_size, -254), rules, 15, GOLD, bold_font)
	if finished:
		_text(center + Vector2(-428, -222), _stage_name().to_upper() + "   ·   " + _display.arcade_player_name, 15, GOLD, bold_font)
		_text(center + Vector2(-428, -183), _localized("%d M   ·   %d / 4 CHECKPOINTS   ·   %.3f S LEFT", "%d М   ·   ОТСЕЧКИ %d / 4   ·   %.3f С ОСТАЛОСЬ") % [_display.arcade_distance, _display.checkpoint, _display.arcade_remaining], 25, PAPER, mono_font)
		var status := _localized("TOP 10  ·  #%d", "ТОП-10  ·  МЕСТО %d") % (_display.arcade_rank + 1) if _display.arcade_rank >= 0 else _localized("OUTSIDE THE TOP 10", "ВНЕ ТОП-10")
		_text(center + Vector2(-428, -153), status, 16, GOLD, bold_font)
		if not _display.previous_arcade_result.is_empty():
			var previous := _display.previous_arcade_result
			var diff := _display.arcade_distance - int(previous.distance)
			var comparison := _localized("VS PREVIOUS BEST  %s M", "К ПРЕЖНЕМУ РЕКОРДУ  %s М") % _signed_number(diff, 0)
			var comparison_value := float(diff)
			if diff == 0:
				var gate_diff := _display.checkpoint - int(previous.checkpoints)
				comparison = _localized("VS PREVIOUS BEST  %s CP", "К ПРЕЖНЕМУ РЕКОРДУ  %s ОТС.") % _signed_number(gate_diff, 0)
				comparison_value = float(gate_diff)
				if gate_diff == 0:
					comparison_value = _display.arcade_remaining - int(previous.remaining_ms) / 1000.0
					comparison = _localized("VS PREVIOUS BEST  %s S LEFT", "К ПРЕЖНЕМУ РЕКОРДУ  %s С ОСТ.") % _signed_number(comparison_value, 3)
			_text(center + Vector2(-190, -153), comparison, _fit_text(comparison, 618, 15, mono_font), _delta_color(-comparison_value), mono_font)
		if _display.new_record:
			_text(center + Vector2(236, -222), _localized("NEW RECORD", "НОВЫЙ РЕКОРД"), 19, GOLD, bold_font)
			_draw_celebration(center + Vector2(0, -304), 425)
		var split_label := _localized("SECTORS", "СЕКТОРЫ")
		var delta_label := _localized("VS PRIOR RUN", "К ПРЕЖНЕМУ")
		var times := _display.run_splits
		var compare := _display.comparison_splits
		for i in times.size():
			var sector := times[i] - (times[i - 1] if i > 0 else 0.0)
			split_label += "  %d. %s" % [i + 1, format_time(sector)]
			if i < compare.size():
				var previous_sector := compare[i] - (compare[i - 1] if i > 0 else 0.0)
				delta_label += "  %d. %s" % [i + 1, format_delta(sector - previous_sector)]
		if not times.is_empty():
			_text(center + Vector2(-428, -124), split_label, _fit_text(split_label, 856, 14, mono_font), PAPER, mono_font)
		if not compare.is_empty() and not times.is_empty():
			_text(center + Vector2(-428, -104), delta_label, _fit_text(delta_label, 856, 13, mono_font), SUBTLE, mono_font)
	else:
		_text(center + Vector2(-428, -113), _localized("Top 10 by distance, checkpoints and time remaining", "ТОП-10 по дистанции, отсечкам и оставшемуся времени"), 17, SUBTLE, normal_font)
	var columns := [-428.0, -366.0, -155.0, 64.0, 161.0, 254.0, 343.0]
	var widths := [50.0, 199.0, 207.0, 89.0, 81.0, 77.0, 85.0]
	var headers := [
		_localized("POS", "МЕСТО"), _localized("PLAYER", "ИГРОК"), _localized("CAR", "АВТОМОБИЛЬ"),
		_localized("DATE", "ДАТА"), _localized("DIST., M", "ДИСТ., М"),
		_localized("CP / 4", "ОТС. / 4"), _localized("LEFT, S", "ОСТ., С"),
	]
	var fonts: Array[Font] = [mono_font, bold_font, bold_font, mono_font, mono_font, mono_font, mono_font]
	var points := [16, 17, 16, 14, 16, 16, 16]
	var start_y := -88.0
	for index in columns.size():
		_text(center + Vector2(columns[index], start_y), headers[index], _fit_text(headers[index], widths[index], 13, bold_font), SUBTLE, bold_font)
	if _display.arcade_rows.is_empty():
		_center(center + Vector2(0, 36), _localized("No Arcade runs yet", "Заездов в аркаде пока нет"), 25, PAPER, bold_font)
		_center(center + Vector2(0, 70), _localized("Start this stage to set a distance record.", "Начните этап, чтобы установить рекорд дистанции."), 18, SUBTLE, normal_font)
	for index in mini(_display.arcade_rows.size(), 10):
		var y := start_y + 11 + index * 29.0
		var row: Dictionary = _display.arcade_rows[index]
		var current: bool = (finished and index == _display.arcade_rank) or (not finished and row.name == _effective_player_name())
		if current:
			_panel(Rect2(center + Vector2(-435, y), Vector2(870, 27)), Color("#4d4625"))
			draw_rect(Rect2(center + Vector2(-435, y), Vector2(870, 27)), GOLD, false, 1.0)
		elif index % 2 == 0:
			_panel(Rect2(center + Vector2(-435, y), Vector2(870, 27)), Color("#292e2b"))
		var color := GOLD if current or index < 3 else PAPER
		_text(center + Vector2(columns[0], y + 20), "%02d" % (index + 1), 16, color, mono_font)
		var recorded_car: String = row.car
		match recorded_car:
			"LANCIA DELTA HF INTEGRALE EVO 2", "LANZIA DELTRA HF":
				recorded_car = Catalog.create_spec(0).display_name
			"MITSUBARA LANCERRA EVO VI":
				recorded_car = Catalog.create_spec(3).display_name
			"FORDE ESCORA RS":
				recorded_car = Catalog.create_spec(5).display_name
		var values := [row.name, recorded_car, row.date, str(row.distance), str(row.checkpoints), "%.3f" % (row.remaining_ms / 1000.0)]
		for column in range(1, columns.size()):
			var value: String = values[column - 1]
			_text(center + Vector2(columns[column], y + 20), _ellipsis(value, widths[column], points[column], fonts[column]), points[column], color, fonts[column])
	draw_line(center + Vector2(-428, 222), center + Vector2(428, 222), HAIRLINE)
	if not finished:
		_center(center + Vector2(-12, 266), _records_hint(), 14, SUBTLE, bold_font)
	_record_hover(center, _display.arcade_rows, start_y + 11, 29.0, widths[1], widths[2])


func _ellipsis(value: String, width: float, points: int, font: Font) -> String:
	if font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x <= width:
		return value
	var abbreviated := value
	while not abbreviated.is_empty() and font.get_string_size(abbreviated + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > width:
		abbreviated = abbreviated.left(abbreviated.length() - 1)
	return abbreviated + "…"


func _record_hover(center: Vector2, rows: Array[Dictionary], start: float, height: float, name_width: float, car_width: float) -> void:
	var mouse := get_local_mouse_position() / _ui_scale()
	var local := mouse - center
	if local.x < -365 or local.x > 135 or local.y < start:
		return
	var index := floori((local.y - start) / height)
	if index < 0 or index >= mini(rows.size(), 10):
		return
	var row := rows[index]
	var name := String(row.get("name", ""))
	var car_name := String(row.get("car", ""))
	if name == _ellipsis(name, name_width, 17, bold_font) and car_name == _ellipsis(car_name, car_width, 16, bold_font):
		return
	var description := name + "  /  " + car_name
	var width := minf(820.0, bold_font.get_string_size(description, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 30)
	var rect := Rect2(center + Vector2(clampf(local.x - 20, -432, 432 - width), start + index * height - 34), Vector2(width, 30))
	_panel(rect, Color("#292b28"))
	draw_rect(rect, GOLD, false, 1.0)
	_text(rect.position + Vector2(13, 21), description, _fit_text(description, width - 26, 18, bold_font), PAPER, bold_font)


func _signed_number(value: float, decimals: int) -> String:
	var prefix := "−" if value < 0.0 else ("+" if value > 0.0 else "±")
	return prefix + String.num(absf(value), decimals)


func _panel(rect: Rect2, color: Color) -> void:
	draw_rect(rect, color)


func _text(position: Vector2, value: String, points: int, color: Color, font: Font) -> void:
	draw_string(font, position, value, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)


func _center(position: Vector2, value: String, points: int, color: Color, font: Font,
		outline := false) -> void:
	var text_size := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	var baseline := position - Vector2(text_size.x * 0.5, 0)
	if outline:
		draw_string_outline(font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 9, INK)
	_text(baseline, value, points, color, font)


static func format_time(seconds: float) -> String:
	var millis := roundi(maxf(0.0, seconds) * 1000.0)
	@warning_ignore("integer_division")
	return "%02d:%02d.%03d" % [millis / 60000, (millis / 1000) % 60, millis % 1000]


static func format_arcade_time(seconds: float) -> String:
	return "%04.1f" % maxf(0.0, seconds)


static func format_delta(seconds: float) -> String:
	var sign_text := "−" if seconds <= -0.0005 else ("+" if seconds >= 0.0005 else "±")
	return "%s%s" % [sign_text, format_time(absf(seconds))]


static func _delta_color(seconds: float) -> Color:
	if seconds < -0.0005:
		return Color("#b9dba7")
	if seconds > 0.0005:
		return Color("#f0ad8e")
	return PAPER
