extends Node3D

const Car := preload("res://scripts/rally_car.gd")
const CarModel := preload("res://scripts/rally_car_model.gd")
const Catalog := preload("res://scripts/vehicles/vehicle_catalog.gd")
const VERSION := 2
const LEGACY_VERSION := 1
const SECTION := "high_pass"

# Retain the original pose fields and cut marker, then append the other wheel
# spins, four suspension offsets and the right steering angle.
const LEGACY_STRIDE := 13
const STRIDE := 21
const CUT := 12
const EXTRA_SPIN := 13
const COMPRESSION := 16
const RIGHT_STEER := 20

var best_samples := PackedFloat32Array()
var best_splits := PackedFloat32Array()
var best_vehicle := Car.Vehicle.DELTA
var _best_replay_seconds := 0.0
var run_samples := PackedFloat32Array()
var run_splits := PackedFloat32Array()
var run_vehicle := Car.Vehicle.DELTA

var _model: CarModel
var _material: StandardMaterial3D
var _cursor := 0
var _model_vehicle := -1


func _ready() -> void:
	name = "RecordGhost"
	hide()
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_material.albedo_color = Color(0.41, 0.82, 0.89, 0.5)


func has_replay() -> bool:
	return not best_samples.is_empty()


func best_replay_time() -> float:
	return _best_replay_seconds if has_replay() else 0.0


func replay_position() -> Vector3:
	return _model.global_position if is_instance_valid(_model) else Vector3.ZERO


func begin_run(car: Car) -> void:
	hide()
	run_samples.clear()
	run_splits.clear()
	run_vehicle = car.vehicle
	_cursor = 0
	if has_replay():
		_build_model()


func capture(car: Car, result_time: float, cut := false) -> void:
	var model := car._model
	var pose := model.global_transform
	var rotation := pose.basis.get_rotation_quaternion()
	var sample := PackedFloat32Array([
		result_time, pose.origin.x, pose.origin.y, pose.origin.z,
		rotation.x, rotation.y, rotation.z, rotation.w,
		model._body.rotation.x, model._body.rotation.z, model._spin,
		model._front_steering[0].rotation.y, 1.0 if cut else 0.0,
	])
	for index in range(1, 4):
		sample.append(car.wheels[index].spin)
	for wheel in car.wheels:
		sample.append(wheel.compression)
	sample.append(-car.wheels[1].steer)
	# Recovery may be requested between physics ticks. Replace that tick's sample.
	var previous := run_samples.size() - STRIDE
	if previous >= 0 and sample[0] <= run_samples[previous]:
		sample[CUT] = maxf(sample[CUT], run_samples[previous + CUT])
		run_samples.resize(previous)
	run_samples.append_array(sample)


func checkpoint(result_time: float) -> void:
	run_splits.append(result_time)


func is_comparable(index: int) -> bool:
	return index >= 0 and index < best_splits.size()


func split_delta(index: int, result_time: float) -> float:
	return result_time - best_splits[index]


func set_best(result_time: float) -> void:
	best_samples = run_samples.duplicate()
	best_splits = run_splits.duplicate()
	best_vehicle = run_vehicle
	_best_replay_seconds = result_time
	_build_model()


func load_replay(record: ConfigFile, result_time: float, gate_count: int, section := SECTION) -> void:
	hide()
	best_samples = PackedFloat32Array()
	best_splits = PackedFloat32Array()
	_best_replay_seconds = 0.0
	var replay := validated_replay(record, result_time, gate_count, section)
	if replay.is_empty():
		return
	best_vehicle = replay.vehicle
	# ConfigFile values share mutable packed arrays with their callers. Keep the
	# live ghost independent of cached records when moving between stages.
	best_samples = replay.samples.duplicate()
	best_splits = replay.splits.duplicate()
	_best_replay_seconds = replay.seconds
	_build_model()


static func validated_replay(record: ConfigFile, result_time: float, gate_count: int, section := SECTION) -> Dictionary:
	var version: Variant = record.get_value(section, "ghost_version", 0)
	if version not in [LEGACY_VERSION, VERSION]:
		return {}
	# Older recordings shared their time with the historic scalar record. A newer
	# recording can be slower while the player is building a replay of their best run.
	var seconds: Variant = record.get_value(section, "ghost_seconds", result_time)
	if not (seconds is float or seconds is int) or not is_finite(float(seconds)) or float(seconds) <= 0.0:
		return {}
	var vehicle: Variant = record.get_value(section, "ghost_vehicle", -1)
	var samples: Variant = record.get_value(section, "ghost_samples", PackedFloat32Array())
	var splits: Variant = record.get_value(section, "ghost_splits", PackedFloat32Array())
	if not vehicle is int or not Catalog.has_vehicle(vehicle):
		return {}
	if not samples is PackedFloat32Array or not splits is PackedFloat32Array:
		return {}
	if version == LEGACY_VERSION:
		samples = _upgrade_samples(samples)
	if not _valid_samples(samples, float(seconds)) or not _valid_splits(splits, float(seconds), gate_count):
		return {}
	return {"vehicle": vehicle, "samples": samples, "splits": splits, "seconds": float(seconds)}


func write_replay(record: ConfigFile, section := SECTION) -> void:
	record.set_value(section, "ghost_version", VERSION)
	record.set_value(section, "ghost_seconds", _best_replay_seconds)
	record.set_value(section, "ghost_vehicle", best_vehicle)
	record.set_value(section, "ghost_samples", best_samples.duplicate())
	record.set_value(section, "ghost_splits", best_splits.duplicate())


static func _upgrade_samples(legacy: PackedFloat32Array) -> PackedFloat32Array:
	var upgraded := PackedFloat32Array()
	if legacy.size() % LEGACY_STRIDE != 0:
		return upgraded
	for index in range(0, legacy.size(), LEGACY_STRIDE):
		upgraded.append_array(legacy.slice(index, index + LEGACY_STRIDE))
		var spin := legacy[index + 10]
		upgraded.append_array(PackedFloat32Array([spin, spin, spin, 0.0, 0.0, 0.0, 0.0, legacy[index + 11]]))
	return upgraded


static func _valid_samples(samples: PackedFloat32Array, result_time: float) -> bool:
	if samples.size() < STRIDE * 2 or samples.size() % STRIDE != 0:
		return false
	if not is_zero_approx(samples[0]) or absf(samples[samples.size() - STRIDE] - result_time) > 0.01:
		return false
	var previous := -1.0
	for index in range(0, samples.size(), STRIDE):
		for component in range(STRIDE):
			if not is_finite(samples[index + component]):
				return false
		if samples[index] <= previous or samples[index + CUT] not in [0.0, 1.0]:
			return false
		var q := _quaternion_at(samples, index)
		if absf(q.length_squared() - 1.0) > 0.02:
			return false
		previous = samples[index]
	return true


static func _valid_splits(splits: PackedFloat32Array, result_time: float, gate_count: int) -> bool:
	if splits.size() != gate_count or splits.is_empty():
		return false
	if absf(splits[-1] - result_time) > 0.01:
		return false
	var previous := 0.0
	for split in splits:
		if not is_finite(split) or split <= previous:
			return false
		previous = split
	return true


func advance(result_time: float, snap := false) -> void:
	if not has_replay() or not is_instance_valid(_model):
		return
	var last := best_samples.size() - STRIDE
	if result_time > best_samples[last] + 0.001:
		hide()
		return
	# Time is monotonic during a run. Recoveries skip ahead on the result clock.
	while _cursor > 0 and best_samples[_cursor] > result_time:
		_cursor -= STRIDE
	while _cursor < last and best_samples[_cursor + STRIDE] <= result_time:
		_cursor += STRIDE
	var next := mini(last, _cursor + STRIDE)
	# The recovery penalty is represented as a gap in the replay timeline.
	if next != _cursor and best_samples[next + CUT] > 0.0 and result_time > best_samples[_cursor]:
		hide()
		return
	var fraction := 0.0
	if next != _cursor:
		fraction = clampf(inverse_lerp(best_samples[_cursor], best_samples[next], result_time), 0.0, 1.0)
	var from := _position_at(best_samples, _cursor)
	var to := _position_at(best_samples, next)
	var rotation := _quaternion_at(best_samples, _cursor).slerp(_quaternion_at(best_samples, next), fraction)
	_model.global_transform = Transform3D(Basis(rotation.normalized()), from.lerp(to, fraction))
	_model._body.rotation = Vector3(_angle_at(8, next, fraction), 0.0, _angle_at(9, next, fraction))
	for index in mini(4, _model._wheel_spin.size()):
		var wheel := _model._wheel_spin[index]
		var spin_component := 10 if index == 0 else EXTRA_SPIN + index - 1
		wheel.rotation.x = _angle_at(spin_component, next, fraction)
		var compression := lerpf(best_samples[_cursor + COMPRESSION + index], best_samples[next + COMPRESSION + index], fraction)
		wheel.get_parent().position = _model._wheel_rest_positions[index] + Vector3.UP * compression
	for index in mini(2, _model._front_steering.size()):
		_model._front_steering[index].rotation.y = _angle_at(11 if index == 0 else RIGHT_STEER, next, fraction)
	if snap or not visible or best_samples[_cursor + CUT] > 0.0:
		_model.reset_physics_interpolation()
	show()


func update_opacity(player_position: Vector3, camera_position: Vector3) -> void:
	if not visible or not is_instance_valid(_model):
		return
	var position := _model.get_global_transform_interpolated().origin
	# Fade the ghost out well before it overlaps the player or the camera.
	var fade := minf(smoothstep(4.0, 8.0, player_position.distance_to(position)),
		smoothstep(3.3, 6.5, camera_position.distance_to(position)))
	_model.visible = fade > 0.001
	_material.albedo_color.a = 0.5 * fade


func _angle_at(component: int, next: int, fraction: float) -> float:
	return lerp_angle(best_samples[_cursor + component], best_samples[next + component], fraction)


static func _position_at(samples: PackedFloat32Array, index: int) -> Vector3:
	return Vector3(samples[index + 1], samples[index + 2], samples[index + 3])


static func _quaternion_at(samples: PackedFloat32Array, index: int) -> Quaternion:
	return Quaternion(samples[index + 4], samples[index + 5], samples[index + 6], samples[index + 7])


func _build_model() -> void:
	if is_instance_valid(_model) and _model_vehicle == best_vehicle:
		return
	if is_instance_valid(_model):
		_model.free()
	_model_vehicle = best_vehicle
	var specification := Catalog.create_spec(best_vehicle)
	_model = specification.model_script.new()
	_model.configure_spec(specification)
	add_child(_model)
	_model.configure_wheel_geometry(specification)
	_model.reset_pose()
	for light in _model.find_children("*", "Light3D", true, false):
		light.free()
	for decal in _model.find_children("*", "Label3D", true, false):
		decal.free()
	for child in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.material_override = _material
	_model.visible = false
