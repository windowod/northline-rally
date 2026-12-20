extends RigidBody3D

const CarModel := preload("res://scripts/rally_car_model.gd")
const Spec := preload("res://scripts/vehicles/vehicle_spec.gd")
const Catalog := preload("res://scripts/vehicles/vehicle_catalog.gd")
const GRAVITY := 9.81
const REVERSE_DELAY := 0.22
const TAU_OVER_60 := TAU / 60.0

# Existing IDs are persisted by saved ghosts. Leave gaps for other period cars.
enum Vehicle { DELTA = 0, NORTHLINE = 1, LANCERRA = 3, ESCORA = 5 }

class Wheel:
	var position := Vector3.ZERO
	var normal := Vector3.UP
	var contact := Vector3.ZERO
	var compression := 0.0
	var load := 0.0
	var angular_speed := 0.0
	var spin := 0.0
	var steer := 0.0
	var slip := 0.0
	var surface := Spec.Surface.GRAVEL
	var grounded := false

var vehicle: int = Vehicle.DELTA
var spec: Spec
var drive_enabled := false
var speed_kph := 0.0
var engine_rpm := 850.0
var gear := 1
var slip_amount := 0.0
var on_gravel := true
var in_water := false
var surface_bump := 0.0
var impact_strength := 0.0
var surface_query: Callable
var headlights_on := false:
	set(value):
		headlights_on = value
		if is_instance_valid(_model):
			_model.set_headlights(value)

# Compatibility with the race, camera, haptics and automated driving tools.
var velocity: Vector3:
	get: return linear_velocity
	set(value): linear_velocity = value

var wheels: Array[Wheel] = []
var _model: CarModel
var _collision := CollisionShape3D.new()
var _steering := 0.0
var _reverse_time := 0.0
var _shift_time := 0.0
var _engine_load := 0.0
var _grounded := false
var _ground_normal := Vector3.UP
var _previous_velocity := Vector3.ZERO
var _ground_probe := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	name = "RallyCar"
	collision_layer = 2
	collision_mask = 1
	gravity_scale = 1.0
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.12
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	var material := PhysicsMaterial.new()
	material.friction = 0.08
	material.bounce = 0.03
	physics_material_override = material
	_ground_probe.collision_mask = 1
	_ground_probe.exclude = [get_rid()]
	add_child(_collision)
	_apply_spec(Catalog.create_spec(vehicle))


func select_vehicle(next: int) -> void:
	if next == vehicle or not Catalog.has_vehicle(next):
		return
	vehicle = next
	if is_node_ready():
		_apply_spec(Catalog.create_spec(vehicle))
		_reset_motion()


func _apply_spec(configuration: Spec) -> void:
	spec = configuration
	mass = spec.mass_kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, spec.center_of_mass_height, (0.5 - spec.front_weight_fraction) * spec.wheelbase)
	inertia = spec.inertia_kg_m2
	var shape := CapsuleShape3D.new()
	shape.radius = spec.body_width * 0.40
	shape.height = spec.body_length * 0.98
	_collision.shape = shape
	_collision.position.y = shape.radius + 0.19
	_collision.rotation.x = PI * 0.5
	wheels.clear()
	for index in 4:
		var wheel := Wheel.new()
		wheel.position = spec.wheel_position(index)
		wheels.append(wheel)
	if is_instance_valid(_model):
		_model.free()
	_model = spec.model_script.new()
	_model.configure_spec(spec)
	add_child(_model)
	_model.configure_wheel_geometry(spec)
	_model.reset_pose()
	_model.set_headlights(headlights_on)
	_model.reset_physics_interpolation()


func reset_at(world_position: Vector3, forward: Vector3) -> void:
	var heading := forward.normalized()
	if heading.is_zero_approx():
		heading = Vector3.FORWARD
	global_transform = Transform3D(Basis.looking_at(heading), world_position + Vector3.UP * 0.035)
	_reset_motion()
	reset_physics_interpolation()


func _reset_motion() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	speed_kph = 0.0
	engine_rpm = spec.idle_rpm
	gear = 1
	slip_amount = 0.0
	in_water = false
	surface_bump = 0.0
	impact_strength = 0.0
	_steering = 0.0
	_reverse_time = 0.0
	_shift_time = 0.0
	_engine_load = 0.0
	_grounded = false
	_ground_normal = Vector3.UP
	_previous_velocity = Vector3.ZERO
	for wheel in wheels:
		wheel.compression = 0.0
		wheel.load = 0.0
		wheel.angular_speed = 0.0
		wheel.spin = 0.0
		wheel.steer = 0.0
		wheel.slip = 0.0
		wheel.grounded = false
		wheel.surface = Spec.Surface.GRAVEL
	_model.reset_pose()


func is_on_floor() -> bool:
	return _grounded


func get_floor_normal() -> Vector3:
	return _ground_normal


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var delta := state.step
	var pose := state.transform
	var forward := -pose.basis.z
	var forward_speed := state.linear_velocity.dot(forward)
	var throttle := Input.get_action_strength(&"throttle") if drive_enabled else 0.0
	var brake := Input.get_action_strength(&"brake") if drive_enabled else 1.0
	var handbrake := Input.get_action_strength(&"handbrake") if drive_enabled else 0.0
	var steer_input := Input.get_axis(&"steer_left", &"steer_right") if drive_enabled else 0.0
	_steering = lerpf(_steering, steer_input, 1.0 - exp(-spec.steering_response * delta))
	var lock := lerpf(spec.max_steering_angle, spec.high_speed_steering_angle,
		clampf(absf(forward_speed) / 38.0, 0.0, 1.0))
	var steering_angle := _steering * lock
	_update_transmission(throttle, brake, forward_speed, delta)
	var reversing := gear < 0
	var throttle_command := brake if reversing else throttle
	var brake_command := (throttle if reversing else brake) if drive_enabled else 1.0
	var drive_torque := _drive_torque(throttle_command, forward_speed, delta)
	var center := pose * center_of_mass
	var was_grounded := _grounded
	var previous_normal := _ground_normal
	var supported := 0
	var gravel_contacts := 0
	var normals := Vector3.ZERO
	in_water = false
	slip_amount = 0.0
	surface_bump = 0.0
	impact_strength = 0.0
	for index in wheels.size():
		var wheel := wheels[index]
		wheel.steer = _wheel_steering(index, steering_angle)
		_sample_wheel(state, wheel, index, center)
		if wheel.grounded:
			supported += 1
			normals += wheel.normal
			gravel_contacts += int(wheel.surface == Spec.Surface.GRAVEL)
			in_water = in_water or wheel.surface == Spec.Surface.WATER
	for axle in [0, 2]:
		_apply_anti_roll(wheels[axle], wheels[axle + 1])
	for index in wheels.size():
		var wheel := wheels[index]
		var axle := 0 if index < 2 else 2
		var axle_share := spec.front_torque_fraction if index < 2 else 1.0 - spec.front_torque_fraction
		var torque := drive_torque * axle_share * _wheel_torque_share(index, axle)
		var brake_share := spec.front_brake_fraction if index < 2 else 1.0 - spec.front_brake_fraction
		var braking := spec.brake_torque * brake_share * 0.5 * brake_command
		if index >= 2:
			braking += spec.handbrake_torque * 0.5 * handbrake
		_apply_wheel(state, wheel, center, torque, braking, handbrake if index >= 2 else 0.0)
		slip_amount = maxf(slip_amount, wheel.slip)
	_grounded = supported > 0
	if _grounded:
		_ground_normal = normals.normalized()
		on_gravel = gravel_contacts * 2 >= supported
		if was_grounded:
			surface_bump = maxf(surface_bump, clampf((_ground_normal.distance_to(previous_normal) - 0.015) * speed_kph / 10.0, 0.0, 0.65))
		else:
			impact_strength = clampf((-_previous_velocity.dot(_ground_normal) - 1.5) / 8.0, 0.0, 1.0)
	_apply_air_resistance(state)
	_update_impact(state)
	_previous_velocity = state.linear_velocity
	speed_kph = Vector2(state.linear_velocity.x, state.linear_velocity.z).length() * 3.6
	if not drive_enabled:
		surface_bump = 0.0
		impact_strength = 0.0
	_model.update_wheel_physics(wheels, drive_enabled and (brake > 0.05 or handbrake > 0.05))


func _wheel_steering(index: int, angle: float) -> float:
	if index >= 2 or absf(angle) < 0.001:
		return 0.0
	# Ackermann geometry: the inner wheel must steer more than the outer one.
	var turn_radius := spec.wheelbase / tan(absf(angle))
	var inner := (index == 1 and angle > 0.0) or (index == 0 and angle < 0.0)
	var radius := turn_radius + spec.track_front * (-0.5 if inner else 0.5)
	return signf(angle) * atan(spec.wheelbase / radius)


func _sample_wheel(state: PhysicsDirectBodyState3D, wheel: Wheel, index: int, center: Vector3) -> void:
	var pose := state.transform
	var up := pose.basis.y
	var anchor := pose * wheel.position
	var mount_height := spec.wheel_radius + 0.35
	_ground_probe.from = anchor + up * mount_height
	_ground_probe.to = anchor - up * spec.droop_travel
	var previous_compression := wheel.compression
	wheel.grounded = false
	wheel.load = 0.0
	wheel.compression = -spec.droop_travel
	var hit := state.get_space_state().intersect_ray(_ground_probe)
	if hit.is_empty():
		return
	var normal: Vector3 = hit.normal
	if normal.dot(up) < 0.45 or normal.y < 0.35:
		return
	wheel.contact = hit.position
	wheel.normal = normal
	wheel.compression = clampf((wheel.contact - anchor).dot(up), -spec.droop_travel, spec.bump_travel)
	var axle_fraction := spec.front_weight_fraction if index < 2 else 1.0 - spec.front_weight_fraction
	var spring := spec.front_spring_rate if index < 2 else spec.rear_spring_rate
	var damper := spec.front_damping if index < 2 else spec.rear_damping
	var static_load := mass * GRAVITY * axle_fraction * 0.5
	# Preload is the spring force at the nominal (static) ride height.
	var point_velocity := state.linear_velocity + state.angular_velocity.cross(wheel.contact - center)
	var compression_speed := -point_velocity.dot(normal)
	var bump_stop := maxf(0.0, (wheel.contact - anchor).dot(up) - spec.bump_travel)
	wheel.load = clampf(static_load + spring * wheel.compression + damper * compression_speed + bump_stop * 85000.0, 0.0, static_load * 5.0)
	wheel.grounded = wheel.load > 5.0
	if wheel.grounded:
		wheel.surface = int(surface_query.call(wheel.contact)) if surface_query.is_valid() else Spec.Surface.GRAVEL
		if absf(previous_compression - wheel.compression) > 0.018:
			surface_bump = maxf(surface_bump, clampf(absf(previous_compression - wheel.compression) * 5.0, 0.0, 0.65))


func _apply_anti_roll(left: Wheel, right: Wheel) -> void:
	if not left.grounded or not right.grounded:
		return
	var transfer := clampf((left.compression - right.compression) * spec.anti_roll_rate, -left.load, right.load)
	left.load += transfer
	right.load -= transfer


func _wheel_torque_share(index: int, axle: int) -> float:
	if axle == 0:
		return 0.5
	# A load-sensitive limited-slip approximation of the rear differential.
	var total := wheels[axle].load + wheels[axle + 1].load
	if total < 1.0:
		return 0.5
	var bias := maxf(1.0, spec.rear_torque_bias)
	return clampf(wheels[index].load / total, 1.0 / (1.0 + bias), bias / (1.0 + bias))


func _apply_wheel(state: PhysicsDirectBodyState3D, wheel: Wheel, center: Vector3,
		drive_torque: float, brake_torque: float, handbrake: float) -> void:
	var dt := state.step
	var radius := spec.wheel_radius
	var free_speed := wheel.angular_speed + drive_torque * dt / spec.wheel_inertia
	if not wheel.grounded:
		wheel.angular_speed = clampf(move_toward(free_speed, 0.0, brake_torque * dt / spec.wheel_inertia), -270.0, 270.0)
		wheel.spin = fposmod(wheel.spin - wheel.angular_speed * dt, TAU)
		wheel.slip = 0.0
		return
	var heading := (-state.transform.basis.z).rotated(state.transform.basis.y, -wheel.steer)
	var tire_forward := heading.slide(wheel.normal).normalized()
	var tire_right := tire_forward.cross(wheel.normal).normalized()
	var point_velocity := state.linear_velocity + state.angular_velocity.cross(wheel.contact - center)
	var longitudinal_speed := point_velocity.dot(tire_forward)
	var lateral_speed := point_velocity.dot(tire_right)
	var grip := spec.surface_grip[wheel.surface] * wheel.load
	var stiffness := spec.front_cornering_stiffness if wheel.position.z < 0.0 else spec.rear_cornering_stiffness
	var alpha := atan2(lateral_speed, maxf(absf(longitudinal_speed), 2.5))
	var lateral_force := -grip * tanh(stiffness * alpha)
	# The friction circle leaves only the remaining contact grip for braking or drive.
	var longitudinal_limit := sqrt(maxf(0.0, grip * grip - lateral_force * lateral_force))
	if spec.abs_enabled and handbrake < 0.05 and absf(longitudinal_speed) > 2.5:
		brake_torque = minf(brake_torque, longitudinal_limit * radius * 0.98)
	free_speed = move_toward(free_speed, 0.0, brake_torque * dt / spec.wheel_inertia)
	# Implicit longitudinal tire response is stable at low speed and with locked wheels.
	# Solve wheel rotational inertia and slip stiffness together for this step.
	var reference_speed := maxf(absf(longitudinal_speed), 2.0)
	var tire_stiffness := maxf(1.0, grip * 9.0)
	var longitudinal_force := (free_speed * radius - longitudinal_speed) / (
		dt * radius * radius / spec.wheel_inertia + reference_speed / tire_stiffness)
	longitudinal_force = clampf(longitudinal_force, -longitudinal_limit, longitudinal_limit)
	wheel.angular_speed = clampf(free_speed - longitudinal_force * radius * dt / spec.wheel_inertia, -270.0, 270.0)
	if brake_torque > absf(drive_torque - longitudinal_force * radius) and absf(free_speed) < 0.01:
		wheel.angular_speed = 0.0
	var rolling := minf(wheel.load * spec.rolling_resistance[wheel.surface], absf(longitudinal_speed) * mass * 0.25 / dt)
	longitudinal_force -= signf(longitudinal_speed) * rolling
	var force := wheel.normal * wheel.load + tire_forward * longitudinal_force + tire_right * lateral_force
	state.apply_force(force, wheel.contact - state.transform.origin)
	var longitudinal_slip := absf(wheel.angular_speed * radius - longitudinal_speed) / reference_speed
	wheel.slip = clampf(maxf(absf(alpha) * 2.3, longitudinal_slip * 0.75), 0.0, 1.0)
	wheel.spin = fposmod(wheel.spin - wheel.angular_speed * dt, TAU)


func _update_transmission(throttle: float, brake: float, forward_speed: float, delta: float) -> void:
	if brake > 0.1 and throttle < 0.05 and forward_speed <= 0.35:
		_reverse_time = minf(_reverse_time + delta, REVERSE_DELAY)
	else:
		_reverse_time = 0.0
	if drive_enabled and _reverse_time >= REVERSE_DELAY:
		gear = -1
	elif gear < 0 and forward_speed >= -0.35:
		gear = 1
		_shift_time = 0.0
	_shift_time = maxf(_shift_time - delta, 0.0)
	var front_speed := (wheels[0].angular_speed + wheels[1].angular_speed) * 0.5
	var rear_speed := (wheels[2].angular_speed + wheels[3].angular_speed) * 0.5
	var driven_speed := absf(lerpf(rear_speed, front_speed, spec.front_torque_fraction))
	var coupled_rpm := driven_speed * spec.gear_ratio(gear) * spec.final_drive / TAU_OVER_60
	var road_rpm := absf(forward_speed) / spec.wheel_radius * spec.gear_ratio(gear) * spec.final_drive / TAU_OVER_60
	if gear > 0 and _shift_time <= 0.0:
		if coupled_rpm >= spec.upshift_rpm and road_rpm >= spec.upshift_rpm * 0.85 and gear < spec.forward_ratios.size():
			gear += 1
			_shift_time = spec.shift_duration
		elif road_rpm < spec.downshift_rpm and gear > 1:
			gear -= 1
			_shift_time = spec.shift_duration
	coupled_rpm = driven_speed * spec.gear_ratio(gear) * spec.final_drive / TAU_OVER_60
	engine_rpm = clampf(maxf(coupled_rpm, lerpf(spec.idle_rpm, spec.launch_rpm, throttle if gear > 0 else brake)), spec.idle_rpm, spec.redline_rpm)


func _drive_torque(throttle: float, forward_speed: float, delta: float) -> float:
	_engine_load = lerpf(_engine_load, throttle, 1.0 - exp(-spec.turbo_response * delta))
	var direction := -1.0 if gear < 0 else 1.0
	if gear < 0 and forward_speed < -spec.reverse_speed_limit:
		return 0.0
	if _shift_time > 0.0 or not drive_enabled:
		return 0.0
	var torque := spec.engine_torque(engine_rpm) * throttle * lerpf(0.65, 1.0, _engine_load)
	# Engine braking passes through the engaged gear when the accelerator is released.
	if throttle < 0.02 and absf(forward_speed) > 1.0:
		torque -= 24.0 * (engine_rpm / spec.redline_rpm)
	var limiter := 1.0 - smoothstep(spec.redline_rpm * 0.98, spec.redline_rpm, engine_rpm)
	return torque * spec.gear_ratio(gear) * spec.final_drive * spec.drivetrain_efficiency * direction * limiter


func _apply_air_resistance(state: PhysicsDirectBodyState3D) -> void:
	var motion := state.linear_velocity
	state.apply_central_force(-motion * motion.length() * 0.6125 * spec.drag_area)


func _update_impact(state: PhysicsDirectBodyState3D) -> void:
	if state.get_contact_count() == 0:
		return
	# A collision may be distributed over several solver contacts. Include the
	# body's horizontal velocity change as well as the reported impulse at each.
	var speed_loss := (_previous_velocity - state.linear_velocity).slide(Vector3.UP).length()
	var collision_speed := speed_loss
	for index in state.get_contact_count():
		var impulse := state.get_contact_impulse(index).length() / mass
		collision_speed = maxf(collision_speed, impulse)
	impact_strength = maxf(impact_strength, clampf((collision_speed - 0.7) / 18.0, 0.0, 1.0))


func normalized_engine_rpm() -> float:
	return clampf(inverse_lerp(spec.idle_rpm, spec.redline_rpm, engine_rpm), 0.0, 1.0)


# The static helper remains for standalone feedback tests and legacy callers.
static func engine_band(speed: float, selected_gear: int) -> float:
	var active_gear := maxi(1, selected_gear)
	return clampf((speed - 27.0 * (active_gear - 1)) / 43.0, 0.0, 1.0)
