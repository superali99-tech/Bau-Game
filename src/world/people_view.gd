class_name PeopleView
extends Node3D
## Einwohner mit Tagesablauf, Karren, Tiere.
##
## Rein darstellend: Personen leben in den Haeusern nahe der Kamera, haben Namen, Wohnung und
## Arbeitsplatz und planen ihren Tag selbst. Bewegung rechnet die Grafikkarte entlang gerader
## Strecken; hier werden nur Streckenwechsel gesetzt.

const N := MapData.SIZE
const MEN := ["man_peasant", "man_worker", "man_merchant", "man_citizen", "man_patrician"]
const WOMEN := ["woman_a", "woman_a", "woman_b", "woman_b", "woman_noble"]
const PRAE := ["Gaius", "Lucius", "Marcus", "Publius", "Quintus", "Titus", "Aulus", "Gnaeus", "Decimus", "Servius", "Sextus", "Tiberius", "Manius", "Spurius", "Appius", "Numerius"]
const NOMEN := ["Aelius", "Aemilius", "Annius", "Antonius", "Aurelius", "Caecilius", "Calpurnius", "Cassius", "Claudius", "Cornelius", "Domitius", "Fabius", "Flavius", "Furius", "Horatius",
	"Junius", "Licinius", "Livius", "Marius", "Octavius", "Papirius", "Petronius", "Pompeius", "Sempronius", "Sergius", "Servilius", "Tullius", "Ulpius", "Valerius", "Vibius"]
const COGN := ["Agricola", "Albinus", "Aquila", "Bassus", "Calvus", "Celer", "Clemens", "Corvinus", "Crispus", "Faber", "Felix", "Florus", "Fronto", "Gallus", "Lentulus", "Longus", "Lupus",
	"Macer", "Magnus", "Naso", "Niger", "Paulus", "Pictor", "Priscus", "Rufus", "Sabinus", "Secundus", "Severus", "Silvanus", "Tacitus", "Varus", "Vitalis"]
const CARTS := {"wood": "cart_logs", "planks": "cart_logs", "stone": "cart_stone", "marble": "cart_stone", "clay": "cart_stone", "sand": "cart_stone", "iron_ore": "cart_stone", "copper_ore": "cart_stone",
	"tin_ore": "cart_stone", "gold_ore": "cart_stone", "grain": "cart_sacks", "flour": "cart_sacks", "salt": "cart_sacks", "wool": "cart_sacks", "flax": "cart_sacks", "charcoal": "cart_sacks",
	"wine": "cart_amphora", "olive_oil": "cart_amphora", "olives": "cart_amphora", "garum": "cart_amphora", "grapes": "cart_amphora", "honey": "cart_amphora", "milk": "cart_amphora", "resin": "cart_amphora"}
## Ziele je Taetigkeit
const PLACES := {"shop": ["market", "trade_center"], "pray": ["shrine", "temple", "grand_temple"], "drink": ["tavern"], "bathe": ["bath_small", "thermae"], "learn": ["school", "library"],
	"watch": ["theater", "amphitheater", "colosseum", "circus"], "stroll": ["forum", "garden", "fountain", "pergola", "statue_deco", "triumphal_arch"], "water": ["well", "fountain", "castellum"], "court": ["basilica", "senate", "palace"]}
const OUTSIDE := ["shop", "stroll", "water", "fest", "chat"]

class Crowd:
	extends RefCounted
	var mm: MultiMesh
	var mi: MultiMeshInstance3D
	var hi: Mesh
	var lo: Mesh
	var free := PackedInt32Array()

class Walker:
	extends RefCounted
	var crowd: Crowd
	var slot := -1
	var pts := PackedVector2Array()
	var k := 0
	var speed := 1.6
	var t0 := 0.0
	var t_end := 0.0
	var code := 0.0
	var y := 0.0
	var gone := false
	var kind := 0                 ## 0 Mensch, 1 Karren, 2 Weidetier, 3 Moewe, 4 Wild
	var home: Building
	var job: Building
	var place: Building
	var act := "home"
	var next_act := ""
	var tier := 1
	var sex := 0                  ## 0 Mann, 1 Frau, 2 Kind
	var seed_ := 0
	var key := 0
	var asked := false

var w: GameWorld
var graph := AStar2D.new()
var limit := 300
var show_h := 420.0
var _crowds := {}
var _people := {}                 ## Schluessel -> Walker
var _carts := {}                  ## Gebaeude-Id -> [Zustand, Walker]
var _herd := {}                   ## Gebaeude-Id -> Array[Walker]
var _gulls: Array[Walker] = []
var _deer: Array[Walker] = []
var _due := {}                    ## Takt -> Array[Walker]
var _tick := -1
var _ask: Array[Walker] = []
var _scan := 0
var _wait := 0.0
var _want: Array = []
var _places := {}                 ## fid -> {Taetigkeit -> Array[Building]}
var _places_t := -100.0
var _sim := 0.0
var _focus := Vector3.ZERO
var _h := 100.0
var _air: ShaderMaterial
var _lo := false
var _day := 0.5

func setup(world: GameWorld) -> void:
	w = world
	_sim = w.time
	_tick = int(_sim * 5.0)
	graph.reserve_space(4096)
	for i in N * N:
		if w.road[i] != 0:
			graph.add_point(i, Vector2(i % N * 4.0 + 2.0, i / N * 4.0 + 2.0), 1.0)
	for i in graph.get_point_ids():
		_join(i)
	w.roads_changed.connect(_on_roads)
	w.building_removed.connect(_on_removed)

func _join(i: int) -> void:
	for d in [1, N]:
		if graph.has_point(i + d):
			graph.connect_points(i, i + d)

func _on_roads(r: Rect2i) -> void:
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := z * N + x
			var has := w.road[i] != 0
			if has and not graph.has_point(i):
				graph.add_point(i, Vector2(x * 4.0 + 2.0, z * 4.0 + 2.0), 1.0)
				for d in GameWorld.NB:
					if graph.has_point(i + d):
						graph.connect_points(i, i + d)
			elif not has and graph.has_point(i):
				graph.remove_point(i)

func _on_removed(b: Building) -> void:
	for k in range(4):
		var p: Walker = _people.get(b.id * 4 + k)
		if p:
			_kill(p)
			_people.erase(b.id * 4 + k)
	if _carts.has(b.id):
		if _carts[b.id][1]:
			_kill(_carts[b.id][1])
		_carts.erase(b.id)
	for a: Walker in _herd.get(b.id, []):
		_kill(a)
	_herd.erase(b.id)

# ---------------------------------------------------------------- Figurenpools

func _crowd(model: String) -> Crowd:
	if _crowds.has(model):
		return _crowds[model]
	var c := Crowd.new()
	c.hi = Mats.mesh(model)
	c.lo = Mats.mesh(model + "_lo") if Mats.has_model(model + "_lo") else c.hi
	c.mm = MultiMesh.new()
	c.mm.transform_format = MultiMesh.TRANSFORM_3D
	c.mm.use_custom_data = true
	c.mm.mesh = c.lo if _lo else c.hi
	var n := 72 if model.begins_with("cart") else (32 if model == "gull" else 128)
	c.mm.instance_count = n
	for i in range(n - 1, -1, -1):
		c.mm.set_instance_transform(i, _hidden())
		c.free.append(i)
	c.mi = MultiMeshInstance3D.new()
	c.mi.multimesh = c.mm
	c.mi.custom_aabb = AABB(Vector3(0, -50, 0), Vector3(MapData.EXTENT, 500, MapData.EXTENT))
	if model == "gull":
		if _air == null:
			_air = Mats.unit.duplicate()
			_air.set_shader_parameter("on_ground", false)
		c.mi.material_override = _air
	c.mi.visible = _h < show_h
	add_child(c.mi)
	_crowds[model] = c
	return c

static func _hidden() -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(8, -40, 8))

func _show(p: Walker) -> bool:
	if p.slot >= 0:
		return true
	if p.crowd.free.is_empty():
		return false
	p.slot = p.crowd.free[p.crowd.free.size() - 1]
	p.crowd.free.remove_at(p.crowd.free.size() - 1)
	return true

func _hide(p: Walker) -> void:
	if p.slot >= 0:
		p.crowd.mm.set_instance_transform(p.slot, _hidden())
		p.crowd.free.append(p.slot)
		p.slot = -1

func _kill(p: Walker) -> void:
	p.gone = true
	_hide(p)

func _at(p: Walker, t: float) -> void:
	p.t_end = t
	var k := maxi(int(t * 5.0) + 1, _tick + 1)
	if _due.has(k):
		_due[k].append(p)
	else:
		_due[k] = [p]

## Naechste gerade Strecke ab Punkt k.
func _leg(p: Walker, t0: float) -> void:
	var a := p.pts[p.k]
	var d := p.pts[p.k + 1] - a
	var l := maxf(d.length(), 0.01)
	if not _show(p):
		_at(p, t0 + l / p.speed)
		return
	p.crowd.mm.set_instance_transform(p.slot, Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(a.x, p.y, a.y)))
	p.crowd.mm.set_instance_custom_data(p.slot, Color(t0, p.speed, l, p.code))
	p.t0 = t0
	_at(p, t0 + l / p.speed)

func _stand(p: Walker, at: Vector2, ang: float, anim: int, t: float, dur: float) -> void:
	if _show(p):
		p.crowd.mm.set_instance_transform(p.slot, Transform3D(Basis(Vector3.UP, ang), Vector3(at.x, p.y, at.y)))
		p.crowd.mm.set_instance_custom_data(p.slot, Color(t, 0.0, 0.0, p.code + anim))
	p.pts = PackedVector2Array([at])
	p.k = 0
	p.t0 = t
	_at(p, t + dur)

## Standort einer Figur zur Spielzeit t.
func where(p: Walker, t: float) -> Vector2:
	if p.pts.is_empty():
		return Vector2.ZERO
	if p.pts.size() == 1 or p.k + 1 >= p.pts.size():
		return p.pts[mini(p.k, p.pts.size() - 1)]
	var a := p.pts[p.k]
	var b := p.pts[p.k + 1]
	return a.move_toward(b, maxf(0.0, t - p.t0) * p.speed)

# ---------------------------------------------------------------- Wege

## Strassenweg zwischen zwei Gebaeuden als Punktliste, seitlich versetzt.
func route(from: Building, to: Building, lane: float) -> PackedVector2Array:
	if from.link < 0 or to.link < 0 or not graph.has_point(from.link) or not graph.has_point(to.link):
		return PackedVector2Array()
	var raw := graph.get_point_path(from.link, to.link)
	if raw.is_empty():
		return raw
	return _finish(raw, _door(from), _door(to), lane)

func _door(b: Building) -> Vector2:
	var c := Vector2(b.link % N * 4.0 + 2.0, b.link / N * 4.0 + 2.0)
	var r := Rect2(b.cx * 4.0, b.cz * 4.0, b.w * 4.0, b.d * 4.0).grow(-0.4)
	return Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))

func _finish(raw: PackedVector2Array, a: Vector2, b: Vector2, lane: float) -> PackedVector2Array:
	# gerade Stuecke zusammenfassen
	var q := PackedVector2Array([raw[0]])
	for i in range(1, raw.size()):
		if i + 1 < raw.size() and (raw[i] - q[q.size() - 1]).normalized().is_equal_approx((raw[i + 1] - raw[i]).normalized()) and raw[i].distance_to(q[q.size() - 1]) < 60.0:
			continue
		q.append(raw[i])
	var out := PackedVector2Array([a])
	var m := q.size()
	for i in m:
		var d0 := (q[i] - q[i - 1]).normalized() if i > 0 else Vector2.ZERO
		var d1 := (q[i + 1] - q[i]).normalized() if i + 1 < m else Vector2.ZERO
		var n := Vector2(-d0.y, d0.x) + Vector2(-d1.y, d1.x)
		if d0 != Vector2.ZERO and d0.dot(d1) > 0.99:
			n *= 0.5
		out.append(q[i] + n * lane)
	out.append(b)
	return out

# ---------------------------------------------------------------- Einwohner

static func _hash(a: int, b: int) -> int:
	var r := (a * 374761393 + b * 668265263) & 0x7fffffff
	r = ((r ^ (r >> 13)) * 1274126177) & 0x7fffffff
	return r ^ (r >> 16)

func _spawn(b: Building, k: int) -> void:
	var p := Walker.new()
	p.key = b.id * 4 + k
	p.home = b
	p.tier = b.tier
	p.seed_ = _hash(b.id, k * 7 + 3)
	p.sex = 2 if k == 3 or (k == 2 and p.seed_ % 3 == 0) else (p.seed_ >> 3) % 2
	var model: String = "child" if p.sex == 2 else (WOMEN[b.tier - 1] if p.sex == 1 else MEN[b.tier - 1])
	if p.sex == 0 and b.tier <= 2 and (p.seed_ >> 5) % 5 == 0:
		model = "porter"
	p.crowd = _crowd(model)
	p.code = 16.0 * ((p.seed_ >> 7) % 16) + ((p.seed_ >> 11) & 1023) / 1024.0 * 0.98
	p.speed = (1.55 if p.sex != 2 else 1.9) * (0.88 + ((p.seed_ >> 4) & 15) / 15.0 * 0.3)
	p.job = _find_job(p) if p.sex == 0 or (p.seed_ >> 6) % 3 == 0 else null
	_people[p.key] = p
	p.act = "home"
	_decide(p, _sim, true)

func _find_job(p: Walker) -> Building:
	var c := []
	for b in w.own(p.home.fid):
		if b.def.wt == p.tier and b.done and not b.ruin and b.link >= 0 and absi(b.cx - p.home.cx) + absi(b.cz - p.home.cz) < 90:
			c.append(b)
	return c[p.seed_ % c.size()] if c.size() > 0 else null

func _find_place(p: Walker, act: String) -> Building:
	var best: Building = null
	var bd := 130.0
	for b: Building in _places.get(p.home.fid, {}).get(act, []):
		if b.done and not b.ruin and b.link >= 0:
			var d := float(absi(b.cx - p.home.cx) + absi(b.cz - p.home.cz)) + (_hash(p.seed_, b.id) % 24)
			if d < bd:
				bd = d
				best = b
	return best

func _refresh_places() -> void:
	_places.clear()
	var back := {}
	for a in PLACES:
		for t in PLACES[a]:
			if not back.has(t):
				back[t] = []
			back[t].append(a)
	for list in [w.blist, w.dlist]:
		for b: Building in list:
			if back.has(b.type):
				if not _places.has(b.fid):
					_places[b.fid] = {}
				for a in back[b.type]:
					if not _places[b.fid].has(a):
						_places[b.fid][a] = []
					_places[b.fid][a].append(b)

## Naechste Taetigkeit nach Tageszeit, Stand und Wetter waehlen.
func _decide(p: Walker, t: float, fresh := false) -> void:
	var f := w.factions[p.home.fid]
	var d := fposmod(_day + ((p.seed_ >> 9) & 63) / 63.0 * 0.05 - 0.025, 1.0)
	var r := _hash(p.seed_, int(t)) % 100
	var act := "home"
	if d > 0.27 and d < 0.80:
		if f.fest > 0.0 and r < 75:
			act = "fest"
		elif p.sex == 2:
			act = "learn" if d < 0.5 and p.tier >= 2 else ("play" if r < 60 else "home")
		elif p.job != null and p.act != "work" and d < 0.68:
			act = "work"
		elif d < 0.40:
			act = "shop" if r < 45 else ("water" if r < 70 else ("pray" if r < 85 else "stroll"))
		elif d < 0.60:
			act = "shop" if r < 40 else ("drink" if r < 60 else ("bathe" if r < 80 else "stroll"))
		else:
			act = "drink" if r < 25 else ("bathe" if r < 45 else ("watch" if r < 65 else ("pray" if r < 80 else "stroll")))
		if p.tier >= 4 and r % 7 == 0:
			act = "court"
		if w.weather.rain > 0.4 and r < 60 and act != "work":
			act = "home"
	elif d >= 0.80 and d < 0.88 and r < 30 and p.sex != 2:
		act = "drink"
	if p.act != "home" and act != "home" and r > 88:
		act = "home"
	var from: Building = p.place if p.place != null and w.buildings.has(p.place.id) else p.home
	var to: Building = null
	match act:
		"home":
			to = p.home
		"work":
			to = p.job if p.job and w.buildings.has(p.job.id) else null
		"play":
			to = _find_place(p, "stroll")
			if to == null:
				to = _find_place(p, "water")
		"fest":
			to = _find_place(p, "stroll")
			if to == null:
				to = _find_place(p, "shop")
		_:
			to = _find_place(p, act)
	if to == null:
		act = "home"
		to = p.home
	if to == from:
		p.act = act
		p.place = to
		_hide(p)
		_at(p, t + 10.0 + (r % 13) * (2.0 if act == "home" else 1.0))
		return
	p.next_act = act
	p.place = to
	p.act = "walk"
	p.asked = fresh
	var a: Building = from
	p.pts = PackedVector2Array([Vector2(a.id, 0)])
	_ask.append(p)

func _depart(p: Walker) -> void:
	if p.gone:
		return
	var from: Building = w.buildings.get(int(p.pts[0].x), p.home)
	var lane := 0.75 + ((p.seed_ >> 8) & 7) / 7.0 * 0.75
	var r := route(from, p.place, lane)
	if r.size() < 2:
		p.act = "home"
		p.place = p.home
		_hide(p)
		_at(p, _sim + 20.0 + p.seed_ % 20)
		return
	if p.next_act in OUTSIDE or p.next_act == "play":
		var b := p.place
		var dc := b.door_cell()
		var bl := Vector2(b.link % N, b.link / N)
		# nur ueber die offene Vorderseite in Hoefe und Anlagen hinein
		if b.type in ["market", "forum", "trade_center", "garden", "pergola"] and bl.distance_to(Vector2(dc)) < 2.5:
			var c := b.center()
			var g := (Vector2(dc) * 4.0 + Vector2(2, 2) - c).normalized()
			var side := Vector2(-g.y, g.x)
			var hw: float = (b.def.w * 2.0 - 5.0) * (((p.seed_ >> 3) & 15) / 7.5 - 1.0)
			var hd: float = (b.def.d * 2.0 - 5.0) * (((p.seed_ >> 8) & 15) / 7.5 - 1.0)
			r[r.size() - 1] = c + g * (b.def.d * 2.0 - 0.5) + side * clampf(hw, -2.0, 2.0)
			r.append(c + g * hd + side * hw)
			r.append(r[r.size() - 1] + side * 0.1)
	p.pts = r
	p.k = 0
	var t := _sim
	if p.asked:
		# beim ersten Erscheinen schon unterwegs sein
		p.k = (p.seed_ >> 2) % (r.size() - 1)
	_leg(p, t)

func _arrive(p: Walker, t: float) -> void:
	p.act = p.next_act
	var r := _hash(p.seed_, int(t)) % 100
	if p.act in OUTSIDE or p.act == "play":
		# vor dem Ziel verweilen
		var b := p.place
		var last := p.pts[maxi(p.pts.size() - 2, 0)]
		var o := Vector2.ZERO if b.building_has(last) else Vector2(((p.seed_ >> 3) & 15) / 15.0 - 0.5, ((p.seed_ >> 8) & 15) / 15.0 - 0.5) * 2.4
		var c := b.center() - last
		_stand(p, last + o, atan2(c.x, c.y) + (r % 40 - 20) * 0.03, 7 if p.act == "fest" else 0, t, 8.0 + r % 14)
	else:
		_hide(p)
		var dur := 12.0 + r % 16
		if p.act == "work":
			dur = 50.0 + r * 0.7
		elif p.act == "home":
			dur = 18.0 + r * 0.4
		elif p.act == "watch":
			dur = 40.0
		_at(p, t + dur)

func _event(p: Walker, t: float) -> void:
	if p.gone:
		return
	match p.kind:
		0:
			if p.act == "walk":
				if p.k + 2 < p.pts.size():
					p.k += 1
					_leg(p, t)
				else:
					_arrive(p, t)
			else:
				_decide(p, t)
		1:
			if p.k + 2 < p.pts.size():
				p.k += 1
				_leg(p, t)
			else:
				_hide(p)
		2, 4:
			_graze(p, t)
		3:
			p.k = (p.k + 1) % (p.pts.size() - 1)
			_leg(p, t)

# ---------------------------------------------------------------- Tiere

func _graze(p: Walker, t: float) -> void:
	var at := where(p, t)
	if _hash(p.seed_, int(t * 3.0)) % 3 != 0:
		_stand(p, at, (_hash(p.seed_, int(t)) % 628) * 0.01, 0, t, 5.0 + _hash(int(t), p.seed_) % 9)
		return
	var a := (_hash(p.seed_, int(t * 7.0)) % 628) * 0.01
	var e := at + Vector2(cos(a), sin(a)) * (2.5 + _hash(int(t), 5) % 5)
	if p.home:
		var r := Rect2(p.home.cx * 4.0, p.home.cz * 4.0, p.home.w * 4.0, p.home.d * 4.0).grow(-2.2)
		e = Vector2(clampf(e.x, r.position.x, r.end.x), clampf(e.y, r.position.y, r.end.y))
	else:
		var i := int(e.y / 4.0) * N + int(e.x / 4.0)
		if w.occ[i] != 0 or w.road[i] != 0 or w.map.type[i] != MapData.LAND:
			e = at + Vector2(0.5, 0.2)
	p.pts = PackedVector2Array([at, e])
	p.k = 0
	_leg(p, t)

func _animals() -> void:
	# Weidetiere je Hof
	for b in w.blist:
		if b.type != "sheep_farm" and b.type != "goat_farm":
			continue
		var d := Vector2(b.cx * 4.0 - _focus.x, b.cz * 4.0 - _focus.z).length()
		if d < 420.0 and b.done and not b.ruin:
			if not _herd.has(b.id):
				var l := []
				for k in 7:
					var p := Walker.new()
					p.kind = 2
					p.home = b
					p.crowd = _crowd("sheep")
					p.seed_ = _hash(b.id, k + 40)
					p.speed = 0.55
					p.code = ((p.seed_ >> 5) & 1023) / 1024.0 * 0.98
					var c := b.center() + Vector2(((p.seed_ >> 3) & 63) / 63.0 - 0.5, ((p.seed_ >> 12) & 63) / 63.0 - 0.5) * Vector2(b.w, b.d) * 2.6
					p.pts = PackedVector2Array([c])
					_graze(p, _sim)
					l.append(p)
				_herd[b.id] = l
		elif d > 520.0 and _herd.has(b.id):
			for p in _herd[b.id]:
				_kill(p)
			_herd.erase(b.id)
	# Moewen ueber der Kueste
	for i in range(_gulls.size() - 1, -1, -1):
		if _gulls[i].pts[0].distance_to(Vector2(_focus.x, _focus.z)) > 420.0:
			_kill(_gulls[i])
			_gulls.remove_at(i)
	if _gulls.size() < mini(16, limit / 12) and _h < 300.0:
		for tr in 6:
			var c := Vector2(_focus.x, _focus.z) + Vector2(randf_range(-300, 300), randf_range(-300, 300))
			var h := w.map.height(clampf(c.x, 8, 4080), clampf(c.y, 8, 4080))
			if h < -0.2 and h > -9.0:
				var p := Walker.new()
				p.kind = 3
				p.crowd = _crowd("gull")
				p.seed_ = randi() & 0x7fffffff
				p.speed = randf_range(6.0, 8.5)
				p.code = randf() * 0.98
				p.y = randf_range(14.0, 34.0)
				var rad := randf_range(16.0, 42.0)
				var ex := randf_range(0.6, 1.0)
				var dir := 1.0 if randf() < 0.5 else -1.0
				for k in 19:
					p.pts.append(c + Vector2(cos(k / 18.0 * TAU * dir) * rad, sin(k / 18.0 * TAU * dir) * rad * ex))
				p.k = randi() % 17
				_leg(p, _sim)
				_gulls.append(p)
				break
	# Rehe am Waldrand
	for i in range(_deer.size() - 1, -1, -1):
		if where(_deer[i], _sim).distance_to(Vector2(_focus.x, _focus.z)) > 380.0:
			_kill(_deer[i])
			_deer.remove_at(i)
	if _deer.size() < mini(10, limit / 20) and _h < 260.0:
		for tr in 5:
			var c := Vector2(clampf(_focus.x + randf_range(-240, 240), 20, 4070), clampf(_focus.z + randf_range(-240, 240), 20, 4070))
			var i := int(c.y / 4.0) * N + int(c.x / 4.0)
			if w.map.forest[i] > 90 and w.occ[i] == 0 and w.road[i] == 0 and w.bare[i] == 0:
				for k in 1 + randi() % 3:
					var p := Walker.new()
					p.kind = 4
					p.crowd = _crowd("deer")
					p.seed_ = randi() & 0x7fffffff
					p.speed = 0.9
					p.code = randf() * 0.98
					p.pts = PackedVector2Array([c + Vector2(randf_range(-6, 6), randf_range(-6, 6))])
					_graze(p, _sim)
					_deer.append(p)
				break

# ---------------------------------------------------------------- Karren

func _cart(b: Building) -> void:
	var c: Array = _carts.get(b.id, [0, null])
	if c[0] == b.cart:
		return
	if c[1]:
		_kill(c[1])
	c = [b.cart, null]
	_carts[b.id] = c
	if b.cart == 0 or b.link < 0:
		return
	var d := Vector2(b.cx * 4.0 - _focus.x, b.cz * 4.0 - _focus.z).length()
	if d > 650.0:
		_carts.erase(b.id)
		return
	var cells := w.net.path_to_hub(b.link)
	if cells.is_empty():
		return
	var raw := PackedVector2Array()
	for i in cells:
		raw.append(Vector2(i % N * 4.0 + 2.0, i / N * 4.0 + 2.0))
	var e := raw[raw.size() - 1]
	var good := ""
	for g in b.load:
		good = g
	var p := Walker.new()
	p.kind = 1
	p.home = b
	p.seed_ = _hash(b.id, 5)
	p.code = 16.0 * (p.seed_ % 16) + ((p.seed_ >> 11) & 1023) / 1024.0 * 0.98
	if b.cart == 1:
		p.crowd = _crowd(CARTS.get(good, "cart_crates"))
		p.pts = _finish(raw, _door(b), e, 0.7)
	else:
		p.crowd = _crowd("cart_empty")
		raw.reverse()
		p.pts = _finish(raw, e, _door(b), 0.7)
	var l := 0.0
	for i in p.pts.size() - 1:
		l += p.pts[i].distance_to(p.pts[i + 1])
	p.speed = maxf(l / maxf(b.cart_len, 1.0), 0.5)
	c[1] = p
	# bereits zurueckgelegten Weg ueberspringen
	var gone := b.cart_t * p.speed
	var t := _sim
	while p.k + 2 < p.pts.size():
		var s := p.pts[p.k].distance_to(p.pts[p.k + 1])
		if gone < s:
			break
		gone -= s
		p.k += 1
	_leg(p, t - gone / p.speed)

# ---------------------------------------------------------------- Takt

func update(dt: float, sim: float, focus: Vector3, h: float) -> void:
	_sim = sim
	_focus = focus
	_day = w.day()
	var vis := h < show_h
	var lo := h > 34.0
	if vis != (_h < show_h) or lo != _lo:
		_lo = lo
		for m in _crowds:
			var c: Crowd = _crowds[m]
			c.mi.visible = vis
			c.mm.mesh = c.lo if lo else c.hi
	var sh := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if h < 160.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for m in _crowds:
		if _crowds[m].mi.cast_shadow != sh:
			_crowds[m].mi.cast_shadow = sh
	_h = h
	var now := int(sim * 5.0)
	if now - _tick > 400:
		# grosser Zeitsprung: alles faellige auf einmal
		for k in _due.keys():
			if k <= now:
				for p: Walker in _due[k]:
					_event(p, sim)
				_due.erase(k)
		_tick = now
	while _tick < now:
		_tick += 1
		if _due.has(_tick):
			var l: Array = _due[_tick]
			_due.erase(_tick)
			for p: Walker in l:
				_event(p, p.t_end)
	if not vis:
		return
	for i in mini(4, _ask.size()):
		_depart(_ask.pop_front())
	# Karren reihum pruefen
	var nb := w.blist.size()
	if nb > 0:
		for i in mini(nb, maxi(8, nb / 20)):
			_scan = (_scan + 1) % nb
			var b := w.blist[_scan]
			if b.cart != 0 or _carts.has(b.id):
				_cart(b)
	_wait -= dt
	if _wait <= 0.0:
		_wait = 0.4
		_census()
		_animals()

## Wer soll in Kameranaehe zu sehen sein?
func _census() -> void:
	if _sim - _places_t > 4.0 or _sim < _places_t:
		_places_t = _sim
		_refresh_places()
	var rad := clampf(_h * 1.6 + 90.0, 150.0, 460.0)
	var near := []
	for b in w.blist:
		if b.tier > 0 and b.pop > 0 and b.link >= 0 and not b.ruin:
			var d := Vector2(b.cx * 4.0 - _focus.x, b.cz * 4.0 - _focus.z).length()
			if d < rad:
				near.append([d, b])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var want := {}
	for k in 4:
		for e in near:
			if want.size() >= limit:
				break
			if k == 0 or e[1].pop > k * 4:
				want[e[1].id * 4 + k] = e[1]
	var made := 0
	for key in _people.keys():
		if not want.has(key):
			var p: Walker = _people[key]
			var far := where(p, _sim).distance_to(Vector2(_focus.x, _focus.z)) > rad * 0.7
			if p.slot < 0 or far or _people.size() > limit + 30:
				_kill(p)
				_people.erase(key)
	for key in want:
		if not _people.has(key):
			_spawn(want[key], key % 4)
			made += 1
			if made >= 24:
				break

func count() -> int:
	return _people.size()

# ---------------------------------------------------------------- Auskunft

## Naechste Person am Blickstrahl oder null.
func pick(from: Vector3, dir: Vector3) -> Walker:
	var best: Walker = null
	var bd := 1.1
	for key in _people:
		var p: Walker = _people[key]
		if p.slot < 0:
			continue
		var q := where(p, _sim)
		var c := Vector3(q.x, w.map.height(q.x, q.y) + 0.9, q.y)
		var t := (c - from).dot(dir)
		if t < 0.0:
			continue
		var d := (from + dir * t).distance_to(c) / (1.0 + t * 0.006)
		if d < bd:
			bd = d
			best = p
	return best

func name_of(p: Walker) -> String:
	var a := p.seed_
	var gens: String = NOMEN[_hash(p.home.id, 1) % NOMEN.size()]
	var cog: String = COGN[(a >> 4) % COGN.size()]
	if p.sex == 1 or (p.sex == 2 and a % 2 == 1):
		var fem := gens.trim_suffix("us") + "a"
		var c2 := cog.trim_suffix("us") + "a" if cog.ends_with("us") else cog
		return fem + " " + c2
	return PRAE[a % PRAE.size()] + " " + gens + ("" if p.sex == 2 else " " + cog)
