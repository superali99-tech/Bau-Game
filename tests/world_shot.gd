extends Node3D
## Entwicklerwerkzeug: Weltansicht ohne Simulation rendern.
## -- out=x.png map=hesperia x=514 z=696 dist=300 yaw=30 pitch=40 day=0.45 season=1 [cloud= rain= snow= fog= storm=] [q=2] [mirror=1]

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var map := MapData.load_map(_arg("map", "hesperia"))
	var t1 := Time.get_ticks_msec()
	var q := int(_arg("q", "2"))
	var ter := TerrainView.new()
	add_child(ter)
	ter.setup(map)
	ter.set_detail(q)
	var atm := Atmosphere.new()
	add_child(atm)
	atm.setup()
	atm.set_quality(q, false)
	var wat := WaterView.new()
	add_child(wat)
	wat.setup(map, ter.depth_tex)
	wat.set_mirror(_arg("mirror", "0") == "1", atm.sky)
	var t2 := Time.get_ticks_msec()
	var veg := VegetationView.new()
	add_child(veg)
	veg.setup(map, func(_i: int) -> bool: return true, ter.ground_tex)
	veg.build_all()
	var t3 := Time.get_ticks_msec()
	var rig := CameraRig.new()
	add_child(rig)
	rig.map = map
	rig.yaw = deg_to_rad(float(_arg("yaw", "30")))
	rig.pitch = deg_to_rad(float(_arg("pitch", "42")))
	rig._yaw = rig.yaw
	rig._pitch = rig.pitch
	rig.jump(Vector3(float(_arg("x", "514")) * 4, 0, float(_arg("z", "696")) * 4), float(_arg("dist", "300")))
	var w := {"cloud": float(_arg("cloud", "0.45")), "rain": float(_arg("rain", "0")), "snow": float(_arg("snow", "0")),
		"fog": float(_arg("fog", "0")), "storm": float(_arg("storm", "0")), "wind": float(_arg("wind", "0.4"))}
	atm.snap(w)
	atm.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	for i in int(_arg("frames", "6")):
		var cam := rig.cam.global_position
		RenderingServer.global_shader_parameter_set("pax_cam", cam)
		atm.apply(float(_arg("day", "0.45")), float(_arg("season", "1")), w, float(_arg("t", "30")) if i == 0 else 0.3)
		atm.fit_shadows(rig.height_above())
		wat.set_sun(atm.sun_dir, atm.haze, atm.storm_level())
		wat.update_view(rig.cam, atm.env)
		ter.update_view(cam)
		veg.update_view(cam, rig._focus, rig.height_above())
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_arg("out", "/tmp/w.png"))
	print("Karte %d ms, Ansicht %d ms, Baeume %d ms (%d), Kacheln %d, Dreiecke %d, Aufrufe %d" % [t1 - t0, t2 - t1, t3 - t2, veg.tree_count(), ter.node_count(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()
