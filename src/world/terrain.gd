class_name TerrainView
extends Node3D
## Zeichnet das Gelaende als Quadtree aus Gitterkacheln (CDLOD).
##
## Die Hoehen liegen in einer Textur (rot = Boden, gruen = Laufhoehe inkl. Bruecken);
## Kacheln werden je nach Kameraabstand gewaehlt und im Shader weich ueberblendet.

const N := MapData.SIZE

var map: MapData
var material: ShaderMaterial
var height_tex: ImageTexture
var depth_tex: ImageTexture
var ground_tex: ImageTexture
var overlay_tex: ImageTexture
var ground: Image            ## r = Nutzung, g = gerodet, b = Acker, a = Weg
var overlay: Image
var _himg: Image
var _dimg: Image
var _hbytes: PackedFloat32Array   ## verschachtelt: Boden, Laufhoehe
var _height_dirty := false
var _ground_dirty := false
var _overlay_dirty := false
var _upload_wait := 0.0

var _quads := 32
var _base := 320.0
var _mesh_full: Mesh
var _mesh_quarter: Mesh
var _levels := 5
var _inst := {}
var _pool: Array[RID] = []
var _last_cam := Vector3(1e9, 0, 0)
var _mm: Array = []          ## je Ebene [Breite, PackedFloat32Array(min,max)]

func setup(m: MapData) -> void:
	map = m
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/terrain.gdshader")
	material.set_shader_parameter("tex_nmap", load("res://assets/maps/%s/normal.png" % m.id))
	material.set_shader_parameter("tex_cover", load("res://assets/maps/%s/cover.png" % m.id))
	material.set_shader_parameter("tex_noise", Mats.noise)
	apply_texture_quality()
	# Hoehentextur
	_hbytes = PackedFloat32Array()
	_hbytes.resize(N * N * 2)
	var src := m.h
	var j := 0
	for i in N * N:
		var v := src[i]
		_hbytes[j] = v
		_hbytes[j + 1] = v
		j += 2
	_himg = Image.create_from_data(N, N, false, Image.FORMAT_RGF, _hbytes.to_byte_array())
	height_tex = ImageTexture.create_from_image(_himg)
	RenderingServer.global_shader_parameter_set("pax_height", height_tex.get_rid())
	_dimg = Image.create_from_data(N, N, false, Image.FORMAT_RF, m.h.to_byte_array())
	_dimg.convert(Image.FORMAT_RH)
	depth_tex = ImageTexture.create_from_image(_dimg)
	ground = Image.create(N, N, false, Image.FORMAT_RGBA8)
	ground_tex = ImageTexture.create_from_image(ground)
	material.set_shader_parameter("tex_ground", ground_tex)
	overlay = Image.create(N / 2, N / 2, false, Image.FORMAT_RGBA8)
	overlay_tex = ImageTexture.create_from_image(overlay)
	material.set_shader_parameter("tex_overlay", overlay_tex)
	_build_pyramid()
	set_detail(1)

func apply_texture_quality() -> void:
	if material:
		material.set_shader_parameter("tex_albedo", Mats.tex("terrain_albedo"))
		material.set_shader_parameter("tex_normal", Mats.tex("terrain_normal"))
		material.set_shader_parameter("tex_paving", Mats.tex("building_albedo"))
		material.set_shader_parameter("tex_paving_n", Mats.tex("building_normal"))

## 0 = niedrig, 1 = mittel, 2 = hoch, 3 = ultra
func set_detail(level: int) -> void:
	_quads = 16 if level == 0 else 32
	_base = [170.0, 310.0, 400.0, 560.0][clampi(level, 0, 3)]
	_levels = 6 if _quads == 16 else 5
	material.set_shader_parameter("lod_base", _base)
	material.set_shader_parameter("detail", level > 0)
	_mesh_full = _grid(_quads)
	_mesh_quarter = _grid(_quads / 2)
	for k in _inst:
		RenderingServer.free_rid(_inst[k])
	_inst.clear()
	for r in _pool:
		RenderingServer.free_rid(r)
	_pool.clear()
	_last_cam = Vector3(1e9, 0, 0)

func _grid(q: int) -> Mesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for z in q + 1:
		for x in q + 1:
			v.append(Vector3(x, 0, z))
	for z in q:
		for x in q:
			var a := z * (q + 1) + x
			var b := a + 1
			var c := a + q + 1
			var d := c + 1
			if (x + z) & 1:
				idx.append_array([a, b, c, b, d, c])
			else:
				idx.append_array([a, b, d, a, d, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, material)
	return m

func _build_pyramid() -> void:
	# feinste Ebene: 16er-Bloecke (aus 32er-Werten der Karte abgeleitet)
	_mm.clear()
	var w := N / MapData.BLOCK
	var fine := PackedFloat32Array()
	fine.resize(w * 2 * w * 2 * 2)
	for z in w * 2:
		for x in w * 2:
			var s := ((z / 2) * w + x / 2) * 2
			var d := (z * w * 2 + x) * 2
			fine[d] = map.minmax[s]
			fine[d + 1] = map.minmax[s + 1]
	_mm.append([w * 2, fine])
	var cur := map.minmax
	_mm.append([w, cur])
	while w > 1:
		var hw := w / 2
		var up := PackedFloat32Array()
		up.resize(hw * hw * 2)
		for z in hw:
			for x in hw:
				var lo := INF
				var hi := -INF
				for k in 4:
					var i := ((z * 2 + (k >> 1)) * w + x * 2 + (k & 1)) * 2
					lo = minf(lo, cur[i])
					hi = maxf(hi, cur[i + 1])
				up[(z * hw + x) * 2] = lo
				up[(z * hw + x) * 2 + 1] = hi
		_mm.append([hw, up])
		cur = up
		w = hw

func _node_mm(lvl: int, x: int, z: int) -> Vector2:
	# Ebene 0 = _quads Zellen breit
	var p: Array = _mm[lvl + (0 if _quads == 16 else 1)]
	var i: int = (z * p[0] + x) * 2
	return Vector2(p[1][i], p[1][i + 1])

func _intersects(lvl: int, x: int, z: int, mm: Vector2, cam: Vector3, r: float) -> bool:
	var s := float(_quads << lvl) * MapData.CELL
	var dx := maxf(maxf(x * s - cam.x, 0.0), cam.x - (x + 1) * s)
	var dz := maxf(maxf(z * s - cam.z, 0.0), cam.z - (z + 1) * s)
	var dy := maxf(maxf(mm.x - cam.y, 0.0), cam.y - mm.y)
	return dx * dx + dy * dy + dz * dz <= r * r

func _select(lvl: int, x: int, z: int, cam: Vector3, out: Dictionary) -> bool:
	var mm := _node_mm(lvl, x, z)
	if lvl < _levels and not _intersects(lvl, x, z, mm, cam, _base * float(1 << lvl)):
		return false
	if mm.y < -15.0:
		return true
	if lvl == 0 or not _intersects(lvl, x, z, mm, cam, _base * float(1 << (lvl - 1))):
		out[Vector4i(lvl, x, z, -1)] = mm
		return true
	for q in 4:
		var cx := x * 2 + (q & 1)
		var cz := z * 2 + (q >> 1)
		if not _select(lvl - 1, cx, cz, cam, out):
			var cm := _node_mm(lvl - 1, cx, cz)
			if cm.y >= -15.0:
				out[Vector4i(lvl, x, z, q)] = cm
	return true

func update_view(cam: Vector3) -> void:
	if cam.distance_squared_to(_last_cam) < 9.0:
		return
	_last_cam = cam
	var want := {}
	_select(_levels, 0, 0, cam, want)
	var scenario := get_world_3d().scenario
	for k in _inst.keys():
		if not want.has(k):
			RenderingServer.instance_set_visible(_inst[k], false)
			_pool.append(_inst[k])
			_inst.erase(k)
	for k: Vector4i in want:
		if _inst.has(k):
			continue
		var r: RID
		if _pool.is_empty():
			r = RenderingServer.instance_create()
			RenderingServer.instance_set_scenario(r, scenario)
		else:
			r = _pool.pop_back()
			RenderingServer.instance_set_visible(r, true)
		var full := k.w < 0
		RenderingServer.instance_set_base(r, (_mesh_full if full else _mesh_quarter).get_rid())
		var sc := float(1 << k.x) * MapData.CELL
		var o := Vector3(k.y, 0, k.z) * float(_quads) * sc
		var ext := float(_quads)
		if not full:
			o += Vector3(k.w & 1, 0, k.w >> 1) * float(_quads / 2) * sc
			ext *= 0.5
		RenderingServer.instance_set_transform(r, Transform3D(Basis.from_scale(Vector3(sc, 1, sc)), o))
		var mm: Vector2 = want[k]
		RenderingServer.instance_set_custom_aabb(r, AABB(Vector3(-1, mm.x - 4.0, -1), Vector3(ext + 2, mm.y - mm.x + 12.0, ext + 2)))
		RenderingServer.instance_geometry_set_cast_shadows_setting(r, RenderingServer.SHADOW_CASTING_SETTING_ON if k.x <= 2 else RenderingServer.SHADOW_CASTING_SETTING_OFF)
		_inst[k] = r

## Eckhoehe geaendert (Kartendaten sind bereits aktualisiert).
func corner_changed(i: int) -> void:
	_hbytes[i * 2] = map.h[i]
	_hbytes[i * 2 + 1] = map.h[i]
	_dimg.set_pixel(i % N, i / N, Color(map.h[i], 0, 0))
	_height_dirty = true

## Laufhoehe einer Ecke (Bruecken).
func set_walk(i: int, v: float) -> void:
	_hbytes[i * 2 + 1] = v
	_height_dirty = true

func paint(x: int, z: int, c: Color) -> void:
	ground.set_pixel(x, z, c)
	_ground_dirty = true

## Auswahlrahmen um eine Zellflaeche; ohne Angabe ausgeschaltet.
func select_rect(r := Rect2i()) -> void:
	var c := Vector2(r.position) * 4.0 + Vector2(r.size) * 2.0
	material.set_shader_parameter("sel_rect", Vector4(c.x, c.y, r.size.x * 2.0, r.size.y * 2.0))

## Wirkkreis in Metern (radius 0 = aus).
func show_ring(p := Vector2.ZERO, radius := 0.0, c := Color(1.0, 0.82, 0.42)) -> void:
	material.set_shader_parameter("ring", Vector4(p.x, p.y, radius, 1.0 if radius > 0.0 else 0.0))
	material.set_shader_parameter("ring_color", c)

func clear_overlay() -> void:
	overlay.fill(Color(0, 0, 0, 0))
	_overlay_dirty = true

func mark_overlay() -> void:
	_overlay_dirty = true

func flush(dt: float, force := false) -> void:
	_upload_wait -= dt
	if not force and _upload_wait > 0.0:
		return
	if _height_dirty:
		_himg = Image.create_from_data(N, N, false, Image.FORMAT_RGF, _hbytes.to_byte_array())
		height_tex.update(_himg)
		depth_tex.update(_dimg)
		_height_dirty = false
		_upload_wait = 0.12
	if _ground_dirty:
		ground_tex.update(ground)
		_ground_dirty = false
		_upload_wait = 0.12
	if _overlay_dirty:
		overlay_tex.update(overlay)
		_overlay_dirty = false

func node_count() -> int:
	return _inst.size()

func _exit_tree() -> void:
	for k in _inst:
		RenderingServer.free_rid(_inst[k])
	for r in _pool:
		RenderingServer.free_rid(r)
	_inst.clear()
	_pool.clear()
