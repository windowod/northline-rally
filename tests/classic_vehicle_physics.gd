extends SceneTree

const Car := preload("res://scripts/rally_car.gd")
const Catalog := preload("res://scripts/vehicles/vehicle_catalog.gd")
const Spec := preload("res://scripts/vehicles/vehicle_spec.gd")

var car: Car
var failures := 0
var surface := Spec.Surface.ASPHALT


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for action in [&"throttle", &"brake", &"handbrake", &"steer_left", &"steer_right"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	var ground := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10000.0, 1.0, 10000.0)
	collision.shape = box
	collision.position.y = -0.5
	ground.add_child(collision)
	root.add_child(ground)
	car = Car.new()
	root.add_child(car)
	car.surface_query = func(_point: Vector3) -> int: return surface
	var expected_ids := [Car.Vehicle.DELTA, Car.Vehicle.NORTHLINE, Car.Vehicle.LANCERRA, Car.Vehicle.ESCORA]
	var actual_ids: Array[int] = []
	for reference: Spec in Catalog.SPECS:
		actual_ids.append(reference.id)
	_check(actual_ids == expected_ids, "Catalog exposes the four confirmed vehicle IDs in stable order")
	var lancerra := Catalog.create_spec(Car.Vehicle.LANCERRA)
	var escora := Catalog.create_spec(Car.Vehicle.ESCORA)
	_check(lancerra.forward_ratios.size() == 6 and escora.forward_ratios.size() == 7
		and lancerra.front_torque_fraction > 0.5 and escora.front_torque_fraction < 0.5
		and lancerra.front_spring_rate != escora.front_spring_rate,
		"The two Group A cars use different gearsets, torque distribution and suspension")
	for reference: Spec in Catalog.SPECS:
		if reference.id < 2:
			continue
		await _measure_vehicle(reference)
	print("Classic vehicle physics test failures: ", failures)
	quit(1 if failures else 0)


func _measure_vehicle(reference: Spec) -> void:
	var spec := Catalog.create_spec(reference.id)
	var copy := Catalog.create_spec(reference.id)
	copy.forward_ratios[0] = 9.0
	_check(spec != copy and is_equal_approx(Catalog.create_spec(reference.id).forward_ratios[0], spec.forward_ratios[0])
		and spec.front_torque_fraction > 0.0 and spec.front_torque_fraction < 1.0,
		"%s has an independent AWD profile" % spec.display_name)
	surface = Spec.Surface.ASPHALT
	await _settle(spec.id)
	var front_load := car.wheels[0].load + car.wheels[1].load
	var total_load := _total_load()
	var geometry_ok := true
	for index in 4:
		geometry_ok = geometry_ok and car.wheels[index].position.is_equal_approx(spec.wheel_position(index))
	_check(car.mass == spec.mass_kg and geometry_ok and absf(total_load / (car.mass * Car.GRAVITY) - 1.0) < 0.02
		and absf(front_load / total_load - spec.front_weight_fraction) < 0.02,
		"%s static mass, wheel geometry and load distribution" % spec.display_name)
	var sprint := await _accelerate_to(100.0)
	_check(sprint >= 3.0 and sprint < 5.9 and car.gear >= 2,
		"%s asphalt 0-100 km/h: %.2f s, gear %d" % [spec.display_name, sprint, car.gear])
	Input.action_release(&"throttle")
	Input.action_press(&"brake")
	var start := car.position
	var peak_load := 0.0
	for tick in 300:
		await physics_frame
		peak_load = maxf(peak_load, car.wheels[0].load + car.wheels[1].load)
		if car.velocity.dot(-car.basis.z) < 0.5:
			break
	var distance := start.distance_to(car.position)
	_check(distance >= 24.0 and distance <= 42.0 and car.speed_kph < 2.0 and peak_load > front_load + 900.0,
		"%s 100-0 km/h braking: %.1f m, peak front load %.0f N" % [spec.display_name, distance, peak_load])
	Input.action_release(&"brake")
	surface = Spec.Surface.GRAVEL
	await _settle(spec.id)
	var gravel_sprint := await _accelerate_to(50.0)
	Input.action_release(&"throttle")
	Input.action_press(&"steer_right")
	Input.action_press(&"handbrake")
	var maximum_slip := 0.0
	var rear_spin_difference := 0.0
	for tick in 30:
		await physics_frame
		maximum_slip = maxf(maximum_slip, car.slip_amount)
		rear_spin_difference = maxf(rear_spin_difference, absf(car.wheels[0].angular_speed - car.wheels[2].angular_speed))
	_check(gravel_sprint >= 1.2 and gravel_sprint < 2.5 and maximum_slip > 0.15
		and rear_spin_difference > 5.0 and absf(car.rotation.y) > 0.1,
		"%s gravel 0-50 km/h: %.2f s, handbrake yaw %.1f°, peak slip %.2f" % [spec.display_name, gravel_sprint, rad_to_deg(car.rotation.y), maximum_slip])
	Input.action_release(&"handbrake")
	Input.action_release(&"steer_right")
	car.reset_at(Vector3.UP * 1.25, Vector3.FORWARD)
	await _frames(6)
	_check(not car.is_on_floor() and car.velocity.y < -0.1 and _total_load() == 0.0,
		"%s airborne without tire forces" % spec.display_name)
	var impact := 0.0
	for tick in 150:
		await physics_frame
		impact = maxf(impact, car.impact_strength)
	_check(impact > 0.15 and car.is_on_floor() and absf(car.position.y) < 0.04,
		"%s landing impact %.2f and settled suspension" % [spec.display_name, impact])


func _settle(vehicle: int) -> void:
	car.drive_enabled = false
	car.select_vehicle(vehicle)
	car.reset_at(Vector3.ZERO, Vector3.FORWARD)
	await _frames(100)
	car.drive_enabled = true


func _accelerate_to(target: float) -> float:
	Input.action_press(&"throttle")
	for tick in 450:
		await physics_frame
		if car.speed_kph >= target:
			return float(tick + 1) / 60.0
	return INF


func _total_load() -> float:
	var load := 0.0
	for wheel in car.wheels:
		load += wheel.load
	return load


func _frames(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(condition: bool, label: String) -> void:
	print("PASS  " if condition else "FAIL  ", label)
	if not condition:
		failures += 1
