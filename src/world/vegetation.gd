class_name VegetationView
extends Node3D
## Waelder: je Kachel (32x32 Zellen) Fernkarten, nahe der Kamera echte Netze.
## Der Bewuchs ist aus der Karte berechnet, nicht gespeichert; gerodete Zellen bleiben frei.

const C := 32
const N := MapData.SIZE
const KINDS := ["tree_pine", "tree_pine2", "tree_cypress", "tree_olive", "tree_oak", "tree_oak2", "tree_laurel", "tree_fig",
	"tree_palm", "bush_a", "bush_b", "rock_a", "rock_b", "rock_c", "reed", "grass_a"]

var map: MapData
var is_free: Callable            ## func(index:int) -> bool, liefert false fuer bebaute/gerodete Zellen
var near_dist := 230.0
var far_dist := 5000.0
var density := 1.0
var shadows_far := true
var far_material: ShaderMaterial
var _chunks := {}                ## Vector2i -> Dictionary
var _queue: Array[Vector2i] = []
var _keys: Array = []
var _keys_old := true
var _phase := 0
var _grass: MultiMeshInstance3D
var _grass_mat: ShaderMaterial
var _quad: ArrayMesh
var _open := {}                  ## Lichtungen um Rohstoffvorkommen

func setup(m: MapData, free_test: Callable, ground: Texture2D) -> void:
	map = m
	is_free = free_test
	for d: Dictionary in map.deposits:
		for z in range(-3, 4):
			for x in range(-3, 4):
				if x * x + z * z <= 10:
					_open[(int(d.cell[1]) + z) * N + int(d.cell[0]) + x] = true
	far_material = ShaderMaterial.new()
	far_material.shader = load("res://shaders/tree_far.gdshader")
	far_material.set_shader_parameter("tex_imp", load("res://assets/textures/impostors.webp"))
	far_material.set_shader_parameter("tex_noise", Mats.noise)
	var info: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/nature/impostors.json"))
	var dims := PackedVector2Array()
	for e in info:
		dims.append(Vector2(e.size, e.mid))
	far_material.set_shader_parameter("dims", dims)
	_quad = ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-.5, -.5, 0), Vector3(.5, -.5, 0), Vector3(.5, .5, 0), Vector3(-.5, .5, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_quad.surface_set_material(0, far_material)
	_setup_grass(ground)

func _setup_grass(ground: Texture2D) -> void:
	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = load("res://shaders/grass.gdshader")
	_grass_mat.set_shader_parameter("tex_leaf", Mats.tex("foliage"))
	_grass_mat.set_shader_parameter("tex_cover", load("res://assets/maps/%s/cover.png" % map.id))
	_grass_mat.set_shader_parameter("tex_ground", ground)
	_grass = MultiMeshInstance3D.new()
	_grass.material_override = _grass_mat
	_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grass.custom_aabb = AABB(Vector3(-9999, -100, -9999), Vector3(20000, 600, 20000))
	_grass.visible = false
	add_child(_grass)
	set_grass(3200, 46.0)

func set_grass(count: int, rng: float) -> void:
	if count <= 0:
		_grass.multimesh = null
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Mats.mesh("grass_a")
	mm.instance_count = count
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in count:
		var s := r.randf_range(0.65, 1.25)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s),
			Vector3(r.randf() * rng * 2.0, 0, r.randf() * rng * 2.0)))
	_grass.multimesh = mm
	_grass_mat.set_shader_parameter("range", rng)

func _generate(c: Vector2i) -> Array:
	# Liste [x, y, z, Massstab, Art, Zufall]
	var out := []
	var veg := map.veg
	var h := map.h
	for zz in C:
		var i := (c.y * C + zz) * N + c.x * C - 1
		var z := c.y * C + zz
		if z >= N - 1:
			break
		for x in range(c.x * C, mini(c.x * C + C, N - 1)):
			i += 1
			var kind := veg[i]
			if kind == 0 or _open.has(i) or not is_free.call(i):
				continue
			kind -= 1
			var r := (i * 374761393 + 668265263) & 0x7fffffff
			r = ((r ^ (r >> 13)) * 1274126177) & 0x7fffffff
			r = r ^ (r >> 16)
			if density < 1.0 and (r & 255) > density * 255.0:
				continue
			var jx := ((r >> 5) & 255) / 255.0
			var jz := ((r >> 19) & 255) / 255.0
			var a := h[i] + (h[i + 1] - h[i]) * jx
			var b := h[i + N] + (h[i + N + 1] - h[i + N]) * jx
			var y := a + (b - a) * jz
			if y < 0.4:
				continue
			# Gipfel und Grate bleiben kahl; das vereinfachte Ferngelaende laege sonst unter den Baeumen
			if y > 40.0 and x > 8 and z > 8 and x < N - 9 and z < N - 9 and y - (h[i - 8] + h[i + 8] + h[i - 8 * N] + h[i + 8 * N]) * 0.25 > 4.0:
				continue
			var s := 0.76 + ((r >> 14) & 63) / 63.0 * (1.3 if kind >= 11 and kind <= 13 else 0.55)
			out.append([(x + jx) * 4.0, y - 0.08, (z + jz) * 4.0, s, kind, ((r >> 7) & 1023) / 1023.0])
	return out

func build_all() -> void:
	var w := N / C
	for z in w:
		for x in w:
			var i := (z * w + x) * 2
			if map.minmax[i + 1] > 0.6:
				_build(Vector2i(x, z))

func _build(c: Vector2i) -> void:
	if _chunks.has(c):
		_free_chunk(c)
	var list := _generate(c)
	if list.is_empty():
		return
	var buf := PackedFloat32Array()
	buf.resize(list.size() * 16)
	var lo := INF
	var hi := -INF
	var j := 0
	for e: Array in list:
		var s: float = e[3]
		buf[j] = s
		buf[j + 3] = e[0]
		buf[j + 5] = s
		buf[j + 7] = e[1]
		buf[j + 10] = s
		buf[j + 11] = e[2]
		buf[j + 12] = e[4]
		buf[j + 13] = e[5]
		j += 16
		lo = minf(lo, e[1])
		hi = maxf(hi, e[1])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _quad
	mm.instance_count = list.size()
	mm.buffer = buf
	mm.custom_aabb = AABB(Vector3(c.x * C * 4.0 - 8, lo - 4, c.y * C * 4.0 - 8), Vector3(C * 4.0 + 16, hi - lo + 22, C * 4.0 + 16))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows_far else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = far_dist
	add_child(mi)
	_keys_old = true
	_chunks[c] = {"far": mi, "list": list, "near": [], "mid": mm.custom_aabb.get_center()}

func _free_chunk(c: Vector2i) -> void:
	var ch: Dictionary = _chunks[c]
	ch.far.queue_free()
	for n in ch.near:
		n.queue_free()
	_chunks.erase(c)

## Zellen haben sich geaendert (Bau, Rodung): betroffene Kacheln neu aufbauen.
func invalidate(rect: Rect2i) -> void:
	for z in range(rect.position.y / C, (rect.end.y - 1) / C + 1):
		for x in range(rect.position.x / C, (rect.end.x - 1) / C + 1):
			var c := Vector2i(x, z)
			if not _queue.has(c):
				_queue.append(c)

func _make_near(ch: Dictionary) -> void:
	var groups := {}
	for e: Array in ch.list:
		if not groups.has(e[4]):
			groups[e[4]] = []
		groups[e[4]].append(e)
	for k in groups:
		var g: Array = groups[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Mats.mesh(KINDS[k])
		mm.instance_count = g.size()
		for i in g.size():
			var e: Array = g[i]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, e[5] * TAU).scaled(Vector3.ONE * e[3]), Vector3(e[0], e[1], e[2])))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		add_child(mi)
		ch.near.append(mi)

func update_view(cam: Vector3, focus: Vector3, height_above: float) -> void:
	for k in mini(2, _queue.size()):
		_build(_queue.pop_front())
	var made := 0
	if _keys.size() != _chunks.size() or _keys_old:
		_keys = _chunks.keys()
		_keys_old = false
	# jede Kachel etwa alle sechs Bilder pruefen
	for i in range(_phase, _keys.size(), 6):
		var c: Vector2i = _keys[i]
		if not _chunks.has(c):
			_keys_old = true
			continue
		var ch: Dictionary = _chunks[c]
		var d: float = (ch.mid as Vector3).distance_to(cam)
		var is_near: bool = not ch.near.is_empty()
		if d < near_dist and not is_near and made < 2:
			_make_near(ch)
			ch.far.visible = false
			made += 1
		elif d > near_dist + 40.0 and is_near:
			for n in ch.near:
				n.queue_free()
			ch.near = []
			ch.far.visible = true
	_phase = (_phase + 1) % 6
	_grass.visible = height_above < 95.0 and _grass.multimesh != null
	if _grass.visible:
		_grass_mat.set_shader_parameter("center", focus)

func tree_count() -> int:
	var n := 0
	for c in _chunks:
		n += _chunks[c].list.size()
	return n
