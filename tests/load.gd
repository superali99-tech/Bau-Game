extends Node3D
## Grafiklast je Detailstufe und Weltteil: Dreiecke, Zeichenaufrufe und Zeit je Bild.
## -- q=0;1;2;3 view=stadt|menue|strasse parts=1 lod=<Pixel> splits=1|2|4

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

func _frames(n: int) -> float:
	var t := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
	return (Time.get_ticks_usec() - t) / 1000.0 / n

func _line(name_: String, ms: float) -> void:
	var tri := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var objs := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	print("%-26s %8d Dreiecke %5d Aufrufe %5d Objekte %7.0f ms" % [name_, tri, calls, objs, ms])

func _ready() -> void:
	var w := WorldSetup.showcase(4)
	var n := int(_arg("n", "2"))
	for q in _arg("q", "0;1;2;3").split(";"):
		var p: Dictionary = Cfg.PRESETS[int(q)].duplicate()
		p.detail = int(q)
		var v := WorldView.new()
		add_child(v)
		v.setup(w, 0, p)
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		if _arg("lod", "") != "":
			get_viewport().mesh_lod_threshold = float(_arg("lod", "1"))
		if _arg("splits", "") != "":
			v.atm.sun.directional_shadow_mode = [0, 0, 1, 1, 2][int(_arg("splits", "2"))]
		get_viewport().scaling_3d_scale = float(_arg("scale", "0.5"))
		for place in _arg("view", "stadt;menue;strasse").split(";"):
			var hb := w.market.main_harbor(w.factions[0]).center()
			match place:
				"menue":
					MenuScene.arrange(v)
				"strasse":
					v.fixed_day = 0.42
					v.rig.jump(Vector3(hb.x, 0, hb.y - 160.0), 28.0)
				_:
					v.fixed_day = 0.42
					v.rig.jump(Vector3(hb.x, 0, hb.y - 160.0), 190.0)
			for i in 30:
				v.update(0.2, w.time, false)
			await _frames(2)
			_line("Stufe %s, %s" % [q, place], await _frames(n))
			if _arg("parts", "0") == "1":
				for k in ["ter", "water", "veg", "builds", "modules", "people", "ships", "fx", "deposits"]:
					var node: Node3D = v.get(k)
					_hide(v, k, node, false)
					await _frames(2)
					_line("    ohne " + k, await _frames(n))
					_hide(v, k, node, true)
				v.atm.sun.shadow_enabled = false
				await _frames(2)
				_line("    ohne Schatten", await _frames(n))
				v.atm.sun.shadow_enabled = p.shadows
		remove_child(v)
		v.free()
		await get_tree().process_frame
	get_tree().quit()

func _hide(v: WorldView, k: String, node: Node3D, on: bool) -> void:
	node.visible = on
	if k == "builds":
		for it: BuildingView.Item in v.builds.items.values():
			RenderingServer.instance_set_visible(it.rid, on)
			for e: RID in it.extra:
				RenderingServer.instance_set_visible(e, on)
