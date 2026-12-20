extends SceneTree

const R04 := preload("res://scripts/rally_imported_model.gd")
const Northline := preload("res://scripts/rally_car_model.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	print("PASS " if condition else "FAIL ", label)
	if not condition:
		failures += 1


func _run() -> void:
	var vehicle := RigidBody3D.new()
	vehicle.freeze = true
	root.add_child(vehicle)
	var r04 := R04.new()
	vehicle.add_child(r04)
	var ghost := R04.new()
	root.add_child(ghost)
	var northline := Northline.new()
	root.add_child(northline)

	_check(r04._wheel_spin.size() == 4 and r04._front_steering.size() == 2,
		"R04 retains all wheel and steering pivots")
	_check(r04._reflection_probe != null and ghost._reflection_probe == null,
		"Only the player vehicle creates a reflection probe")
	_check(r04._headlight_lens is ShaderMaterial and r04._brake is ShaderMaterial,
		"Both R04 lenses have game shaders")
	_check(r04._headlight_lens != ghost._headlight_lens and r04._brake != ghost._brake,
		"Lamp state is per-instance")

	r04.set_headlights(true)
	_check(r04._headlight_lens.get_shader_parameter("emission_energy") > 0.0
		and r04._headlight_beams[0].visible and r04._headlight_beams[1].visible,
		"R04 beams and lens are on")
	_check(ghost._headlight_lens.get_shader_parameter("emission_energy") == 0.0
		and not ghost._headlight_beams[0].visible, "Other instance remains dark")
	r04.set_headlights(false)
	_check(r04._headlight_lens.get_shader_parameter("emission_energy") == 0.0
		and not r04._headlight_beams[0].visible, "R04 lamps turn off")

	r04.update_motion(0.016, 10.0, 0.1, 0.0, 0.0, true)
	_check(is_equal_approx(r04._brake.get_shader_parameter("emission_energy"), 1.7)
		and absf(r04._wheel_spin[0].rotation.x) > 0.01, "R04 brake emission rises and wheels animate")
	r04.reset_pose()
	_check(is_equal_approx(r04._brake.get_shader_parameter("emission_energy"), 0.32),
		"R04 brake emission resets")
	r04.update_wheel_physics([], true)
	_check(is_equal_approx(r04._brake.get_shader_parameter("emission_energy"), 1.7),
		"Physics path raises R04 brake emission")
	r04.update_wheel_physics([], false)
	_check(is_equal_approx(r04._brake.get_shader_parameter("emission_energy"), 0.32),
		"Physics path releases R04 brake emission")

	northline.set_headlights(true)
	northline.update_motion(0.016, 0.0, 0.0, 0.0, 0.0, true)
	_check(is_equal_approx(northline._headlight_lens.emission_energy_multiplier, 1.9)
		and is_equal_approx(northline._brake.emission_energy_multiplier, 1.7),
		"Northline standard materials still work")

	var paint_found := false
	for child in r04._asset.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var material := mesh.get_active_material(0) as ShaderMaterial
		if material != null and material.shader == R04.SurfaceShader and material.get_shader_parameter("textured_paint"):
			paint_found = material.get_shader_parameter("gravel_dust") == R04.GravelDust
			break
	_check(paint_found, "Imported body uses the generated gravel mask")
	_check(r04._headlight_lens.get_shader_parameter("lens_prisms") == R04.LensPrisms
		and r04._brake.get_shader_parameter("lens_prisms") == R04.LensPrisms,
		"Front and rear optics use the generated prism map")
	var ghost_material := StandardMaterial3D.new()
	for child in ghost.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_override = ghost_material
	ghost.free()
	_check(is_instance_valid(r04) and r04._brake.get_shader_parameter("emission_energy") == 0.32,
		"Destroying an overridden ghost preserves the player materials")
	print("Visual acceptance failures: ", failures)
	quit(failures)
