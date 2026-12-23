extends Node3D
## Entwicklerwerkzeug: rendert Modelle als Kontaktbogen.
## godot --path . res://tests/viewer.tscn -- out=/tmp/x.png models=a,b,c [cols=4] [cell=20] [yaw=35] [pitch=32] [night=0] [season=1]

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

func _ready() -> void:
	var names := _arg("models", "house1_a").split(",")
	var cols := int(_arg("cols", "4"))
	var cell := float(_arg("cell", "0"))
	var night := float(_arg("night", "0"))
	RenderingServer.global_shader_parameter_set("pax_night", night)
	RenderingServer.global_shader_parameter_set("pax_season", float(_arg("season", "1")))
	RenderingServer.global_shader_parameter_set("pax_wet", float(_arg("wet", "0")))
	RenderingServer.global_shader_parameter_set("pax_snow", float(_arg("snow", "0")))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.58, 0.72) * lerpf(1.0, 0.08, night)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.72, 0.88)
	env.ambient_light_energy = lerpf(0.75, 0.12, night)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, float(_arg("sun", "32")), 0)
	sun.light_energy = lerpf(2.4, 0.08, night)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400
	add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.34, 0.38, 0.22)
	gm.roughness = 1.0
	g.material_override = gm
	add_child(g)
	Mats.unit.set_shader_parameter("on_ground", false)
	Mats.unit_slope.set_shader_parameter("on_ground", false)
	RenderingServer.global_shader_parameter_set("pax_sim", 3.3)
	var maxs := 0.0
	var ms: Array[Mesh] = []
	for n in names:
		var m := Mats.mesh(n)
		ms.append(m)
		var bb := m.get_aabb()
		maxs = maxf(maxs, maxf(bb.size.x, bb.size.z))
	if cell <= 0.0:
		cell = maxs * 1.12 + 1.0
	var rows := ceili(names.size() / float(cols))
	for i in ms.size():
		var mi := MeshInstance3D.new()
		mi.mesh = ms[i]
		mi.position = Vector3((i % cols - (cols - 1) * 0.5) * cell, 0, (i / cols - (rows - 1) * 0.5) * cell)
		if names[i].begins_with("man") or names[i].begins_with("wom") or _arg("mm", "0") == "1":
			mi.free()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = ms[i]
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D())
			mm.set_instance_custom_data(0, Color(0, float(_arg("spd", "1.3")), 0, float(int(_arg("anim", "0")) + 16 * (i % 12)) + 0.1 * (i % 9)))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = Vector3((i % cols - (cols - 1) * 0.5) * cell, 0, (i / cols - (rows - 1) * 0.5) * cell)
			add_child(mmi)
			continue
		add_child(mi)
		mi.set_instance_shader_parameter("inst_state", Vector4(1000, 0, 0.7, fmod(i * 0.37, 1.0)))
	var cam := Camera3D.new()
	var yaw := deg_to_rad(float(_arg("yaw", "30")))
	var pitch := deg_to_rad(float(_arg("pitch", "36")))
	cam.fov = 30
	var span := maxf(cols * cell / 1.72, rows * cell * sin(pitch) + 6.0) * float(_arg("zoom", "1.0"))
	var dist := span / (2.0 * tan(deg_to_rad(15.0))) + float(_arg("dist", "0"))
	var tgt := Vector3(float(_arg("tx", "0")), float(_arg("ty", "2")), float(_arg("tz", "0")))
	cam.position = tgt + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	add_child(cam)
	cam.look_at(tgt)
	cam.far = 2000
	cam.current = true
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_arg("out", "/tmp/view.png"))
	get_tree().quit()
