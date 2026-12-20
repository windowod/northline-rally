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
	await _check_specs()
	await _check_r04_performance()
	await _check_r04_top_speed()
	await _check_surfaces_and_drive()
	await _check_suspension_and_landing()
	print("Vehicle physics test failures: ", failures)
	quit(1 if failures else 0)


func _check_specs() -> void:
	var original := Catalog.create_spec(Car.Vehicle.R04)
	var copy := Catalog.create_spec(Car.Vehicle.R04)
	copy.mass_kg = 777.0
	copy.forward_ratios[0] = 99.0
	_check(original.mass_kg == 1340.0 and Catalog.create_spec(Car.Vehicle.R04).forward_ratios[0] == 3.5,
		"Vehicle profiles are independent copies")
	var coupe := Catalog.create_spec(Car.Vehicle.COUPE)
	_check(coupe.mass_kg != original.mass_kg and coupe.front_torque_fraction == 0.0 and original.front_torque_fraction == 0.47,
		"R04 AWD and Northline RWD have distinct mass and transmission")
	var seen: Array[int] = []
	var id := int(Car.Vehicle.R04)
	for index in Catalog.SPECS.size():
		seen.append(id)
		id = Catalog.next_vehicle(id)
	_check(seen.count(Car.Vehicle.R04) == 1 and seen.count(Car.Vehicle.COUPE) == 1
		and id == Car.Vehicle.R04 and seen.size() == Catalog.SPECS.size(), "Catalog cycles through all stable replay IDs")
	var unique := {}
	for spec in Catalog.SPECS:
		unique[spec.id] = true
	_check(unique.size() == Catalog.SPECS.size(), "All catalog entries use unique stable IDs")
	await _settle(Car.Vehicle.R04)
	var front_load := car.wheels[0].load + car.wheels[1].load
	var total_load := _total_load()
	_check(absf(total_load / (car.mass * Car.GRAVITY) - 1.0) < 0.02 and absf(front_load / total_load - 0.637) < 0.02,
		"Four springs carry the specified static mass distribution")


func _check_r04_performance() -> void:
	var seconds := await _accelerate_to(100.0)
	_check(seconds >= 5.0 and seconds <= 7.2 and car.gear >= 2,
		"R04 asphalt acceleration 0-100: %.2f s, gear %d (factory 5.7 s)" % [seconds, car.gear])
	var front_before := car.wheels[0].load + car.wheels[1].load
	var start := car.position
	Input.action_release(&"throttle")
	Input.action_press(&"brake")
	var peak_front := 0.0
	for tick in 300:
		await physics_frame
		peak_front = maxf(peak_front, car.wheels[0].load + car.wheels[1].load)
		if car.velocity.dot(-car.basis.z) < 0.5:
			break
	var stopping_distance := start.distance_to(car.position)
	_check(stopping_distance >= 32.0 and stopping_distance <= 44.0 and car.speed_kph < 2.0,
		"R04 asphalt braking from 100 km/h: %.1f m (road tests approximately 37 m)" % stopping_distance)
	_check(peak_front > front_before + 1200.0, "Braking physically transfers load to the front axle")
	await _frames(50)
	_check(car.gear == -1 and car.velocity.dot(-car.basis.z) < -0.5, "Brake engages reverse only after stopping")
	Input.action_release(&"brake")


func _check_r04_top_speed() -> void:
	await _settle(Car.Vehicle.R04)
	Input.action_press(&"throttle")
	await _frames(4200)
	_check(car.speed_kph >= 210.0 and car.speed_kph <= 230.0 and car.gear == 5,
		"R04 flat asphalt top speed after 70 s: %.1f km/h (factory 220 km/h)" % car.speed_kph)
	Input.action_release(&"throttle")


func _check_surfaces_and_drive() -> void:
	surface = Spec.Surface.GRAVEL
	await _settle(Car.Vehicle.R04)
	var r04_time := await _accelerate_to(50.0)
	Input.action_release(&"throttle")
	Input.action_press(&"steer_right")
	Input.action_press(&"handbrake")
	var maximum_slip := 0.0
	var rear_spin_difference := 0.0
	for tick in 30:
		await physics_frame
		maximum_slip = maxf(maximum_slip, car.slip_amount)
		rear_spin_difference = maxf(rear_spin_difference, absf(car.wheels[0].angular_speed - car.wheels[2].angular_speed))
	_check(maximum_slip > 0.15 and rear_spin_difference > 5.0 and absf(car.rotation.y) > 0.1,
		"Handbrake locks the rear wheels and produces yaw and slip")
	Input.action_release(&"handbrake")
	Input.action_release(&"steer_right")
	await _settle(Car.Vehicle.COUPE)
	var coupe_time := await _accelerate_to(50.0)
	_check(coupe_time > r04_time + 0.35, "Different cars accelerate differently on gravel (AWD %.2f s / RWD %.2f s)" % [r04_time, coupe_time])
	Input.action_release(&"throttle")
	await _settle(Car.Vehicle.R04)
	car.surface_query = func(point: Vector3) -> int: return Spec.Surface.WATER if point.x < 0.0 else Spec.Surface.GRAVEL
	await _frames(4)
	_check(car.wheels[0].surface == Spec.Surface.WATER and car.wheels[2].surface == Spec.Surface.WATER
		and car.wheels[1].surface == Spec.Surface.GRAVEL and car.wheels[3].surface == Spec.Surface.GRAVEL and car.in_water,
		"Each wheel independently detects mixed water and gravel")
	car.surface_query = func(_point: Vector3) -> int: return surface
	_check(car.gear == 1 and car.speed_kph < 0.5 and car.mass == 1340.0, "Switching back resets the previous vehicle's dynamic state")


func _check_suspension_and_landing() -> void:
	car.reset_at(Vector3.UP * 1.25, Vector3.FORWARD)
	await _frames(6)
	_check(not car.is_on_floor() and car.velocity.y < -0.1 and _total_load() == 0.0,
		"Airborne vehicle falls under gravity and receives no tire forces")
	var impact := 0.0
	for tick in 150:
		await physics_frame
		impact = maxf(impact, car.impact_strength)
	_check(impact > 0.15 and car.is_on_floor() and absf(car.position.y) < 0.04,
		"Landing compresses the suspension and settles on four wheels (impact %.2f)" % impact)


func _settle(vehicle: int) -> void:
	car.drive_enabled = false
	car.select_vehicle(vehicle)
	car.reset_at(Vector3.ZERO, Vector3.FORWARD)
	await _frames(100)
	car.drive_enabled = true


func _accelerate_to(target: float) -> float:
	Input.action_press(&"throttle")
	for tick in 900:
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
