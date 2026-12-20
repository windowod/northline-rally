extends "res://scripts/rally_car_model.gd"

const R04_ASSET := preload("res://assets/vehicles/northline_r04/northline_r04.glb")
const SurfaceShader := preload("res://shaders/rally_vehicle_surface.gdshader")
const LensShader := preload("res://shaders/rally_vehicle_lens.gdshader")
const TireShader := preload("res://shaders/rally_vehicle_tire.gdshader")
const GravelDust := preload("res://assets/vehicles/northline_r04/gravel_dust.png")
const LensPrisms := preload("res://assets/vehicles/northline_r04/lens_prisms.png")
const WHEEL_NAMES: Array[StringName] = [&"WheelFrontLeft", &"WheelFrontRight", &"WheelRearLeft", &"WheelRearRight"]
const HEADLIGHT_NAMES: Array[StringName] = [&"HeadlightLeft", &"HeadlightRight"]
const VISUAL_RIDE_OFFSET := -0.015
const REFLECTION_REFRESH_DISTANCE := 28.0

var _asset: Node3D
var _asset_wheel_radius := WHEEL_RADIUS
var _reflection_probe: ReflectionProbe
var _detail_materials: Dictionary[String, Material] = {}


func _ready() -> void:
	_asset = _asset_scene().instantiate()
	super._ready()
	if get_parent() is PhysicsBody3D:
		_build_reflections()


func _asset_scene() -> PackedScene:
	return R04_ASSET


func _build_reflections() -> void:
	_reflection_probe = ReflectionProbe.new()
	_reflection_probe.name = "VehicleReflections"
	_reflection_probe.top_level = true
	_reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_reflection_probe.size = Vector3(100.0, 28.0, 100.0)
	_reflection_probe.blend_distance = 10.0
	_reflection_probe.max_distance = 55.0
	_reflection_probe.cull_mask = WORLD_RENDER_LAYER
	_reflection_probe.reflection_mask = CAR_RENDER_LAYER
	_reflection_probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	_reflection_probe.mesh_lod_threshold = 3.0
	add_child(_reflection_probe)
	_reflection_probe.global_position = global_position + Vector3.UP


func _process(_delta_time: float) -> void:
	if not is_instance_valid(_reflection_probe):
		return
	var target := global_position + Vector3.UP
	if _reflection_probe.global_position.distance_squared_to(target) > REFLECTION_REFRESH_DISTANCE * REFLECTION_REFRESH_DISTANCE:
		_reflection_probe.global_position = target


func _build_body() -> void:
	_asset.position.y += VISUAL_RIDE_OFFSET
	_shell.add_child(_asset)
	var meshes := _asset.find_children("*", "MeshInstance3D", true, false)
	for child in meshes:
		var geometry := child as MeshInstance3D
		geometry.layers = CAR_RENDER_LAYER
		if geometry.mesh == null:
			continue
		for index in geometry.mesh.get_surface_count():
			var source := geometry.get_active_material(index) as StandardMaterial3D
			if source == null:
				continue
			var material_name := source.resource_name
			if not _detail_materials.has(material_name):
				_detail_materials[material_name] = _detail_material(source)
			geometry.set_surface_override_material(index, _detail_materials[material_name])
	_headlight_lens = _detail_materials.get("VehicleHeadlights")
	_brake = _detail_materials.get("VehicleTaillights")
	assert(_headlight_lens != null and _brake != null, "Vehicle asset is missing its lamp materials")


func _build_wheels() -> void:
	var radius_sum := 0.0
	for index in WHEEL_NAMES.size():
		var imported := _asset_node(WHEEL_NAMES[index])
		if imported == null:
			continue
		var steering := Node3D.new()
		var spin := Node3D.new()
		steering.position = to_local(imported.global_position)
		radius_sum += steering.position.y - VISUAL_RIDE_OFFSET
		add_child(steering)
		steering.add_child(spin)
		imported.reparent(spin)
		_wheel_spin.append(spin)
		if index < 2:
			_front_steering.append(steering)
	if not _wheel_spin.is_empty():
		_asset_wheel_radius = maxf(0.1, radius_sum / _wheel_spin.size())


func _build_headlights() -> void:
	super._build_headlights()
	for index in _headlight_beams.size():
		var marker := _asset_node(HEADLIGHT_NAMES[index])
		var beam := _headlight_beams[index]
		if marker != null:
			beam.position = _shell.to_local(marker.global_position) + Vector3.FORWARD * 0.035
		beam.light_color = Color("#fff0d8")
		beam.light_energy = 3.5
		beam.spot_range = 42.0
		beam.spot_angle = 22.0
		beam.spot_attenuation = 1.35
		beam.spot_angle_attenuation = 1.7


func _asset_node(node_name: StringName) -> Node3D:
	var required := _asset.find_child(node_name, true, false) as Node3D
	if required == null:
		push_error("Vehicle asset is missing node " + node_name)
	return required


func update_motion(
	delta: float,
	forward_speed: float,
	steering_angle: float,
	acceleration: float,
	cornering: float,
	braking: bool
) -> void:
	var spin_speed := forward_speed * WHEEL_RADIUS / _asset_wheel_radius
	super.update_motion(delta, spin_speed, steering_angle, acceleration, cornering, braking)


func _detail_material(source: StandardMaterial3D) -> Material:
	match source.resource_name:
		"VehiclePaint":
			var paint := _surface_material(Color("#e4e2d9"), 0.16, 0.34, 0.75, 0.86)
			paint.set_shader_parameter("textured_paint", true)
			paint.set_shader_parameter("paint_map", source.albedo_texture)
			return paint
		"VehicleTrim":
			return _surface_material(Color("#24292b"), 0.0, 0.73, 0.0, 0.52)
		"VehicleWheelAlloy":
			var alloy := _surface_material(Color("#b2afa5"), 0.72, 0.42, 0.15, 0.48)
			alloy.set_shader_parameter("wheel_surface", true)
			return alloy
		"VehicleTire":
			var tire := ShaderMaterial.new()
			tire.shader = TireShader
			tire.set_shader_parameter("gravel_dust", GravelDust)
			return tire
		"VehicleHeadlights":
			return _lens_material(0, 0.0)
		"VehicleTaillights":
			return _lens_material(1, 0.32)
		"VehicleIndicators":
			return _lens_material(2, 0.0)
		"VehicleGlass":
			var glass := source.duplicate() as StandardMaterial3D
			glass.albedo_color = Color(0.16, 0.23, 0.28, 0.58)
			glass.metallic = 0.02
			glass.roughness = 0.10
			glass.clearcoat_enabled = true
			glass.clearcoat = 0.65
			glass.clearcoat_roughness = 0.14
			return glass
		"VehicleChrome":
			var chrome := source.duplicate() as StandardMaterial3D
			chrome.albedo_color = Color("#aeb4b7")
			chrome.metallic = 0.88
			chrome.roughness = 0.25
			return chrome
		_:
			return source


func _surface_material(
	color: Color, metal: float, roughness: float, varnish: float, dust: float
) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SurfaceShader
	material.set_shader_parameter("base_color", color)
	material.set_shader_parameter("surface_metallic", metal)
	material.set_shader_parameter("surface_roughness", roughness)
	material.set_shader_parameter("varnish", varnish)
	material.set_shader_parameter("dust_amount", dust)
	material.set_shader_parameter("gravel_dust", GravelDust)
	return material


func _lens_material(kind: int, energy: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = LensShader
	material.set_shader_parameter("lens_type", kind)
	material.set_shader_parameter("emission_energy", energy)
	material.set_shader_parameter("lens_prisms", LensPrisms)
	return material
