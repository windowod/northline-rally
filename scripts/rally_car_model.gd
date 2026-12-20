extends Node3D

const PaintShader = preload("res://shaders/rally_paint.gdshader")
const RearGlassShader = preload("res://shaders/rally_glass.gdshader")
const WHEEL_RADIUS := 0.365
const WHEELBASE_HALF := 1.26
const ROOF_HEIGHT := 1.55
const CAR_RENDER_LAYER := 1 << 1
const WORLD_RENDER_LAYER := 1
const HEADLIGHT_POSITION := Vector3(0.548, 0.617, -2.063)

# Longitudinal section, half width, belt height, sill height.
const BODY_SECTIONS := [
	Vector4(-2.03, 0.72, 0.69, 0.38),
	Vector4(-1.90, 0.82, 0.78, 0.34),
	Vector4(-1.50, 0.88, 0.84, 0.34),
	Vector4(-0.83, 0.88, 0.93, 0.33),
	Vector4(-0.28, 0.87, 0.95, 0.33),
	Vector4(0.70, 0.88, 0.96, 0.33),
	Vector4(1.34, 0.90, 0.96, 0.35),
	Vector4(1.77, 0.86, 0.87, 0.35),
	Vector4(2.02, 0.76, 0.80, 0.39),
]

var _body := Node3D.new()
var _shell := Node3D.new()
var _front_steering: Array[Node3D] = []
var _wheel_spin: Array[Node3D] = []
var _wheel_rest_positions: Array[Vector3] = []
var _headlight_beams: Array[SpotLight3D] = []
var _brake: Material
var _headlight_lens: Material
var _spin := 0.0
var _pitch := 0.0
var _roll := 0.0


func _ready() -> void:
	name = "CarModel"
	_body.position.y = 0.54
	_shell.position.y = -_body.position.y
	add_child(_body)
	_body.add_child(_shell)
	_build_body()
	_build_wheels()
	for wheel in _wheel_spin:
		_wheel_rest_positions.append(wheel.get_parent().position)
	_build_headlights()


func set_headlights(enabled: bool) -> void:
	for beam in _headlight_beams:
		beam.visible = enabled
	_set_lens_emission(_headlight_lens, 1.9 if enabled else 0.0)


func _set_lens_emission(lens: Material, energy: float) -> void:
	if lens is ShaderMaterial:
		lens.set_shader_parameter("emission_energy", energy)
	else:
		(lens as StandardMaterial3D).emission_energy_multiplier = energy


func reset_pose() -> void:
	rotation = Vector3.ZERO
	position = Vector3.ZERO
	_spin = 0.0
	_pitch = 0.0
	_roll = 0.0
	_body.rotation = Vector3.ZERO
	for pivot in _front_steering:
		pivot.rotation.y = 0.0
	for index in _wheel_spin.size():
		var wheel := _wheel_spin[index]
		wheel.rotation.x = 0.0
		wheel.get_parent().position = _wheel_rest_positions[index]
	_set_lens_emission(_brake, 0.32)


func update_motion(
	delta: float,
	forward_speed: float,
	steering_angle: float,
	acceleration: float,
	cornering: float,
	braking: bool
) -> void:
	_spin = fposmod(_spin - forward_speed * delta / WHEEL_RADIUS, TAU)
	for wheel in _wheel_spin:
		wheel.rotation.x = _spin
	for pivot in _front_steering:
		pivot.rotation.y = -steering_angle

	var response := 1.0 - exp(-7.0 * delta)
	_pitch = lerpf(_pitch, acceleration * 0.0038, response)
	_roll = lerpf(_roll, cornering * 0.092, response)
	_body.rotation = Vector3(_pitch, 0.0, _roll)
	_set_lens_emission(_brake, 1.7 if braking else 0.32)


func configure_spec(_spec: Resource) -> void:
	pass


func configure_wheel_geometry(spec: Resource) -> void:
	for index in mini(4, _wheel_spin.size()):
		var position: Vector3 = spec.wheel_position(index)
		position.y = spec.wheel_radius
		_wheel_rest_positions[index] = position
		_wheel_spin[index].get_parent().position = position


func update_wheel_physics(wheels: Array, braking: bool) -> void:
	for index in mini(wheels.size(), _wheel_spin.size()):
		var wheel := _wheel_spin[index]
		var pivot: Node3D = wheel.get_parent()
		pivot.position = _wheel_rest_positions[index] + Vector3.UP * float(wheels[index].compression)
		pivot.rotation.y = -float(wheels[index].steer)
		wheel.rotation.x = float(wheels[index].spin)
	if not wheels.is_empty():
		_spin = wheels[0].spin
	_set_lens_emission(_brake, 1.7 if braking else 0.32)


func _build_body() -> void:
	var body_mesh := MeshBuilder.new()
	var paint := ShaderMaterial.new()
	paint.shader = PaintShader
	var graphite := _material(Color("#262c2c"), 0.76)
	var rubber := _material(Color("#181a19"), 0.94)
	var dark_metal := _material(Color("#3f4140"), 0.44, 0.50)
	var silver := _material(Color("#a9abab"), 0.43, 0.53)
	var glass := _material(Color("#293940"), 0.27, 0.42)
	var rear_glass := ShaderMaterial.new()
	rear_glass.shader = RearGlassShader
	var ivory_trim := _material(Color("#d9d2be"), 0.42, 0.07)
	var headlight_lens := _material(Color("#d9d7cd"), 0.27, 0.12)
	headlight_lens.emission_enabled = true
	headlight_lens.emission = Color("#ffebbe")
	headlight_lens.emission_energy_multiplier = 0.0
	_headlight_lens = headlight_lens
	var turn_lens := _material(Color("#e99320"), 0.38, 0.1)
	var brake := _material(Color("#9d2625"), 0.35, 0.05)
	brake.emission_enabled = true
	brake.emission = Color("#ef2c1c")
	brake.emission_energy_multiplier = 0.32
	_brake = brake

	_add_body_panels(body_mesh, paint, graphite)
	_add_cabin(body_mesh, paint, graphite, glass, rear_glass)
	_add_bumpers(body_mesh, graphite, rubber, dark_metal, silver, ivory_trim, turn_lens)
	_add_details(body_mesh, paint, graphite, dark_metal, silver)
	var chassis := MeshInstance3D.new()
	chassis.mesh = body_mesh.build()
	chassis.layers = CAR_RENDER_LAYER
	_shell.add_child(chassis)

	_add_decal("NORTHLINE", Vector3(0.0, 0.747, 2.041), Vector3.ZERO, Color("#242623"), 25, 0.0035)
	_add_decal("NL  027", Vector3(0.0, 0.529, 2.085), Vector3.ZERO, Color("#37332b"), 26, 0.00295)
	_add_decal("27", Vector3(0.0, ROOF_HEIGHT + 0.012, 0.43), Vector3(-PI / 2.0, 0.0, 0.0), Color("#242b2d"), 90, 0.006)
	_add_decal("27", Vector3(0.891, 0.706, 0.28), Vector3(0.0, PI / 2.0, 0.0), Color("#222626"), 42, 0.0047)
	_add_decal("27", Vector3(-0.891, 0.706, 0.28), Vector3(0.0, -PI / 2.0, 0.0), Color("#222626"), 42, 0.0047)


func _build_headlights() -> void:
	for side in [-1.0, 1.0]:
		var beam := SpotLight3D.new()
		beam.name = "LeftLowBeam" if side < 0.0 else "RightLowBeam"
		beam.position = Vector3(HEADLIGHT_POSITION.x * side, HEADLIGHT_POSITION.y, HEADLIGHT_POSITION.z - 0.057)
		beam.rotation_degrees = Vector3(-6.8, -1.8 * side, 0.0)
		beam.light_color = Color("#ffe6bf")
		beam.light_energy = 3.0
		beam.light_cull_mask = WORLD_RENDER_LAYER
		beam.spot_range = 35.0
		beam.spot_angle = 17.5
		beam.spot_attenuation = 1.10
		beam.spot_angle_attenuation = 1.36
		beam.shadow_enabled = false
		beam.visible = false
		_shell.add_child(beam)
		_headlight_beams.append(beam)


func _add_body_panels(mesh: MeshBuilder, paint: Material, trim: Material) -> void:
	var sections: Array[float] = []
	for section in BODY_SECTIONS:
		sections.append(section.x)
	for center in [-WHEELBASE_HALF, WHEELBASE_HALF]:
		for segment in range(15):
			var z: float = center + 0.445 * cos(PI * segment / 14.0)
			sections.append(z)
	sections.sort()
	for index in range(sections.size() - 1):
		var back := _body_slice(sections[index])
		var next := _body_slice(sections[index + 1])
		mesh.quad(paint, _deck(back, -1.0), _deck(back, 1.0), _deck(next, 1.0), _deck(next, -1.0), Vector3.UP)
		for side in [-1.0, 1.0]:
			var outward := Vector3(side, 0.0, 0.0)
			var shoulder_back := _shoulder(back, side)
			var shoulder_next := _shoulder(next, side)
			mesh.quad(paint, _deck(back, side), shoulder_back, shoulder_next, _deck(next, side), outward + Vector3.UP)
			mesh.quad(paint, shoulder_back, _sill(back, side), _sill(next, side), shoulder_next, outward)
	for index in [0, BODY_SECTIONS.size() - 1]:
		var section: Vector4 = BODY_SECTIONS[index]
		var facing := Vector3.BACK if index > 0 else Vector3.FORWARD
		mesh.quad(paint, _deck(section, -1.0), _deck(section, 1.0), _shoulder(section, 1.0), _shoulder(section, -1.0), facing)
		mesh.quad(paint, _shoulder(section, -1.0), _shoulder(section, 1.0), _sill(section, 1.0), _sill(section, -1.0), facing)
	mesh.box(trim, Vector3(-0.67, 0.29, -1.83), Vector3(0.67, 0.46, 1.83))

	for side in [-1.0, 1.0]:
		for center in [-WHEELBASE_HALF, WHEELBASE_HALF]:
			_add_wheel_arch(mesh, trim, side, center)


func _body_slice(z: float) -> Vector4:
	for index in range(1, BODY_SECTIONS.size()):
		var left: Vector4 = BODY_SECTIONS[index - 1]
		var right: Vector4 = BODY_SECTIONS[index]
		if z <= right.x:
			return left.lerp(right, inverse_lerp(left.x, right.x, z))
	return BODY_SECTIONS[-1]


func _deck(section: Vector4, side: float) -> Vector3:
	return Vector3((section.y - 0.085) * side, section.z, section.x)


func _shoulder(section: Vector4, side: float) -> Vector3:
	return Vector3(section.y * side, section.z - 0.075, section.x)


func _sill(section: Vector4, side: float) -> Vector3:
	var arch_distance := absf(absf(section.x) - WHEELBASE_HALF)
	var arch_height := 0.36 + sqrt(maxf(0.445 * 0.445 - arch_distance * arch_distance, 0.0))
	var lower := clampf(arch_height, section.w, section.z - 0.081) if arch_distance < 0.444 else section.w
	return Vector3(section.y * side, lower, section.x)


func _add_wheel_arch(mesh: MeshBuilder, trim: Material, side: float, center: float) -> void:
	for index in range(14):
		var a := PI * index / 14.0
		var b := PI * (index + 1) / 14.0
		var inner_a := _arch_point(a, 0.428, side, center, 0.038)
		var inner_b := _arch_point(b, 0.428, side, center, 0.038)
		var lip_a := _arch_point(a, 0.471, side, center, 0.051)
		var lip_b := _arch_point(b, 0.471, side, center, 0.051)
		var outer_a := _arch_point(a, 0.503, side, center, 0.004)
		var outer_b := _arch_point(b, 0.503, side, center, 0.004)
		mesh.quad(trim, inner_a, inner_b, lip_b, lip_a, Vector3(side, 0.0, 0.0))
		mesh.quad(trim, lip_a, lip_b, outer_b, outer_a, Vector3(side, 0.6, 0.0))


func _arch_point(angle: float, radius: float, side: float, center: float, offset: float) -> Vector3:
	var z := center + cos(angle) * radius
	var section := _body_slice(z)
	return Vector3((section.y + offset) * side, 0.36 + sin(angle) * radius, z)


func _add_cabin(mesh: MeshBuilder, paint: Material, trim: Material, glass: Material, rear_glass: Material) -> void:
	var front_left := Vector3(-0.773, 0.927, -0.83)
	var front_right := Vector3(0.773, 0.927, -0.83)
	var roof_front_left := Vector3(-0.628, 1.50, -0.26)
	var roof_front_right := Vector3(0.628, 1.50, -0.26)
	var roof_back_left := Vector3(-0.630, 1.50, 0.91)
	var roof_back_right := Vector3(0.630, 1.50, 0.91)
	var rear_left := Vector3(-0.750, 0.945, 1.67)
	var rear_right := Vector3(0.750, 0.945, 1.67)
	mesh.quad(paint, front_left, front_right, roof_front_right, roof_front_left, Vector3(0.0, 0.6, -1.0))
	mesh.quad(paint, roof_back_left, roof_back_right, rear_right, rear_left, Vector3(0.0, 0.8, 1.0))
	_window(mesh, [front_left, front_right, roof_front_right, roof_front_left], Vector3(0.0, 0.7, -0.7), trim, glass, 0.065)
	_window(mesh, [rear_left, rear_right, roof_back_right, roof_back_left], Vector3(0.0, 0.8, 0.6), trim, rear_glass, 0.079)

	var crown_fl := Vector3(-0.566, ROOF_HEIGHT, -0.22)
	var crown_fr := Vector3(0.566, ROOF_HEIGHT, -0.22)
	var crown_bl := Vector3(-0.565, ROOF_HEIGHT, 0.86)
	var crown_br := Vector3(0.565, ROOF_HEIGHT, 0.86)
	mesh.quad(paint, crown_fl, crown_fr, crown_br, crown_bl, Vector3.UP)
	mesh.quad(paint, roof_front_left, roof_front_right, crown_fr, crown_fl, Vector3(0.0, 1.0, -0.5))
	mesh.quad(paint, crown_bl, crown_br, roof_back_right, roof_back_left, Vector3(0.0, 1.0, 0.5))
	mesh.quad(paint, roof_front_left, crown_fl, crown_bl, roof_back_left, Vector3(-1.0, 1.0, 0.0))
	mesh.quad(paint, crown_fr, roof_front_right, roof_back_right, crown_br, Vector3(1.0, 1.0, 0.0))

	for side in [-1.0, 1.0]:
		var direction := Vector3(side, 0.14, 0.0)
		var front := Vector3(0.773 * side, 0.927, -0.83)
		var top_front := Vector3(0.628 * side, 1.50, -0.26)
		var top_back := Vector3(0.630 * side, 1.50, 0.91)
		var rear := Vector3(0.750 * side, 0.945, 1.67)
		var pillar_bottom := front.lerp(rear, 0.55)
		var pillar_top := top_front.lerp(top_back, 0.44)
		mesh.quad(paint, front, rear, top_back, top_front, direction)
		_window(mesh, [front, pillar_bottom, pillar_top, top_front], direction, trim, glass, 0.093)
		_window(mesh, [pillar_bottom, rear, top_back, pillar_top], direction, trim, glass, 0.105)


func _window(
	mesh: MeshBuilder,
	corners: Array[Vector3],
	normal_hint: Vector3,
	trim: Material,
	glass: Material,
	inset: float
) -> void:
	var center := (corners[0] + corners[1] + corners[2] + corners[3]) / 4.0
	var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
	if normal.dot(normal_hint) < 0.0:
		normal = -normal
	var frame: Array[Vector3] = []
	var pane: Array[Vector3] = []
	for corner in corners:
		frame.append(corner.lerp(center, inset) + normal * 0.010)
		pane.append(corner.lerp(center, inset + 0.044) + normal * 0.014)
	mesh.quad(trim, frame[0], frame[1], frame[2], frame[3], normal)
	mesh.quad(glass, pane[0], pane[1], pane[2], pane[3], normal)


func _add_bumpers(
	mesh: MeshBuilder,
	trim: Material,
	rubber: Material,
	metal: Material,
	silver: Material,
	ivory_trim: Material,
	indicator: Material
) -> void:
	mesh.box(trim, Vector3(-0.79, 0.34, -2.095), Vector3(0.79, 0.52, -1.935))
	mesh.box(metal, Vector3(-0.59, 0.304, -2.105), Vector3(0.59, 0.365, -1.94))
	mesh.box(rubber, Vector3(-0.70, 0.54, -2.056), Vector3(0.70, 0.69, -1.995))
	for index in range(6):
		var y := 0.555 + index * 0.020
		mesh.box(metal, Vector3(-0.328, y, -2.062), Vector3(0.328, y + 0.007, -2.050))
	for side in [-1.0, 1.0]:
		var lamp := Vector3(HEADLIGHT_POSITION.x * side, HEADLIGHT_POSITION.y, HEADLIGHT_POSITION.z)
		mesh.round_disc(silver, lamp, Vector3.FORWARD, 0.091, 0.015, 14)
		mesh.round_disc(_headlight_lens, lamp + Vector3.FORWARD * 0.012, Vector3.FORWARD, 0.073, 0.01, 14)
		mesh.round_disc(_headlight_lens, lamp + Vector3.FORWARD * 0.019, Vector3.FORWARD, 0.025, 0.009, 10)
		mesh.round_disc(trim, Vector3(side * 0.23, 0.494, -2.113), Vector3.FORWARD, 0.075, 0.094, 14)
		mesh.round_disc(ivory_trim, Vector3(side * 0.23, 0.494, -2.168), Vector3.FORWARD, 0.062, 0.011, 14)

	mesh.box(trim, Vector3(-0.786, 0.362, 1.914), Vector3(0.786, 0.493, 2.092))
	mesh.box(rubber, Vector3(-0.741, 0.554, 2.021), Vector3(0.741, 0.729, 2.048))
	mesh.box(metal, Vector3(-0.225, 0.485, 2.038), Vector3(0.225, 0.572, 2.067))
	mesh.box(ivory_trim, Vector3(-0.166, 0.493, 2.064), Vector3(0.166, 0.565, 2.074))
	for side in [-1.0, 1.0]:
		var x: float = side * 0.535
		mesh.box(_brake, Vector3(x - 0.153, 0.57, 2.045), Vector3(x + 0.153, 0.663, 2.061))
		mesh.box(indicator, Vector3(x - 0.153, 0.671, 2.045), Vector3(x + 0.153, 0.702, 2.060))
		for index in range(6):
			var division := x - 0.128 + index * 0.051
			mesh.box(metal, Vector3(division, 0.571, 2.057), Vector3(division + 0.006, 0.659, 2.063))
	mesh.round_disc(silver, Vector3(-0.525, 0.328, 1.986), Vector3.BACK, 0.047, 0.20, 12)
	mesh.round_disc(rubber, Vector3(-0.525, 0.328, 2.088), Vector3.BACK, 0.035, 0.010, 12)


func _add_details(mesh: MeshBuilder, paint: Material, trim: Material, metal: Material, silver: Material) -> void:
	# The spoiler, hood intake, badges, mirrors, and flaps are part of the same batched body mesh.
	mesh.box(trim, Vector3(-0.86, 1.088, 1.60), Vector3(0.86, 1.15, 1.91))
	mesh.quad(paint, Vector3(-0.813, 1.151, 1.627), Vector3(0.813, 1.151, 1.627), Vector3(0.813, 1.151, 1.814), Vector3(-0.813, 1.151, 1.814), Vector3.UP)
	for side in [-1.0, 1.0]:
		var x: float = 0.67 * side
		mesh.box(metal, Vector3(x - 0.055, 0.851, 1.667), Vector3(x + 0.055, 1.099, 1.794))
		var edge: float = 0.862 * side
		mesh.box(trim, Vector3(edge - 0.046, 0.924, -0.61), Vector3(edge + 0.046, 0.985, -0.49))
		var mirror: float = 0.949 * side
		mesh.box(trim, Vector3(mirror - 0.092, 0.957, -0.654), Vector3(mirror + 0.092, 1.041, -0.511))
		mesh.box(silver, Vector3(mirror - 0.065, 0.971, -0.516), Vector3(mirror + 0.065, 1.024, -0.507))
		var handle: float = 0.88 * side
		mesh.box(metal, Vector3(handle - 0.014, 0.831, 0.52), Vector3(handle + 0.014, 0.858, 0.668))
		var flap_x: float = side * 0.878
		for z in [-0.808, 1.722]:
			mesh.box(trim, Vector3(flap_x - 0.116, 0.181, z - 0.021), Vector3(flap_x + 0.116, 0.497, z + 0.016))
			mesh.box(metal, Vector3(flap_x - 0.087, 0.194, z + 0.012), Vector3(flap_x + 0.087, 0.211, z + 0.019))
	for index in range(5):
		var z := -1.53 + index * 0.085
		var height := _body_slice(z).z
		mesh.box(trim, Vector3(-0.31, height - 0.012, z), Vector3(0.195, height + 0.018, z + 0.035))
	mesh.box(trim, Vector3(-0.046, 1.545, 0.97), Vector3(0.046, 1.579, 1.024))
	mesh.box(silver, Vector3(-0.006, 1.573, 0.995), Vector3(0.006, 1.862, 1.007))


func _add_decal(
	lettering: String,
	at: Vector3,
	orientation: Vector3,
	color: Color,
	point_size: int,
	metres_per_pixel: float
) -> void:
	var decal := Label3D.new()
	decal.layers = CAR_RENDER_LAYER
	decal.text = lettering
	decal.position = at
	decal.rotation = orientation
	decal.pixel_size = metres_per_pixel
	decal.font_size = point_size
	decal.modulate = color
	decal.outline_size = 0
	decal.shaded = true
	decal.double_sided = false
	decal.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	_shell.add_child(decal)


func _build_wheels() -> void:
	var tire := _material(Color("#292c2b"), 0.91)
	var tread := _material(Color("#343835"), 0.94)
	var gunmetal := _material(Color("#292b29"), 0.50, 0.55)
	var rim := _material(Color("#c2b897"), 0.44, 0.46)
	var hub := _material(Color("#666861"), 0.41, 0.65)
	var wheel := MeshBuilder.new()
	var profile := [
		Vector2(-0.151, 0.226), Vector2(-0.154, 0.316), Vector2(-0.124, 0.350),
		Vector2(-0.083, WHEEL_RADIUS), Vector2(0.083, WHEEL_RADIUS),
		Vector2(0.124, 0.350), Vector2(0.154, 0.316), Vector2(0.151, 0.226),
	]
	for index in range(profile.size() - 1):
		wheel.ring(tire, profile[index], profile[index + 1], 36)
	for index in range(36):
		var a := TAU * index / 36.0
		var b := a + 0.066
		for side in [-1.0, 1.0]:
			wheel.quad(tread,
				_wheel_point(0.024 * side, 0.367, a),
				_wheel_point(0.114 * side, 0.357, a + 0.090),
				_wheel_point(0.114 * side, 0.357, b + 0.090),
				_wheel_point(0.024 * side, 0.367, b),
				Vector3(0.0, cos(a), sin(a)))

	for side in [-1.0, 1.0]:
		var outward := Vector3(side, 0.0, 0.0)
		wheel.round_disc(gunmetal, Vector3(side * 0.128, 0.0, 0.0), outward, 0.239, 0.015, 28)
		wheel.ring(rim, Vector2(side * 0.151, 0.214), Vector2(side * 0.154, 0.239), 28)
		wheel.ring(hub, Vector2(side * 0.137, 0.197), Vector2(side * 0.151, 0.214), 28)
		for spoke in range(5):
			var angle := TAU * spoke / 5.0
			wheel.quad(rim,
				_wheel_point(side * 0.161, 0.064, angle - 0.26),
				_wheel_point(side * 0.15, 0.213, angle - 0.081),
				_wheel_point(side * 0.15, 0.213, angle + 0.091),
				_wheel_point(side * 0.161, 0.064, angle + 0.29),
				outward)
			var stud := _wheel_point(side * 0.168, 0.053, angle)
			wheel.round_disc(hub, stud, outward, 0.010, 0.008, 6)
		wheel.round_disc(rim, Vector3(side * 0.157, 0.0, 0.0), outward, 0.072, 0.017, 16)
		wheel.round_disc(hub, Vector3(side * 0.170, 0.0, 0.0), outward, 0.034, 0.016, 12)

	var wheel_mesh := wheel.build()
	for axle in [-WHEELBASE_HALF, WHEELBASE_HALF]:
		for side in [-1.0, 1.0]:
			var steering_pivot := Node3D.new()
			var spin_pivot := Node3D.new()
			var geometry := MeshInstance3D.new()
			geometry.mesh = wheel_mesh
			geometry.layers = CAR_RENDER_LAYER
			steering_pivot.position = Vector3(0.815 * side, WHEEL_RADIUS, axle)
			add_child(steering_pivot)
			steering_pivot.add_child(spin_pivot)
			spin_pivot.add_child(geometry)
			_wheel_spin.append(spin_pivot)
			if axle < 0.0:
				_front_steering.append(steering_pivot)


func _wheel_point(x: float, radius: float, angle: float) -> Vector3:
	return Vector3(x, cos(angle) * radius, sin(angle) * radius)


func _material(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


class MeshBuilder:
	var _surfaces: Dictionary[Material, SurfaceTool] = {}

	func build() -> ArrayMesh:
		var result := ArrayMesh.new()
		for surface in _surfaces.values():
			surface.index()
			surface.commit(result)
		return result

	func quad(material: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
		_triangle(material, a, b, c, outward)
		_triangle(material, a, c, d, outward)

	func box(material: Material, low: Vector3, high: Vector3) -> void:
		var left_front_bottom := Vector3(low.x, low.y, low.z)
		var right_front_bottom := Vector3(high.x, low.y, low.z)
		var left_front_top := Vector3(low.x, high.y, low.z)
		var right_front_top := Vector3(high.x, high.y, low.z)
		var left_back_bottom := Vector3(low.x, low.y, high.z)
		var right_back_bottom := Vector3(high.x, low.y, high.z)
		var left_back_top := Vector3(low.x, high.y, high.z)
		var right_back_top := Vector3(high.x, high.y, high.z)
		quad(material, left_front_bottom, right_front_bottom, right_front_top, left_front_top, Vector3.FORWARD)
		quad(material, left_back_bottom, right_back_bottom, right_back_top, left_back_top, Vector3.BACK)
		quad(material, left_front_bottom, left_back_bottom, left_back_top, left_front_top, Vector3.LEFT)
		quad(material, right_front_bottom, right_back_bottom, right_back_top, right_front_top, Vector3.RIGHT)
		quad(material, left_front_top, right_front_top, right_back_top, left_back_top, Vector3.UP)
		quad(material, left_front_bottom, right_front_bottom, right_back_bottom, left_back_bottom, Vector3.DOWN)

	func ring(material: Material, a: Vector2, b: Vector2, sides: int) -> void:
		var normal_2d := Vector2(a.y - b.y, absf(b.x - a.x)).normalized()
		for index in range(sides):
			var first := TAU * index / sides
			var next := TAU * (index + 1) / sides
			var rim_a := Vector3(0.0, cos(first), sin(first))
			var rim_b := Vector3(0.0, cos(next), sin(next))
			var axle_a := Vector3(a.x, 0.0, 0.0)
			var axle_b := Vector3(b.x, 0.0, 0.0)
			var outward := Vector3(normal_2d.x, 0.0, 0.0) + (rim_a + rim_b) * 0.5 * normal_2d.y
			var normal_a := Vector3(normal_2d.x, 0.0, 0.0) + rim_a * normal_2d.y
			var normal_b := Vector3(normal_2d.x, 0.0, 0.0) + rim_b * normal_2d.y
			var left_first := axle_a + rim_a * a.y
			var right_first := axle_b + rim_a * b.y
			var left_next := axle_a + rim_b * a.y
			var right_next := axle_b + rim_b * b.y
			_triangle(material, left_first, right_first, right_next, outward, [normal_a, normal_a, normal_b])
			_triangle(material, left_first, right_next, left_next, outward, [normal_a, normal_b, normal_b])

	func round_disc(material: Material, center: Vector3, axis: Vector3, radius: float, width: float, sides: int) -> void:
		var tangent := Vector3.UP.cross(axis).normalized()
		var bitangent := axis.cross(tangent).normalized()
		var face_center := center + axis * width * 0.5
		var inner_center := center - axis * width * 0.5
		for index in range(sides):
			var first := TAU * index / sides
			var next := TAU * (index + 1) / sides
			var a := (tangent * cos(first) + bitangent * sin(first)) * radius
			var b := (tangent * cos(next) + bitangent * sin(next)) * radius
			_triangle(material, face_center, face_center + a, face_center + b, axis)
			quad(material, face_center + a, face_center + b, inner_center + b, inner_center + a, a + b)

	func _triangle(
		material: Material,
		a: Vector3,
		b: Vector3,
		c: Vector3,
		outward: Vector3,
		normals := PackedVector3Array()
	) -> void:
		var cross := (b - a).cross(c - a)
		if cross.length_squared() < 0.00000001:
			return
		var clockwise := cross.dot(outward) < 0.0
		var normal := -cross.normalized() if clockwise else cross.normalized()
		if not _surfaces.has(material):
			var created := SurfaceTool.new()
			created.begin(Mesh.PRIMITIVE_TRIANGLES)
			created.set_material(material)
			_surfaces[material] = created
		var surface := _surfaces[material]
		surface.set_normal(normal if normals.is_empty() else normals[0])
		surface.add_vertex(a)
		surface.set_normal(normal if normals.is_empty() else normals[1 if clockwise else 2])
		surface.add_vertex(b if clockwise else c)
		surface.set_normal(normal if normals.is_empty() else normals[2 if clockwise else 1])
		surface.add_vertex(c if clockwise else b)
