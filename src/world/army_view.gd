class_name ArmyView
extends Node3D
## Trupps als Formationen, Kriegsschiffe, Gefallene, Auswahlringe.

class Troop:
	extends RefCounted
	var s: Squad
	var node: Node3D
	var mm: MultiMesh
	var mi: MultiMeshInstance3D
	var ship: ShipView.Ship
	var ring: MeshInstance3D
	var pos := Vector2.ZERO
	var ang := 0.0
	var men := 0
	var mode := -1
	var sea := false
	var speed := 0.0
	var off := PackedVector2Array()

var w: GameWorld
var fx: FxView
var troops := {}                ## Trupp-Id -> Troop
var selected := {}              ## Trupp-Id -> true
var _dead := {}                 ## Modell -> [MultiMesh, Zeiger]
var _sinking: Array = []
var _ring: Mesh
var _t := 0.0
var _sim := 0.0
var _lo := false

func setup(world: GameWorld, effects: FxView) -> void:
	w = world
	fx = effects
	_ring = ring_mesh()
	for s in w.mil.list:
		_add(s)
	w.squad_added.connect(_add)
	w.squad_removed.connect(_remove)

static func ring_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	for z in n:
		for x in n:
			for p in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var u := Vector2(float(x + p[0]) / n, float(z + p[1]) / n)
				st.set_uv(u)
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(u.x * 2.0 - 1.0, 0, u.y * 2.0 - 1.0))
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/marker.gdshader")
	m.render_priority = 4
	st.set_material(m)
	return st.commit()

func _add(s: Squad) -> void:
	var t := Troop.new()
	t.s = s
	t.pos = s.pos()
	t.ang = atan2(s.hx, s.hz)
	t.node = Node3D.new()
	add_child(t.node)
	troops[s.id] = t
	_form(t)

func _form(t: Troop) -> void:
	for c in t.node.get_children():
		c.queue_free()
	t.mm = null
	t.mi = null
	if t.ship:
		t.ship.node.queue_free()
		t.ship = null
	t.sea = t.s.on_water()
	t.mode = -1
	t.men = 0
	var col := w.factions[t.s.fid].color
	if t.sea:
		t.ship = ShipView.build(t.s.def.model if t.s.def.ship else "ship_transport", col, self)
		return
	var model: String = t.s.def.model
	t.mm = MultiMesh.new()
	t.mm.transform_format = MultiMesh.TRANSFORM_3D
	t.mm.use_custom_data = true
	t.mm.mesh = Mats.mesh(model + "_lo") if _lo and Mats.has_model(model + "_lo") else Mats.mesh(model)
	t.mm.instance_count = t.s.def.men + (1 if model == "legionary" else 0)
	t.mi = MultiMeshInstance3D.new()
	t.mi.multimesh = t.mm
	t.mi.custom_aabb = AABB(Vector3(-24, -60, -24), Vector3(48, 220, 48))
	t.mi.set_instance_shader_parameter("inst_team", col)
	t.node.add_child(t.mi)
	var cols: int = t.s.def.cols
	var gap: float = t.s.def.gap
	var men: int = t.s.def.men
	var rows := ceili(float(men) / cols)
	t.off.resize(t.mm.instance_count)
	for i in t.mm.instance_count:
		var r := i / cols
		var c := i % cols
		var rnd := float((i * 7919 + t.s.id * 104729) & 1023) / 1023.0
		var o := Vector2((c - (cols - 1) * 0.5) * gap + (rnd - 0.5) * 0.3, ((rows - 1) * 0.5 - r) * gap + (fposmod(rnd * 7.3, 1.0) - 0.5) * 0.3)
		t.off[i] = o
		t.mm.set_instance_transform(i, Transform3D(Basis(), Vector3(o.x, 0, o.y)))

func _remove(s: Squad) -> void:
	var t: Troop = troops.get(s.id)
	if t == null:
		return
	troops.erase(s.id)
	selected.erase(s.id)
	fx.stop("s%d" % s.id)
	if t.ship:
		if s.hp <= 0.0:
			_sinking.append([t.ship, 0.0])
		else:
			t.ship.node.queue_free()
	elif s.hp <= 0.0:
		for i in t.men:
			_corpse(t, i)
	t.node.queue_free()

func _corpse(t: Troop, i: int) -> void:
	var model: String = t.s.def.model
	if not _dead.has(model):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = Mats.mesh(model + "_lo") if Mats.has_model(model + "_lo") else Mats.mesh(model)
		mm.instance_count = 96
		for k in 96:
			mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(8, -50, 8)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(0, -60, 0), Vector3(MapData.EXTENT, 500, MapData.EXTENT))
		add_child(mi)
		_dead[model] = [mm, 0]
	var d: Array = _dead[model]
	var b := Basis(Vector3.UP, t.ang + ((i * 37) % 60 - 30) * 0.02)
	var o := Basis(Vector3.UP, t.ang) * Vector3(t.off[i].x, 0, t.off[i].y)
	d[0].set_instance_transform(d[1], Transform3D(b, Vector3(t.pos.x + o.x, 0, t.pos.y + o.z)))
	d[0].set_instance_custom_data(d[1], Color(_sim + (i % 5) * 0.12, 0, 0, 6.0 + ((i * 13) % 97) / 100.0))
	d[1] = (d[1] + 1) % 96

func set_lod(lo: bool) -> void:
	if lo == _lo:
		return
	_lo = lo
	for id in troops:
		var t: Troop = troops[id]
		if t.mm:
			var m: String = t.s.def.model
			t.mm.mesh = Mats.mesh(m + "_lo") if lo and Mats.has_model(m + "_lo") else Mats.mesh(m)

func update(dt: float, sim: float, h: float) -> void:
	_t += dt
	_sim = sim
	set_lod(h > 60.0)
	for id in troops:
		var t: Troop = troops[id]
		var s := t.s
		if s.on_water() != t.sea:
			_form(t)
		var target := s.pos()
		var before := t.pos
		if t.pos.distance_squared_to(target) > 1600.0:
			t.pos = target
			before = target
		t.pos = t.pos.lerp(target, 1.0 - exp(-dt * 7.0))
		var v := (t.pos.distance_to(before)) / maxf(dt, 0.001)
		t.speed = lerpf(t.speed, v, 1.0 - exp(-dt * 6.0))
		if t.ship:
			ShipView.place(t.ship, t.pos, t.pos + Vector2(s.hx, s.hz) * 10.0, t.speed, _t, dt)
			t.ang = t.ship.ang
			var hurt := s.hp / s.hp_max < 0.5
			var key := "s%d" % id
			if hurt:
				fx.emitter(key, FxView.BLAZE, Vector3(t.pos.x, 3.0, t.pos.y), 1.6, 9)
			elif fx.has(key):
				fx.stop(key)
		else:
			t.ang = lerp_angle(t.ang, atan2(s.hx, s.hz), 1.0 - exp(-dt * 5.0))
			t.node.position = Vector3(t.pos.x, 0, t.pos.y)
			t.node.rotation.y = t.ang
			var men := s.men() + (1 if s.def.model == "legionary" and s.men() > 0 else 0)
			men = mini(men, t.mm.instance_count)
			if men < t.men:
				for i in range(men, t.men):
					_corpse(t, i)
			var mode := 0
			if s.state == Squad.MOVE and s.wait <= 0.0:
				mode = 1
			elif s.state == Squad.FIGHT:
				mode = 1 if t.speed > 0.6 and not s.def.ranged else (3 if s.def.ranged else 2)
			if mode != t.mode or men != t.men:
				t.mode = mode
				t.men = men
				t.mm.visible_instance_count = men
				var anim: float = [0.0, 0.0, 3.0, 4.0][mode]
				if s.def.model == "ballista":
					anim = 0.0
				for i in men:
					var rnd := float((i * 7919 + id * 104729) & 1023) / 1023.0 * 0.98
					t.mm.set_instance_custom_data(i, Color(0, s.def.speed * 0.62 if mode == 1 else 0.0, 0, anim + rnd))
		# Auswahlring
		if selected.has(id):
			if t.ring == null:
				t.ring = MeshInstance3D.new()
				t.ring.mesh = _ring
				t.ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				t.ring.extra_cull_margin = 60.0
				t.ring.layers = 2
				add_child(t.ring)
				var r := 13.0 if t.sea else 8.0
				t.ring.scale = Vector3(r, 1, r)
			t.ring.position = Vector3(t.pos.x, 0, t.pos.y)
		elif t.ring:
			t.ring.queue_free()
			t.ring = null
	for i in range(_sinking.size() - 1, -1, -1):
		var e: Array = _sinking[i]
		e[1] += dt
		var n: Node3D = e[0].node
		n.position.y = -pow(e[1], 1.6) * 0.45
		n.rotation.z = minf(e[1] * 0.09, 0.7)
		n.rotation.x = -minf(e[1] * 0.05, 0.4)
		if e[1] > 9.0:
			n.queue_free()
			_sinking.remove_at(i)

func _exit_tree() -> void:
	troops.clear()

## Trupp-Id am Blickstrahl, 0 = keiner.
func pick(from: Vector3, dir: Vector3, only := -1) -> int:
	var best := 0
	var bd := 1.0
	for id in troops:
		var t: Troop = troops[id]
		if only >= 0 and t.s.fid != only:
			continue
		var y := 1.5 if t.sea else w.map.height(t.pos.x, t.pos.y) + 1.0
		var c := Vector3(t.pos.x, y, t.pos.y)
		var k := (c - from).dot(dir)
		if k < 0.0:
			continue
		var r := 11.0 if t.sea else 6.5
		var d := (from + dir * k).distance_to(c) / (r + k * 0.012)
		if d < bd:
			bd = d
			best = id
	return best
