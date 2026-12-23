class_name WaterView
extends Node3D
## Meeresflaeche, Fluesse und (optional) gespiegelte Zweitkamera.

var material: ShaderMaterial
var river_material: ShaderMaterial
var _sea: MeshInstance3D
var _mirror: SubViewport
var _mcam: Camera3D
var _menv: Environment

func setup(map: MapData, depth: Texture2D) -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/water.gdshader")
	material.set_shader_parameter("tex_water", Mats.water_tex)
	material.set_shader_parameter("tex_noise", Mats.noise)
	material.set_shader_parameter("tex_depth", depth)
	river_material = material.duplicate()
	river_material.set_shader_parameter("river", true)
	river_material.render_priority = 1
	_sea = MeshInstance3D.new()
	_sea.mesh = _sea_mesh()
	_sea.material_override = material
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea.layers = 2
	_sea.custom_aabb = AABB(Vector3(-20000, -1, -20000), Vector3(40000, 2, 40000))
	add_child(_sea)
	for r in map.rivers:
		var m := _river_mesh(r.pts)
		if m:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.material_override = river_material
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.layers = 2
			add_child(mi)

func _sea_mesh() -> Mesh:
	# grosses Gitter: fein in der Mitte, weit nach aussen gezogen
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := [-16000.0, -6000.0, -2200.0, 0.0, 2048.0, 4096.0, 6300.0, 10000.0, 20000.0]
	for a in ring.size() - 1:
		for b in ring.size() - 1:
			var x0: float = ring[a]
			var x1: float = ring[a + 1]
			var z0: float = ring[b]
			var z1: float = ring[b + 1]
			for p in [[x0, z0], [x1, z0], [x1, z1], [x0, z0], [x1, z1], [x0, z1]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(p[0], p[1]))
				st.add_vertex(Vector3(p[0], 0, p[1]))
	st.generate_tangents()
	return st.commit()

func _river_mesh(pts: Array) -> Mesh:
	if pts.size() < 3:
		return null
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var along := 0.0
	var k := pts.size()
	for i in k:
		var p := Vector3(pts[i][0], pts[i][1], pts[i][2])
		var a: Array = pts[maxi(i - 1, 0)]
		var b: Array = pts[mini(i + 1, k - 1)]
		var d := Vector3(b[0] - a[0], 0, b[2] - a[2]).normalized()
		var side := Vector3(-d.z, 0, d.x) * float(pts[i][3]) * 0.78
		if i > 0:
			along += p.distance_to(Vector3(pts[i - 1][0], pts[i - 1][1], pts[i - 1][2]))
		var y := maxf(p.y, 0.02) + 0.02
		for s in 3:
			var o := p + side * (s - 1.0)
			v.append(Vector3(o.x, y, o.z))
			n.append(Vector3.UP)
			uv.append(Vector2(s * 0.5, -along))
		if i > 0:
			var q := (i - 1) * 3
			for s in 2:
				idx.append_array([q + s, q + s + 1, q + s + 4, q + s, q + s + 4, q + s + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	# beide Umlaufrichtungen abdecken
	var rev := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		rev.append_array([idx[t], idx[t + 2], idx[t + 1]])
	idx.append_array(rev)
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func set_mirror(on: bool, sky: Sky, scale_ := 0.5) -> void:
	if on == (_mirror != null):
		return
	if not on:
		_mirror.queue_free()
		_mirror = null
		material.set_shader_parameter("mirror_on", 0.0)
		return
	_mirror = SubViewport.new()
	_mirror.use_hdr_2d = true
	_mirror.positional_shadow_atlas_size = 0
	_mirror.mesh_lod_threshold = 6.0
	_mirror.msaa_3d = Viewport.MSAA_DISABLED
	_mirror.set_meta("scale", scale_)
	add_child(_mirror)
	_mcam = Camera3D.new()
	_mcam.cull_mask = 1
	_menv = Environment.new()
	_menv.background_mode = Environment.BG_SKY
	_menv.sky = sky
	_menv.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_mcam.environment = _menv
	_mirror.add_child(_mcam)
	_mcam.current = true
	material.set_shader_parameter("tex_mirror", _mirror.get_texture())
	material.set_shader_parameter("mirror_on", 1.0)

func update_view(cam: Camera3D, env: Environment) -> void:
	if _mirror == null:
		return
	var sz := Vector2(cam.get_viewport().get_visible_rect().size)
	var real := Vector2(cam.get_viewport().size) if cam.get_viewport() is Window else sz
	var want := Vector2i(real * float(_mirror.get_meta("scale")))
	want = want.max(Vector2i(64, 64))
	if _mirror.size != want:
		_mirror.size = want
	var t := cam.global_transform
	var o := t.origin
	var b := t.basis
	var f := func(q: Vector3) -> Vector3: return Vector3(q.x, -q.y, q.z)
	_mcam.global_transform = Transform3D(Basis(f.call(b.x), -f.call(b.y), f.call(b.z)), Vector3(o.x, -o.y, o.z))
	_mcam.fov = cam.fov
	_mcam.near = cam.near
	_mcam.far = cam.far
	if env:
		_menv.fog_enabled = env.fog_enabled
		_menv.fog_light_color = env.fog_light_color
		_menv.fog_density = env.fog_density
		_menv.ambient_light_source = env.ambient_light_source
		_menv.ambient_light_color = env.ambient_light_color
		_menv.ambient_light_energy = env.ambient_light_energy

func set_sun(dir: Vector3, haze: float, storm: float) -> void:
	for m in [material, river_material]:
		m.set_shader_parameter("sun_dir", dir)
		m.set_shader_parameter("haze", haze)
		m.set_shader_parameter("storm", storm)
