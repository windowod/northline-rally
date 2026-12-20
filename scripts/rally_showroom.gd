extends SubViewport

const CarModel := preload("res://scripts/rally_car_model.gd")
const Catalog := preload("res://scripts/vehicles/vehicle_catalog.gd")
const SKY_PANORAMA := preload("res://assets/high-pass-sky.hdr")

var turntable: Node3D
var camera: Camera3D
var contact_shadow: MeshInstance3D
var preview_model: CarModel
var preview_vehicle := -1


func _ready() -> void:
	name = "VehicleShowroom"
	own_world_3d = true
	size = Vector2i(1120, 684)
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(false)

	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = SKY_PANORAMA
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#272a29")
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d3e0ed")
	environment.ambient_light_energy = 0.58
	environment.ambient_light_sky_contribution = 0.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var lighting := WorldEnvironment.new()
	lighting.environment = environment
	add_child(lighting)

	_add_light(Vector3(-4, 6, -5), Color("#fff3dd"), 1.25, true)
	_add_light(Vector3(5, 3, -2), Color("#c1dbf7"), 0.65)
	_add_light(Vector3(0, 5, 5), Color("#ffffff"), 0.85)

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(100, 100)
	_add_surface(floor_mesh, Color("#252826"), Vector3(0.0, -0.16, 0.0))
	var podium := CylinderMesh.new()
	podium.top_radius = 3.0
	podium.bottom_radius = 3.0
	podium.height = 0.13
	podium.radial_segments = 96
	_add_surface(podium, Color("#3a3e3c"), Vector3(0.0, -0.075, 0.0))
	var trim := CylinderMesh.new()
	trim.top_radius = 3.03
	trim.bottom_radius = 3.03
	trim.height = 0.025
	trim.radial_segments = 96
	_add_surface(trim, Color("#77766a"), Vector3(0, -0.105, 0))

	turntable = Node3D.new()
	turntable.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(turntable)
	_build_contact_shadow()
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.position = Vector3(6.0, 3.5, -8.0)
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.60, 0.0))


func show_vehicle(id: int) -> void:
	if preview_vehicle != id:
		var spec := Catalog.create_spec(id)
		if spec == null:
			return
		if is_instance_valid(preview_model):
			preview_model.free()
		preview_model = spec.model_script.new()
		preview_model.configure_spec(spec)
		turntable.add_child(preview_model)
		preview_model.configure_wheel_geometry(spec)
		preview_model.reset_pose()
		preview_model.set_headlights(false)
		preview_vehicle = id
		(contact_shadow.mesh as PlaneMesh).size = Vector2(spec.body_width * 1.35, spec.body_length * 1.12)
		# A common scale keeps the relative sizes understandable and fits the full rotation.
		camera.size = maxf(2.8, spec.body_length * 0.67)
		turntable.rotation.y = 0.0
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(false)


func close() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(false)
	if is_instance_valid(preview_model):
		preview_model.free()
	preview_model = null
	preview_vehicle = -1


func rotate_preview(radians: float) -> void:
	if is_instance_valid(turntable):
		turntable.rotation.y = fposmod(turntable.rotation.y + radians, TAU)



func _add_light(position_3d: Vector3, color: Color, energy: float, shadows := false) -> void:
	var light := DirectionalLight3D.new()
	light.position = position_3d
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = shadows
	light.shadow_bias = 0.025
	light.shadow_normal_bias = 0.1
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 16.0
	add_child(light)
	light.look_at(Vector3.ZERO)


func _build_contact_shadow() -> void:
	# A soft contact shadow remains visible under the wheels even when the car
	# is viewed from the light's direction.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.54, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0.86), Color(0, 0, 0, 0.55), Color.TRANSPARENT])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 128
	texture.height = 128
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	contact_shadow = MeshInstance3D.new()
	contact_shadow.mesh = PlaneMesh.new()
	contact_shadow.material_override = material
	contact_shadow.position.y = 0.006
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turntable.add_child(contact_shadow)


func _add_surface(mesh: Mesh, color: Color, position_3d: Vector3) -> void:
	var surface := MeshInstance3D.new()
	surface.mesh = mesh
	surface.position = position_3d
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.86
	surface.material_override = material
	add_child(surface)
