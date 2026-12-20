extends "res://scripts/rally_imported_model.gd"

const H05_ASSET := preload("res://assets/vehicles/northline_h05/northline_h05.glb")
const H05Paint := preload("res://assets/vehicles/northline_h05/paint.png")
const H05Materials := preload("res://assets/vehicles/northline_h05/materials.png")
const S03_ASSET := preload("res://assets/vehicles/northline_s03/northline_s03.glb")
const S03Paint := preload("res://assets/vehicles/northline_s03/paint.png")
const S03Materials := preload("res://assets/vehicles/northline_s03/materials.png")
const ClassicSurface := preload("res://shaders/rally_classic_surface.gdshader")
const ClassicGlazing := preload("res://shaders/rally_classic_glazing.gdshader")


var _s03 := false


func configure_spec(spec: Resource) -> void:
	_s03 = spec.id == 3


func _asset_scene() -> PackedScene:
	return S03_ASSET if _s03 else H05_ASSET


func _detail_material(source: StandardMaterial3D) -> Material:
	if source.resource_name == "ClassicGlazing":
		var glass := ShaderMaterial.new()
		glass.shader = ClassicGlazing
		glass.set_shader_parameter("paint_map", S03Paint if _s03 else H05Paint)
		glass.set_shader_parameter("material_map", S03Materials if _s03 else H05Materials)
		return glass
	if source.resource_name in ["ClassicPaint", "VehicleHeadlights", "VehicleTaillights"]:
		var material := ShaderMaterial.new()
		material.shader = ClassicSurface
		material.set_shader_parameter("paint_map", S03Paint if _s03 else H05Paint)
		material.set_shader_parameter("material_map", S03Materials if _s03 else H05Materials)
		if _s03:
			material.set_shader_parameter("livery_color", Color("#d73227"))
			material.set_shader_parameter("secondary_color", Color("#941e1d"))
			material.set_shader_parameter("accent_color", Color("#323735"))
		material.set_shader_parameter("gravel_dust", GravelDust)
		material.set_shader_parameter("lens_prisms", LensPrisms)
		material.set_shader_parameter("emission_energy", 0.32 if source.resource_name == "VehicleTaillights" else 0.0)
		return material
	if source.resource_name == "VehicleWheelAlloy":
		var alloy := _surface_material(Color("#b2b8ba"), 0.52, 0.49, 0.14, 0.49)
		alloy.set_shader_parameter("wheel_surface", true)
		return alloy
	return super._detail_material(source)


func _build_body() -> void:
	super._build_body()
	_build_cabin()


func _build_cabin() -> void:
	# Both source models have a closed exterior. Fit a compact competition cabin
	# beneath their existing window geometry, with a common rally safety layout.
	var mesh := MeshBuilder.new()
	var cabin := _material(Color("#202729"), 0.86)
	var fabric := _material(Color("#303941"), 0.88)
	var bolsters := _material(Color("#151c20"), 0.85)
	var harness := _material(Color("#b74332" if _s03 else "#536a9f"), 0.83)
	var cage := _material(Color("#62696b"), 0.47, 0.28)
	var dashboard := _material(Color("#1b2224"), 0.92)
	mesh.box(cabin, Vector3(-0.62, 0.47, -0.85), Vector3(0.62, 0.56, 1.11))
	mesh.box(dashboard, Vector3(-0.60, 0.72, -0.78), Vector3(0.60, 0.87, -0.48))
	mesh.box(cabin, Vector3(-0.60, 0.76, 0.82), Vector3(0.60, 0.84, 1.27))
	mesh.box(cabin, Vector3(-0.12, 0.56, -0.58), Vector3(0.12, 0.76, 0.32))
	for side in [-1.0, 1.0]:
		var center: float = 0.31 * side
		mesh.box(fabric, Vector3(center - 0.17, 0.57, -0.38), Vector3(center + 0.17, 0.69, 0.13))
		# Two tilted, tapered sporting seats with separate shoulder and head pads.
		var bottom := Vector3(center, 0.66, 0.08)
		var shoulder := Vector3(center, 1.03, 0.23)
		var head := Vector3(center, 1.19, 0.27)
		_seat_panel(mesh, fabric, bottom, shoulder, 0.17, 0.20)
		_seat_panel(mesh, bolsters, shoulder, head, 0.20, 0.13)
		for edge in [-1.0, 1.0]:
			var a := bottom + Vector3(0.16 * edge, 0.0, -0.015)
			var b := shoulder + Vector3(0.195 * edge, 0.0, -0.075)
			_tube(mesh, bolsters, a, b, 0.035, 8)
			_tube(mesh, harness, bottom + Vector3(edge * 0.065, 0.04, -0.052),
				shoulder + Vector3(edge * 0.080, 0.01, -0.051), 0.021, 6)
		# Thick main hoop and rear diagonals sit inside the window frames.
		var lower := Vector3(0.54 * side, 0.62, 0.31)
		var upper := Vector3(0.47 * side, 1.27, 0.31)
		_tube(mesh, cage, lower, upper, 0.025, 10)
		_tube(mesh, cage, upper, Vector3(side * 0.53, 0.75, 1.12), 0.022, 10)
		_tube(mesh, cage, upper, Vector3(side * 0.49, 1.19, -0.24), 0.022, 10)
	_tube(mesh, cage, Vector3(-0.47, 1.27, 0.31), Vector3(0.47, 1.27, 0.31), 0.025, 10)
	_tube(mesh, cage, Vector3(-0.47, 1.26, 0.31), Vector3(0.53, 0.76, 1.12), 0.021, 10)
	# The wheel, hub and spokes are part of the cabin mesh so the ghost uses the same silhouette.
	var steering_center := Vector3(-0.31, 0.91, -0.40)
	for index in 24:
		var a := TAU * index / 24.0
		var b := TAU * (index + 1) / 24.0
		_tube(mesh, bolsters, steering_center + Vector3(cos(a), sin(a) * 0.85, -sin(a) * 0.4) * 0.15,
			steering_center + Vector3(cos(b), sin(b) * 0.85, -sin(b) * 0.4) * 0.15, 0.018, 6)
	for angle in [PI * 0.1, PI * 0.9, PI * 1.5]:
		_tube(mesh, dashboard, steering_center,
			steering_center + Vector3(cos(angle), sin(angle) * 0.85, -sin(angle) * 0.4) * 0.14, 0.018, 6)
	var geometry := MeshInstance3D.new()
	geometry.name = "RallyCabin"
	geometry.mesh = mesh.build()
	geometry.layers = CAR_RENDER_LAYER
	_shell.add_child(geometry)


func _seat_panel(mesh: MeshBuilder, material: Material, lower: Vector3, upper: Vector3, lower_width: float, upper_width: float) -> void:
	var thickness := Vector3(0.0, 0.0, 0.06)
	var a := lower + Vector3.LEFT * lower_width
	var b := lower + Vector3.RIGHT * lower_width
	var c := upper + Vector3.RIGHT * upper_width
	var d := upper + Vector3.LEFT * upper_width
	mesh.quad(material, a, b, c, d, Vector3.FORWARD)
	mesh.quad(material, a + thickness, b + thickness, c + thickness, d + thickness, Vector3.BACK)
	mesh.quad(material, a, d, d + thickness, a + thickness, Vector3.LEFT)
	mesh.quad(material, b, c, c + thickness, b + thickness, Vector3.RIGHT)
	mesh.quad(material, d, c, c + thickness, d + thickness, Vector3.UP)
	mesh.quad(material, a, b, b + thickness, a + thickness, Vector3.DOWN)


func _tube(mesh: MeshBuilder, material: Material, start: Vector3, finish: Vector3, radius: float, segments: int) -> void:
	var axis := (finish - start).normalized()
	var tangent := axis.cross(Vector3.FORWARD).normalized() if absf(axis.z) < 0.9 else axis.cross(Vector3.UP).normalized()
	var bitangent := axis.cross(tangent)
	for index in segments:
		var a := TAU * index / segments
		var b := TAU * (index + 1) / segments
		var first := (tangent * cos(a) + bitangent * sin(a)) * radius
		var next := (tangent * cos(b) + bitangent * sin(b)) * radius
		mesh.quad(material, start + first, start + next, finish + next, finish + first, first + next)
