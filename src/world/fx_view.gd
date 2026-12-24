class_name FxView
extends Node3D
## Rauch, Feuer, Staub, Pfeile. Dauerquellen werden nach Naehe zur Kamera ausgewaehlt.

enum { SMOKE, BLAZE, FLAME, DUST, SPARK, SPRAY, CONFETTI, STEAM, HALO }
const LIFE := [5.5, 6.0, 1.0, 1.6, 1.8, 1.0, 3.2, 3.5, 1.2]

var capacity := 900
var range_ := 700.0
var _src := {}                  ## Schluessel -> [Position, Art, Groesse, Anzahl]
var _loop: MultiMesh
var _shot: MultiMesh
var _arrows: MultiMesh
var _si := 0
var _ai := 0
var _dirty := true
var _last := Vector3(1e9, 0, 0)
var _wait := 0.0
var _time := 0.0
var _shot_t := PackedFloat32Array()     ## Startzeiten, um Abgelaufenes zu verstecken
var _arrow_t := PackedFloat32Array()
var _sweep := 0.0

func _ready() -> void:
	var q := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/puff.gdshader")
	mat.set_shader_parameter("tex_p", load("res://assets/textures/particles.png"))
	mat.render_priority = 3
	q.material = mat
	_loop = _mm(q, capacity)
	_shot = _mm(q, 420)
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, 1.1)
	var am := ShaderMaterial.new()
	am.shader = load("res://shaders/arrow.gdshader")
	box.material = am
	_arrows = _mm(box, 360)
	_shot_t.resize(420)
	_arrow_t.resize(360)

func _mm(mesh: Mesh, n: int) -> MultiMesh:
	var mm := Inst.crowd(mesh, n)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-9999, -999, -9999), Vector3(20000, 3000, 20000))
	mi.layers = 2
	add_child(mi)
	return mm

## Startzeiten laufen bei OpenGL alle 256 s um: Abgelaufenes vorher verstecken, sonst spielt es noch einmal.
static func hide_old(mm: MultiMesh, born: PackedFloat32Array, now: float, age: float) -> void:
	for i in born.size():
		if born[i] > 0.0 and now - born[i] > age:
			born[i] = 0.0
			mm.set_instance_transform(i, Inst.HIDDEN)

func set_capacity(n: int) -> void:
	capacity = n
	_loop.instance_count = 0
	_loop.instance_count = n
	if Inst.gl:
		for i in n:
			_loop.set_instance_color(i, Color.WHITE)
	_dirty = true

func emitter(key: Variant, kind: int, p: Vector3, size: float, count: int) -> void:
	_src[key] = [p, kind, size, count]
	_dirty = true

func stop(key: Variant) -> void:
	if _src.erase(key):
		_dirty = true

func has(key: Variant) -> bool:
	return _src.has(key)

func burst(kind: int, p: Vector3, size: float, count: int, spread := 0.0) -> void:
	for i in count:
		var o := p + Vector3(randf_range(-spread, spread), 0, randf_range(-spread, spread))
		_shot.set_instance_transform(_si, Transform3D(Basis(), o))
		_shot.set_instance_custom_data(_si, Color(Inst.stamp(_time + randf() * 0.12), -LIFE[kind] * randf_range(0.8, 1.2), size * randf_range(0.75, 1.25), kind + randf() * 0.98))
		_shot_t[_si] = _time
		_si = (_si + 1) % _shot.instance_count

## Pfeilhagel von a nach b (Welthoehen); sim = Spielzeit.
func volley(a: Vector3, b: Vector3, count: int, sim: float, heavy := false) -> float:
	var d := a.distance_to(b)
	var t := d / (46.0 if heavy else 34.0)
	for i in count:
		var s := 0.6 if heavy else 7.0
		var o := a + Vector3(randf_range(-s, s), 0, randf_range(-s, s)) * (1.0 if count > 1 else 0.0)
		var e := b + Vector3(randf_range(-s, s), 0, randf_range(-s, s)) * 0.7
		_arrows.set_instance_transform(_ai, Transform3D(Basis(e - o, Vector3.UP, Vector3.BACK), o))
		_arrows.set_instance_custom_data(_ai, Color(Inst.stamp(sim + randf() * 0.35), t, d * (0.05 if heavy else 0.17) + 0.5, 2.4 if heavy else 1.0))
		_arrow_t[_ai] = _time
		_ai = (_ai + 1) % _arrows.instance_count
	return t

func update(cam: Vector3, dt: float, time: float) -> void:
	_time = time
	_wait -= dt
	if Inst.gl and time > _sweep:
		_sweep = time + 20.0
		hide_old(_shot, _shot_t, time, 40.0)
		hide_old(_arrows, _arrow_t, time, 100.0)
	if not (_dirty or cam.distance_squared_to(_last) > 3600.0) or _wait > 0.0:
		return
	_wait = 0.25
	_dirty = false
	_last = cam
	var list := []
	for k in _src:
		var e: Array = _src[k]
		var d := cam.distance_to(e[0])
		if d < range_ * (2.0 if e[1] == BLAZE else 1.0):
			list.append([d, k])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var i := 0
	for l in list:
		var e: Array = _src[l[1]]
		var c: int = e[3]
		if i + c > capacity:
			break
		var seed_ := float(hash(l[1]) & 1023) / 1023.0
		var life: float = LIFE[e[1]]
		for k in c:
			_loop.set_instance_transform(i, Transform3D(Basis(), e[0]))
			_loop.set_instance_custom_data(i, Color(fposmod(seed_ + float(k) / c, 1.0), life, e[2], e[1] + fposmod(seed_ * 7.3 + k * 0.618, 0.98)))
			i += 1
	_loop.visible_instance_count = i
