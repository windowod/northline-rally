extends "res://tests/smoke.gd"

const Ghost := preload("res://scripts/rally_ghost.gd")
const Sound := preload("res://scripts/rally_sound.gd")
const LEGACY_BEST := 73.01666666666381


func _run() -> void:
	game = MAIN.instantiate()
	game.record_path = OS.get_temp_dir().path_join("northline-02-test-%d.cfg" % OS.get_process_id())
	var legacy := ConfigFile.new()
	legacy.set_value("high_pass", "best_seconds", LEGACY_BEST)
	_check(legacy.save(game.record_path) == OK, "Create an original-format record")
	root.add_child(game)
	await _frames(4)
	_check(is_equal_approx(game.best_time, LEGACY_BEST) and not game.ghost.has_replay(), "Legacy records retain their time without a fabricated ghost")
	await _check_codriver()
	await _record_first_run()
	if game.phase != Rally.Phase.FINISHED:
		_finish_test()
		return
	await _check_saved_replay()
	await _check_replay_and_improve()
	if game.phase != Rally.Phase.FINISHED:
		_finish_test()
		return
	await _check_slower_result()
	_check_legacy_replay()
	_check_failed_save()
	_check_bad_replay()
	_finish_test()


func _check_codriver() -> void:
	var sound := game.sound
	var all_cues_valid := true
	for language in ["en", "ru"]:
		sound.codriver_language = language
		var left_cues: Array = Sound.LEFT_CUES if language == "en" else Sound.RU_LEFT_CUES
		var right_cues: Array = Sound.RIGHT_CUES if language == "en" else Sound.RU_RIGHT_CUES
		for side in [true, false]:
			for level in range(1, 7):
				var cues := left_cues if side else right_cues
				var clip: AudioStream = cues[level - 1]
				all_cues_valid = all_cues_valid and sound.speak_note(side, level)
				all_cues_valid = all_cues_valid and sound.codriver_player.stream == clip
				all_cues_valid = all_cues_valid and clip is AudioStreamOggVorbis and clip.get_length() > 0.35
				sound.stop_note()
	_check(all_cues_valid, "All twenty-four Russian and English OGG direction/severity recordings can be selected")
	sound.codriver_language = "en"
	_key(KEY_ENTER)
	await _frames(185)
	var note := game.pace_notes[0]
	var slow_distance := game._voice_lookahead(0, 30.0 / 3.6)
	var fast_distance := game._voice_lookahead(0, 100.0 / 3.6)
	_check(slow_distance < 45.0 and fast_distance > 70.0 and fast_distance < 150.0,
		"Voice lead distance grows with the car's speed")
	game._place_car(note.distance - 155.0)
	await _frames(2)
	_check(game.spoken_notes[0] == 0, "No voice cue before the lookahead")
	game._place_car(note.distance - 140.0)
	await _frames(2)
	_check(game.spoken_notes[0] == 0, "A slow approach does not trigger the old 150 m voice call")
	_key(KEY_M)
	await _frames(2)
	game._place_car(note.distance - 8.0)
	await _frames(2)
	_check(game.sound.muted and game.spoken_notes[0] == 0, "Mute suppresses an upcoming cue")
	_key(KEY_M)
	await _frames(3)
	var expected := Sound.LEFT_CUES if note.is_left else Sound.RIGHT_CUES
	_check(game.spoken_notes[0] == 1 and sound.codriver_player.stream == expected[note.level - 1],
		"Upcoming turn triggers the matching direction and severity")
	var first_cue := sound.codriver_player.stream
	await _frames(20)
	_check(game.spoken_notes[0] == 1 and sound.codriver_player.stream == first_cue,
		"Remaining in the call zone does not consume other notes")
	game._place_car(game.pace_notes[1].distance - 8.0)
	await _frames(2)
	_check(game.spoken_notes[1] == 0, "A second nearby cue waits for the first recording and its pause")
	_key(KEY_ESCAPE)
	await _frames(3)
	_check(game.phase == Rally.Phase.PAUSED and (not sound.codriver_player.playing or sound.codriver_player.stream_paused),
		"Pause freezes the voice channel")
	_key(KEY_ENTER)
	await _frames(2)
	_check(not sound.codriver_player.stream_paused, "Resume releases the voice channel")
	_key(KEY_R)
	await _frames(185)
	_check(game.spoken_notes[0] == 0 and not sound.codriver_player.playing, "Restart clears cue history and stops playback")


func _record_first_run() -> void:
	# Introduce one real recovery penalty before the complete drive.
	_movement(1.0, 0.0, 0.0)
	await _frames(165)
	_movement(0.0, 0.0, 0.0)
	_key(KEY_BACKSPACE)
	await _frames(2)
	_check(is_equal_approx(game.penalty, 3.0), "A recovery adds three seconds to the recorded timeline")
	await _drive_stage()
	_check(game.phase == Rally.Phase.FINISHED and not game.new_record and is_equal_approx(game.best_time, LEGACY_BEST),
		"A slower complete drive preserves the faster historic result")
	_check(game.ghost.has_replay() and game.ghost.best_vehicle == Rally.Car.Vehicle.DELTA, "The first valid finish captures a ghost even without beating the old record")
	_check(game.ghost.best_splits.size() == game.gates.size() and absf(game.ghost.best_splits[-1] - game.ghost.best_replay_time()) < 0.01,
		"All four checkpoints and finish are recorded in result time")
	_check(game.spoken_notes.count(1) == game.pace_notes.size(), "All scheduled turn cues are called during a complete drive")


func _check_saved_replay() -> void:
	var captured := game.ghost.best_samples.duplicate()
	var config := ConfigFile.new()
	_check(config.load(game.record_path) == OK, "Replay and record time share a readable save file")
	_check(is_equal_approx(float(config.get_value("high_pass", "best_seconds", 0.0)), LEGACY_BEST)
		and is_equal_approx(float(config.get_value("high_pass", "ghost_seconds", 0.0)), game.ghost.best_replay_time()),
		"A slower recorded ghost and an older record time persist independently")
	game.ghost.best_samples.clear()
	game.ghost.best_splits.clear()
	game._load_record()
	_check(game.ghost.best_samples == captured and game.ghost.has_replay(), "Reload restores the exact recorded visual samples")
	var cut_index := -1
	for index in range(Ghost.STRIDE, captured.size(), Ghost.STRIDE):
		if captured[index + Ghost.CUT] > 0.0:
			cut_index = index
			break
	_check(cut_index > 0 and absf(captured[cut_index] - captured[cut_index - Ghost.STRIDE] - 3.0) < 0.01,
		"The replay marks the recovery discontinuity and penalty duration")
	if cut_index < 0:
		return
	game.ghost.begin_run(game.car)
	game.ghost.advance(captured[cut_index] - 1.5, true)
	_check(not game.ghost.visible, "Ghost stays hidden during its recovery gap")
	game.ghost.advance(captured[cut_index], true)
	var recovered_pose := Vector3(captured[cut_index + 1], captured[cut_index + 2], captured[cut_index + 3])
	_check(game.ghost.visible and game.ghost._model.global_position.is_equal_approx(recovered_pose),
		"Ghost reappears at the recorded recovery position")


func _check_replay_and_improve() -> void:
	var previous_best := game.ghost.best_replay_time()
	_key(KEY_ESCAPE)
	await _frames(3)
	_key(KEY_V)
	await _frames(2)
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	await _frames(2)
	_check(game.car.vehicle == Rally.Car.Vehicle.NORTHLINE and not game.ghost.visible,
		"Menu hides the ghost while switching vehicles")
	_key(KEY_ENTER)
	await _frames(185)
	var model := game.ghost._model
	_check(model is DeltaModel and game.ghost.visible, "Northline still races the actual Lancia record")
	_check(model.find_children("*", "CollisionObject3D", true, false).is_empty()
		and model.find_children("*", "Light3D", true, false).is_empty(), "Ghost has no collision bodies or headlights")
	var shadow_free := true
	for child in model.find_children("*", "MeshInstance3D", true, false):
		shadow_free = shadow_free and child.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_check(shadow_free, "Ghost geometry casts no shadows")
	game.ghost.update_opacity(model.global_position, model.global_position + Vector3(0, 0, 20))
	_check(not model.visible, "Ghost disappears before overlapping the player")
	game.ghost.update_opacity(model.global_position + Vector3(20, 0, 0), model.global_position + Vector3(0, 0, 20))
	_check(model.visible, "Separated ghost is visible")
	await _frames(180)
	_key(KEY_ESCAPE)
	await _frames(2)
	var paused_pose := model.global_transform
	var paused_time := game.elapsed
	await _frames(18)
	_check(model.global_transform.is_equal_approx(paused_pose) and is_equal_approx(game.elapsed, paused_time),
		"Pausing freezes the replay clock and pose")
	_key(KEY_ENTER)
	await _frames(3)
	_check(game.elapsed > paused_time, "Resuming restarts the replay clock")
	_key(KEY_R)
	await _frames(2)
	_check(game.ghost._model == model and not game.ghost.visible and game.ghost.run_samples.is_empty(),
		"Restart clears the run, hides and reuses the saved ghost")
	await _frames(183)
	await _drive_stage()
	_check(game.phase == Rally.Phase.FINISHED and game.ghost.best_replay_time() < previous_best
		and is_equal_approx(game.best_time, LEGACY_BEST) and not game.new_record,
		"A faster complete run improves the replay and preserves the historic best")
	_check(game.has_split_delta and game.last_split_delta < 0.0 and game.ghost.best_vehicle == Rally.Car.Vehicle.NORTHLINE,
		"Finish compares against the previous ghost and records the faster car")
	_check(game.ghost._model is not DeltaModel, "New replay uses the Northline model")


func _check_slower_result() -> void:
	var best := game.best_time
	var replay_best := game.ghost.best_replay_time()
	var samples := game.ghost.best_samples.duplicate()
	_key(KEY_ENTER)
	await _frames(185)
	# Waiting on the start line guarantees a later first checkpoint and finish.
	await _frames(180)
	await _drive_stage()
	_check(game.phase == Rally.Phase.FINISHED and not game.new_record and game.best_time == best,
		"Slower completed run preserves the best time")
	_check(game.has_split_delta and game.last_split_delta > 0.0 and game.ghost.best_samples == samples
		and is_equal_approx(game.ghost.best_replay_time(), replay_best),
		"Slower run shows a positive delta and preserves the fastest replay")
	game._load_record()
	_check(game.ghost.best_samples == samples, "The faster replay stays persistent after a loss")


func _check_legacy_replay() -> void:
	var config := ConfigFile.new()
	config.load(game.record_path)
	var original := config.encode_to_text()
	var replay_time := game.ghost.best_replay_time()
	config.set_value("high_pass", "best_seconds", replay_time)
	var current: PackedFloat32Array = config.get_value("high_pass", "ghost_samples")
	var legacy := PackedFloat32Array()
	for index in range(0, current.size(), Ghost.STRIDE):
		legacy.append_array(current.slice(index, index + Ghost.LEGACY_STRIDE))
	config.set_value("high_pass", "ghost_version", Ghost.LEGACY_VERSION)
	config.set_value("high_pass", "ghost_samples", legacy)
	config.erase_section_key("high_pass", "ghost_seconds")
	config.save(game.record_path)
	game._load_record()
	_check(game.ghost.has_replay() and is_equal_approx(game.ghost.best_replay_time(), replay_time),
		"Earlier 0.2 replays without a separate replay time still load")
	_check(game.ghost.best_samples.size() / Ghost.STRIDE == legacy.size() / Ghost.LEGACY_STRIDE,
		"Legacy replays upgrade all visual samples without losing frames")
	config.parse(original)
	config.save(game.record_path)
	game._load_record()


func _check_bad_replay() -> void:
	var config := ConfigFile.new()
	config.load(game.record_path)
	config.set_value("high_pass", "ghost_samples", PackedFloat32Array([0.0, 1.0]))
	config.save(game.record_path)
	var best := game.best_time
	game._load_record()
	_check(game.best_time == best and not game.ghost.has_replay(), "Corrupt replay data preserves the valid time")


func _check_failed_save() -> void:
	var previous := game.best_time
	var samples := game.ghost.best_samples.duplicate()
	var temporary_path := "%s.%d.tmp" % [game.record_path, OS.get_process_id()]
	_check(DirAccess.make_dir_absolute(temporary_path) == OK, "Simulate an unwritable temporary record path")
	# Force the complete current attempt through the new-record save path.
	game.best_time = game.elapsed + game.penalty + 1.0
	game._finish()
	var record := ConfigFile.new()
	_check(record.load(game.record_path) == OK
		and is_equal_approx(float(record.get_value("high_pass", "best_seconds", 0.0)), previous)
		and record.get_value("high_pass", "ghost_samples", PackedFloat32Array()) == samples,
		"A failed write leaves the previous best time and replay intact")
	DirAccess.remove_absolute(temporary_path)
	game._load_record()


func _finish_test() -> void:
	DirAccess.remove_absolute(game.record_path)
	print("Roadmap 0.2 test failures: %d" % failures)
	game._quit_game(1 if failures else 0)
