class_name ShipView
extends Node3D
## Handels- und Fischerschiffe (Kriegsschiffe zeigt ArmyView).

class Ship:
	extends RefCounted
	var node: Node3D
	var mesh: MeshInstance3D
	var wake: MeshInstance3D
	var ang := 0.0
	var seen := false
	var pos := Vector2.ZERO
	var fresh := true
	var color := Color(0.55, 0.06, 0.05)

var w: GameWorld
var fx: FxView
var _ships := {}                ## Schluessel -> Ship
var _tracks := {}
var _wake_mesh: Mesh
var _wake_mat: ShaderMaterial
var _t := 0.0
var _extra: Array = []          ## [Schluessel, Modell, Track, Tempo, Start, Farbe] fuer Kulissen
static var _wm: Mesh

func setup(world: GameWorld, effects: FxView) -> void:
	w = world
	fx = effects
	_wake_mesh = wake_mesh()

static func wake_mesh() -> Mesh:
	if _wm == null:
		var q := PlaneMesh.new()
		q.size = Vector2(15, 44)
		q.center_offset = Vector3(0, 0, -20)
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/wake.gdshader")
		m.set_shader_parameter("tex_noise", Mats.noise)
		m.render_priority = 2
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p[0] * 0.5 + 0.5, p[1]))
			st.add_vertex(Vector3(p[0] * 7.5, 0.0, 5.0 - p[1] * 42.0))
		st.set_material(m)
		_wm = st.commit()
	return _wm

static func build(model: String, color: Color, parent: Node3D) -> Ship:
	var s := Ship.new()
	s.node = Node3D.new()
	s.mesh = MeshInstance3D.new()
	s.mesh.mesh = Mats.mesh(model)
	if Inst.gl:
		s.color = color
	else:
		s.mesh.set_instance_shader_parameter("inst_team", color)
	s.wake = MeshInstance3D.new()
	s.wake.mesh = wake_mesh()
	s.wake.position.y = 0.22
	s.wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.wake.layers = 2
	s.node.add_child(s.mesh)
	s.node.add_child(s.wake)
	parent.add_child(s.node)
	return s

static func place(s: Ship, p: Vector2, ahead: Vector2, speed: float, t: float, dt: float) -> void:
	var d := ahead - p
	if d.length() > 0.2:
		var a := atan2(d.x, d.y)
		s.ang = a if s.fresh else lerp_angle(s.ang, a, 1.0 - exp(-dt * 1.6))
	s.fresh = false
	s.pos = p
	s.node.position = Vector3(p.x, 0, p.y)
	s.node.rotation = Vector3(0, s.ang, 0)
	var ph := p.x * 0.05 + p.y * 0.03
	s.mesh.position.y = sin(t * 0.9 + ph) * 0.14
	s.mesh.rotation = Vector3(sin(t * 0.75 + ph) * 0.018, 0, sin(t * 0.6 + ph * 1.7) * 0.03)
	var k := clampf(speed / 7.0, 0.0, 1.0)
	s.wake.visible = k > 0.05
	s.wake.set_instance_shader_parameter("inst_speed", k)
	if Inst.gl:
		s.mesh.material_override = Mats.own(Mats.building, s.color, 0.8 if k > 0.05 else 0.0)
	else:
		s.mesh.set_instance_shader_parameter("inst_state", Vector4(1000.0, 0.0, k, 0.5))

func _get_ship(key: String, model: String, color: Color) -> Ship:
	if not _ships.has(key):
		_ships[key] = build(model, color, self)
	var s: Ship = _ships[key]
	s.seen = true
	return s

func _track(hb: Building, city: String) -> Track:
	var key := "%d/%s" % [hb.id, city]
	if not _tracks.has(key):
		_tracks[key] = Track.new(w.mil.nav.exit_route(hb, city))
	return _tracks[key]

## Kulissenschiff, das eine Strecke endlos abfaehrt.
func ambient(key: String, model: String, pts: PackedVector2Array, speed: float, start: float, color: Color) -> void:
	_extra.append([key, model, Track.new(pts), speed, start, color])

func update(dt: float, sim: float, focus: Vector3, h: float) -> void:
	_t += dt
	for k in _ships:
		_ships[k].seen = false
	for f in w.factions:
		if f.npc or not f.alive:
			continue
		var hb := w.market.main_harbor(f)
		if hb == null:
			continue
		if f.ai:
			_ai_traffic(f, hb, dt, sim)
			continue
		for v: Dictionary in f.visits:
			var tr := _track(w.buildings.get(int(v.hb), hb), v.city)
			if tr.total < 30.0:
				continue
			_voyage("v%d" % v.id, "ship_trader" if int(v.id) % 3 else "ship_cog", tr, v.t0, v.arrive, v.leave, sim, dt, _city_color(v.city))
		var k := 0
		for r: Dictionary in f.routes:
			var u: Dictionary = DB.units[r.type]
			var s := _get_ship("r%d" % r.id, u.model, f.color)
			var tr: Track = _track(hb, r.city) if r.city != "" else null
			if int(r.state) == 0 or tr == null or tr.total < 30.0:
				var side := Vector2(cos(hb.rot * PI * 0.5), -sin(hb.rot * PI * 0.5))
				var p := w.mil.nav.front(hb, 25.0 + (k / 4) * 20.0) + side * (((k % 4) - 1.5) * 17.0)
				place(s, s.pos.lerp(p, 1.0 - exp(-dt * 0.4)) if not s.fresh else p, w.mil.nav.front(hb, 400.0), 0.0, _t, dt)
				s.node.visible = true
				k += 1
			else:
				var q := Market.route_progress(r)
				var gone := int(r.state) == 1
				var d := q * tr.total
				# zwischen zwei Takten weiterrechnen
				var sp := tr.total / maxf(r.len, 1.0)
				if int(r.state) != 2:
					d += (sim - w.time) * sp * (1.0 if gone else -1.0)
				s.node.visible = d < tr.total - 40.0
				place(s, tr.smooth(d), tr.smooth(d + (12.0 if gone else -12.0)), 7.0 if int(r.state) != 2 else 0.0, _t, dt)
	for b in w.blist:
		if (b.type == "fishery" or b.type == "murex_fishery") and b.done and not b.ruin:
			if absf(b.cx * 4.0 - focus.x) + absf(b.cz * 4.0 - focus.z) < 1100.0:
				_fishing(b, sim, dt)
	for e in _extra:
		var tr: Track = e[2]
		var s := _get_ship(e[0], e[1], e[5])
		var d := fposmod(e[4] + sim * e[3], tr.total)
		place(s, tr.smooth(d), tr.smooth(d + 10.0), e[3], _t, dt)
	for k in _ships.keys():
		if not _ships[k].seen:
			_ships[k].node.queue_free()
			_ships.erase(k)

func _city_color(city: String) -> Color:
	return [Color(0.80, 0.70, 0.50), Color(0.55, 0.16, 0.12), Color(0.20, 0.34, 0.52), Color(0.78, 0.50, 0.18), Color(0.34, 0.46, 0.26), Color(0.70, 0.66, 0.60)][hash(city) % 6]

func _voyage(key: String, model: String, tr: Track, t0: float, arrive: float, leave: float, sim: float, dt: float, color: Color) -> void:
	var sp := 13.0
	var d := 14.0
	var ahead := 60.0
	var v := 0.0
	if sim < arrive:
		var left := arrive - sim
		# gleichmaessig heran, die letzten Meter langsamer
		d = 14.0 + (left * sp if left > 8.0 else left * left * sp / 16.0 + left * sp * 0.5)
		ahead = -14.0
		v = sp * clampf(left / 6.0, 0.1, 1.0)
	elif sim > leave:
		var t := sim - leave
		d = 14.0 + (t * sp if t > 8.0 else t * t * sp / 16.0 + t * sp * 0.5)
		v = sp * clampf(t / 6.0, 0.1, 1.0)
	if d > tr.total - 60.0:
		return
	var s := _get_ship(key, model, color)
	place(s, tr.smooth(d, minf(26.0, d)), tr.smooth(d + ahead, 20.0), v, _t, dt)

func _fishing(b: Building, sim: float, dt: float) -> void:
	for k in 2:
		var key := "f%d_%d" % [b.id, k]
		if not _tracks.has(key):
			var a := w.mil.nav.front(b, 14.0)
			var side := Vector2(cos(b.rot * PI * 0.5), -sin(b.rot * PI * 0.5))
			var best := a
			for tr in 8:
				var e := w.mil.nav.front(b, 60.0 + ((b.id * 31 + k * 57 + tr * 23) % 110)) + side * float((b.id * 17 + k * 91 + tr * 41) % 160 - 80)
				if w.map.height(clampf(e.x, 8, 4080), clampf(e.y, 8, 4080)) < -1.2 and w.map.height((a.x + e.x) * 0.5, (a.y + e.y) * 0.5) < -0.8:
					best = e
					break
			_tracks[key] = Track.new(PackedVector2Array([a + side * (k * 9.0 - 4.0), a.lerp(best, 0.5) + side * 8.0, best]))
		var t: Track = _tracks[key]
		if t.total < 20.0:
			continue
		var sail := t.total / 4.2
		var cyc := sail * 2.0 + 44.0
		var q := fposmod(sim + b.id * 13.7 + k * cyc * 0.5, cyc)
		var d := 0.0
		var ahead := 6.0
		var v := 4.2
		if q < sail:
			d = q * 4.2
		elif q < sail + 30.0:
			d = t.total
			v = 0.0
		elif q < sail * 2.0 + 30.0:
			d = t.total - (q - sail - 30.0) * 4.2
			ahead = -6.0
		else:
			v = 0.0
		if b.paused or b.eff < 0.05:
			d = 0.0
			v = 0.0
		var s := _get_ship(key, "ship_fishing", w.factions[b.fid].color)
		place(s, t.smooth(d, 6.0), t.smooth(d + ahead, 6.0) if v > 0.0 else s.pos, v * 0.7, _t, dt)

## Schiffsverkehr vor fremden Haefen.
func _ai_traffic(f: Faction, hb: Building, dt: float, sim: float) -> void:
	for k in 2:
		var cyc := 420.0 + k * 97.0
		var q := sim + hb.id * 31.0 + k * 190.0
		var i := int(q / cyc)
		var t := fposmod(q, cyc)
		var cs := DB.cities.keys()
		var tr := _track(hb, cs[(hb.id * 7 + i * 3 + k * 5) % cs.size()])
		if tr.total > 30.0:
			_voyage("a%d_%d" % [f.id, k], "ship_trader" if (i + k) % 2 else "ship_cog", tr, sim - t, sim - t + 180.0, sim - t + 215.0, sim, dt, f.color)
