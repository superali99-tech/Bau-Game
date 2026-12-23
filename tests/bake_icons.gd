extends Node
## Rendert Symbole aus 3D-Modellen (Waren, Gebaeude, Einheiten, Figuren) als PNG.
## -- src=<Ordner mit glb> | set=buildings|units|busts  out=<Ordner> size=256x256 [only=a,b]

var vp: SubViewport
var cam: Camera3D
var holder: Node3D

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

func _ready() -> void:
	var sz := _arg("size", "256x256").split("x")
	vp = SubViewport.new()
	vp.size = Vector2i(int(sz[0]), int(sz[1]))
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.92)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.22
	env.adjustment_contrast = 1.06
	# Spiegelbild fuer Metalle
	var sky := Sky.new()
	var pm := ProceduralSkyMaterial.new()
	pm.sky_top_color = Color(0.55, 0.62, 0.75)
	pm.sky_horizon_color = Color(1.0, 0.92, 0.78)
	pm.ground_horizon_color = Color(0.45, 0.33, 0.22)
	pm.ground_bottom_color = Color(0.12, 0.09, 0.07)
	sky.sky_material = pm
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	for l in [[Vector3(-42, 34, 0), 2.1, Color(1.0, 0.95, 0.86), true], [Vector3(-18, -120, 0), 0.55, Color(0.7, 0.8, 1.0), false], [Vector3(-30, 170, 0), 0.9, Color(1.0, 0.85, 0.6), false]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		d.shadow_enabled = l[3]
		d.directional_shadow_max_distance = 200.0
		vp.add_child(d)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 600.0
	vp.add_child(cam)
	holder = Node3D.new()
	vp.add_child(holder)
	RenderingServer.global_shader_parameter_set("pax_night", 0.0)
	RenderingServer.global_shader_parameter_set("pax_wet", 0.0)
	RenderingServer.global_shader_parameter_set("pax_snow", 0.0)
	RenderingServer.global_shader_parameter_set("pax_season", 1.4)
	RenderingServer.global_shader_parameter_set("pax_wind", Vector4(0.8, 0.6, 0.1, 0))
	var out := _arg("out", "/tmp/icons")
	DirAccess.make_dir_recursive_absolute(out)
	var only := _arg("only", "")
	var jobs := []
	var src := _arg("src", "")
	if src != "":
		for f in DirAccess.get_files_at(src):
			if f.ends_with(".glb"):
				jobs.append([f.get_basename(), _load(src + "/" + f), 24.0, 28.0, 0.02])
	elif _arg("set", "") == "buildings":
		for id in DB.build_ids:
			var m := "house1_a" if id == "house" else id
			if id == "wall" or id == "aqueduct" or id == "road" or id == "road_paved":
				continue
			if Mats.has_model(m):
				jobs.append([id, Mats.mesh(m), 34.0, 30.0, 0.02])
		for t in 5:
			jobs.append(["house%d" % (t + 1), Mats.mesh("house%d_a" % (t + 1)), 34.0, 30.0, 0.02])
	elif _arg("set", "") == "units":
		for u in ["legionary", "swordsman", "archer", "cavalry", "ballista", "ship_transport", "ship_trireme", "ship_trader", "ship_cog", "ship_pirate"]:
			jobs.append([u, Mats.mesh(u), 28.0, 12.0 if not u.begins_with("ship") else 20.0, 0.02])
	elif _arg("set", "") == "busts":
		for u in ["man_peasant", "man_worker", "man_merchant", "man_citizen", "man_patrician", "woman_a", "woman_b", "woman_noble", "officer", "legionary", "swordsman"]:
			jobs.append([u, Mats.mesh(u), 24.0, 6.0, -1.0])
	for j in jobs:
		if only != "" and not j[0] in only.split(","):
			continue
		await _shoot(j[0], j[1], j[2], j[3], j[4], out)
	print("Symbole fertig: ", jobs.size())
	get_tree().quit()

func _load(p: String) -> Mesh:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(p, st)
	var n := doc.generate_scene(st)
	var mesh: Mesh = null
	for c in n.find_children("*", "MeshInstance3D", true, false):
		mesh = c.mesh
	for i in mesh.get_surface_count():
		var nm: String = mesh.surface_get_material(i).resource_name
		mesh.surface_set_material(i, Mats.foliage if nm.begins_with("fol") else Mats.building)
	n.free()
	return mesh

func _shoot(id: String, m: Mesh, yaw: float, pitch: float, pad: float, out: String) -> void:
	for c in holder.get_children():
		c.queue_free()
	var mi: GeometryInstance3D
	var unit := m.get_surface_count() > 0 and (m.surface_get_material(0) == Mats.unit or m.surface_get_material(0) == Mats.unit_slope)
	if unit:
		# Figuren brauchen INSTANCE_CUSTOM
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = m
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D())
		mm.set_instance_custom_data(0, Color(0, 0, 0, 0.3))
		mi = MultiMeshInstance3D.new()
		mi.multimesh = mm
		var mat: ShaderMaterial = Mats.unit.duplicate()
		mat.set_shader_parameter("on_ground", false)
		mi.material_override = mat
	else:
		mi = MeshInstance3D.new()
		mi.mesh = m
	mi.set_instance_shader_parameter("inst_team", Color(0.72, 0.10, 0.10))
	mi.set_instance_shader_parameter("inst_tint", Color(1.0, 0.96, 0.88))
	mi.set_instance_shader_parameter("inst_state", Vector4(1000, 0, 0.3, 0.45))
	holder.add_child(mi)
	var b := Basis.from_euler(Vector3(deg_to_rad(-pitch), deg_to_rad(yaw), 0))
	var bb := m.get_aabb()
	bb.position.y = maxf(bb.position.y, -0.05) if bb.position.y < -0.5 and not id.begins_with("ship") else bb.position.y
	if bb.position.y > m.get_aabb().position.y:
		bb.size.y = m.get_aabb().end.y - bb.position.y
	if pad < 0.0:
		var top := bb.end.y
		bb = AABB(Vector3(-0.30, top - 0.60, -0.15), Vector3(0.60, 0.60, 0.3))
	# echte Projektion der Eckpunkte statt nur des Quaders
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	if pad < 0.0:
		for i in 8:
			var q := b.inverse() * bb.get_endpoint(i)
			lo = lo.min(Vector2(q.x, q.y))
			hi = hi.max(Vector2(q.x, q.y))
	else:
		for s in m.get_surface_count():
			for p: Vector3 in m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				if p.y < bb.position.y:
					continue
				var q := b.inverse() * p
				lo = lo.min(Vector2(q.x, q.y))
				hi = hi.max(Vector2(q.x, q.y))
	var asp := float(vp.size.x) / vp.size.y
	var ext := hi - lo
	cam.size = maxf(ext.y, ext.x / asp) * (1.0 + maxf(pad, 0.0) * 2.0)
	cam.basis = b
	cam.position = b * Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, 0) + b.z * 200.0
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("%s/%s.png" % [out, id])
