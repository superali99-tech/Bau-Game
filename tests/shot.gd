extends Node3D
## Entwicklerwerkzeug: laufende Partie rendern.
## -- out=x.png mode=endless map=hesperia ai=0 min=2 x= z= dist= yaw= pitch= [day=] [season=] q=2 [show=1 Kulissenstadt] [sim=3 Sekunden Lauf]

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var w: GameWorld
	if _arg("show", "0") == "1":
		w = WorldSetup.showcase(int(_arg("seed", "4")))
	else:
		w = WorldSetup.create({"mode": _arg("mode", "endless"), "map": _arg("map", "hesperia"), "ai": int(_arg("ai", "0")), "seed": int(_arg("seed", "3")), "pirates": false, "players": [{"name": "Test", "color": 0}]})
	var bot: Object = null
	for i in int(float(_arg("min", "0")) * 300.0):
		w.tick()
	var t1 := Time.get_ticks_msec()
	var v := WorldView.new()
	add_child(v)
	v.setup(w, 0, {"detail": int(_arg("q", "2")), "mirror": _arg("mirror", "0") == "1"})
	var t2 := Time.get_ticks_msec()
	var hb: Building = w.market.main_harbor(w.factions[0])
	var c := hb.center() if hb else Vector2(2048, 2048)
	if _arg("x", "") != "":
		c = Vector2(float(_arg("x", "0")), float(_arg("z", "0"))) * 4.0
	elif _arg("on", "") != "":
		for b: Building in w.buildings.values():
			if b.type == _arg("on", "") and b.fid == int(_arg("fid", "0")):
				c = b.center()
	v.rig.yaw = deg_to_rad(float(_arg("yaw", "30")))
	v.rig.pitch = deg_to_rad(float(_arg("pitch", "42")))
	v.rig._yaw = v.rig.yaw
	v.rig._pitch = v.rig.pitch
	v.rig.jump(Vector3(c.x, 0, c.y), float(_arg("dist", "300")))
	v.fixed_day = float(_arg("day", "0.45"))
	v.fixed_season = float(_arg("season", "1"))
	v.atm.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	if _arg("rough", "") != "":
		v.builds.set_rough(float(_arg("rough", "0")))
	for k in ["cloud", "rain", "snow", "fog", "storm", "wind"]:
		if _arg(k, "") != "":
			w.weather[k] = float(_arg(k, "0"))
	w.weather_t = 1e9
	v.atm.snap(w.weather)
	if _arg("battle", "0") == "1":
		w.dip.set_treaty(0, 1, "war", true)
		var hc := w.market.main_harbor(w.factions[0])
		var q := w.mil.nav.front(hc, -70.0)
		c = q
		for k in 3:
			w.mil.spawn(0, ["legion", "archers", "cavalry"][k], q.x + (k - 1) * 22.0, q.y)
			w.mil.spawn(1, ["auxilia", "legion", "archers"][k], q.x + (k - 1) * 22.0, q.y - 60.0)
		var ids := []
		for s in w.mil.of(0):
			ids.append(s.id)
			v.army.selected[s.id] = true
		w.execute(0, {"do": "order", "ids": ids, "x": q.x, "z": q.y - 40.0, "attack": true})
		var sea := w.mil.nav.front(hc, 90.0)
		w.mil.spawn(0, "trireme", sea.x, sea.y)
		w.mil.spawn(1, "liburna", sea.x + 40.0, sea.y + 12.0)
		if _arg("sea", "0") == "1":
			c = sea
		v.rig.jump(Vector3(c.x, 0, c.y), float(_arg("dist", "300")))
	var alpha := 0.0
	var ticks := int(float(_arg("sim", "4")) * 5.0)
	for i in ticks:
		w.tick()
		v.update(0.2, w.time, false)
	for i in 14:
		v.veg.update_view(v.rig.cam.global_position, v.rig._focus, v.rig.height_above())
	for i in int(_arg("frames", "4")):
		v.update(0.05, w.time, false)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_arg("out", "/tmp/w.png"))
	print("Karte: Welt %d ms, Ansicht %d ms, Gebaeude %d, Dreiecke %d, Aufrufe %d" % [t1 - t0, t2 - t1, w.buildings.size(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()
