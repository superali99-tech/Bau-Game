class_name Military
extends RefCounted
## Truppen, Schiffe, Wachtuerme, Belagerung und Eroberung.

const N := MapData.SIZE
const AGGRO := 34.0
const CAPTURE_TIME := 26.0

var w: GameWorld
var nav: NavGrid
var squads := {}
var list: Array[Squad] = []
var _guards: Array[Building] = []      ## Tuerme und Kasernen, nach Nummer sortiert
var _foes := {}                        ## Fraktion -> feindliche Trupps, einmal je Sekunde
var _sieges := {}

func _init(world: GameWorld) -> void:
	w = world
	nav = NavGrid.new(world)

func setup() -> void:
	w.building_added.connect(func(b: Building) -> void: nav.on_building(b, true))
	w.building_removed.connect(func(b: Building) -> void:
		nav.on_building(b, false)
		if b.def.place == "coast":
			nav.forget_routes())
	w.roads_changed.connect(nav.on_roads)

func of(fid: int) -> Array[Squad]:
	var r: Array[Squad] = []
	for s in list:
		if s.fid == fid:
			r.append(s)
	return r

func power(fid: int) -> float:
	var p := 0.0
	for s in list:
		if s.fid == fid and not s.def.civil:
			p += _value(s.def) * s.hp / s.hp_max
	return p

static func _value(def: Dictionary) -> float:
	var v := 0.0
	for g in def.cost:
		v += def.cost[g] * (1.0 if g == "money" else DB.price(g))
	return v / 10.0

func upkeep(f: Faction) -> float:
	var u := 0.0
	for s in list:
		if s.fid == f.id:
			u += s.def.up
	for r in f.routes:
		u += DB.units[r.type].up
	return u

func hostile(a: int, b: int) -> bool:
	return a != b and w.factions[a].at_war(b)

# ---------------------------------------------------------------- Aufstellung

func spawn(fid: int, type: String, x: float, z: float) -> Squad:
	var f := w.factions[fid]
	var s := Squad.new()
	s.id = w.next_id
	w.next_id += 1
	s.fid = fid
	s.type = type
	s.def = DB.units[type]
	s.x = x
	s.z = z
	s.goal = Vector2(x, z)
	s.hp_max = s.def.hp * s.def.men * (1.0 + f.bonus("unit_hp")) * (1.0 + (f.bonus("navy") if s.def.ship else 0.0))
	s.hp = s.hp_max
	squads[s.id] = s
	list.append(s)
	w.squad_added.emit(s)
	return s

func remove(s: Squad) -> void:
	squads.erase(s.id)
	list.erase(s)
	w.squad_removed.emit(s)

func train_cost(f: Faction, type: String) -> Dictionary:
	var c: Dictionary = DB.units[type].cost.duplicate()
	var k := 1.0 + f.bonus("unit_cost")
	for g in c:
		c[g] = ceilf(c[g] * k)
	return c

func unit_unlocked(f: Faction, type: String) -> bool:
	if f.all_unlocked:
		return true
	var u: Array = DB.units[type].unlock
	return f.brain.get("peak", [0, 0, 0, 0, 0])[int(u[0]) - 1] >= int(u[1])

func train_err(f: Faction, b: Building, type: String) -> String:
	if b == null or b.fid != f.id or not b.done or b.fire > 0.0 or b.ruin:
		return "err.unknown"
	if not (type in b.def.get("trains", []) or type in b.def.get("ships", []) or (type == "ballista" and b.type == "castra")):
		return "err.unknown"
	if not unit_unlocked(f, type):
		return "err.locked"
	if b.queue.size() >= 5:
		return "err.queue"
	if not f.can_pay(train_cost(f, type)):
		return "err.cost"
	var p: Array = DB.units[type].pop
	if not f.free_build and f.pop[p[0] - 1] < p[1] + 4:
		return "err.nopop"
	return ""

func command(f: Faction, c: Dictionary) -> String:
	match c.do:
		"train":
			var b: Building = w.buildings.get(c.b)
			var e := train_err(f, b, c.unit)
			if e != "":
				return e
			f.pay(train_cost(f, c.unit))
			var p: Array = DB.units[c.unit].pop
			if not f.free_build:
				_draft(f, p[0], p[1])
			var t: float = DB.units[c.unit].time / (1.0 + f.bonus("train"))
			if f.free_build:
				t = 4.0
			b.queue.append([c.unit, t, t])
			w.building_changed.emit(b)
			return ""
		"untrain":
			var b: Building = w.buildings.get(c.b)
			if b == null or b.fid != f.id or b.queue.is_empty():
				return "err.unknown"
			var q: Array = b.queue.pop_back()
			f.refund(train_cost(f, q[0]), 1.0)
			w.building_changed.emit(b)
			return ""
		"order":
			var g: Array[Squad] = []
			for id: int in c.ids:
				var s: Squad = squads.get(id)
				if s and s.fid == f.id:
					g.append(s)
			if g.is_empty():
				return "err.unknown"
			order(g, Vector2(c.x, c.z), c.get("attack", true), c.get("tq", 0), c.get("tb", 0))
			return ""
		"stop":
			for id: int in c.ids:
				var s: Squad = squads.get(id)
				if s and s.fid == f.id and not s.at_sea:
					halt(s)
			return ""
		"disband":
			for id: int in c.ids:
				var s: Squad = squads.get(id)
				if s and s.fid == f.id:
					remove(s)
			return ""
		"rally":
			var b: Building = w.buildings.get(c.b)
			if b == null or b.fid != f.id:
				return "err.unknown"
			b.rally = Vector2(c.x, c.z)
			return ""
		"merge":
			return _merge(f, c.ids)
	return "err.unknown"

func _merge(f: Faction, ids: Array) -> String:
	# angeschlagene Trupps gleichen Typs zusammenlegen
	var by := {}
	for id: int in ids:
		var s: Squad = squads.get(id)
		if s and s.fid == f.id and not s.def.ship and not s.at_sea and s.hp < s.hp_max * 0.99:
			if not by.has(s.type):
				by[s.type] = []
			by[s.type].append(s)
	var did := false
	for t in by:
		var a: Array = by[t]
		var sum := 0.0
		for s: Squad in a:
			sum += s.hp
		for s: Squad in a:
			var v := minf(sum, s.hp_max)
			sum -= v
			if v <= 0.0:
				remove(s)
				did = true
			else:
				s.hp = v
	return "" if did else "err.nomerge"

func _draft(f: Faction, tier: int, count: int) -> void:
	var left := count
	while left > 0:
		var any := false
		for b in w.own(f.id):
			if left > 0 and b.tier == tier and b.pop > 1:
				b.pop -= 1
				left -= 1
				any = true
		if not any:
			break

# ---------------------------------------------------------------- Befehle an Truppen

func halt(s: Squad) -> void:
	s.legs = []
	s.pi = 0
	s.state = Squad.IDLE
	s.tq = 0
	s.tb = 0
	s.forced = 0
	s.forced_b = 0
	s.goal = s.pos()

func order(g: Array[Squad], p: Vector2, attack: bool, tq := 0, tb := 0) -> void:
	var cnt := g.size()
	var cols := int(ceilf(sqrt(float(cnt))))
	var hx := p.x - g[0].x
	var hz := p.y - g[0].z
	var hl := sqrt(hx * hx + hz * hz)
	if hl < 1.0:
		hx = 0.0
		hz = 1.0
	else:
		hx /= hl
		hz /= hl
	for i in cnt:
		var s := g[i]
		var gap := 30.0 if s.def.ship else 15.0
		var cx := (float(i % cols) - (cols - 1) * 0.5) * gap
		var cz := -float(i / cols) * gap
		var q := Vector2(p.x + cx * hz + cz * hx, p.y - cx * hx + cz * hz)
		if tq != 0 or tb != 0 or cnt == 1:
			q = p
		s.attack = attack
		s.forced = tq
		s.forced_b = tb
		s.tq = tq
		s.tb = tb
		go(s, q)

func _mode(fid: int, rid: int) -> int:
	var o: int = w.owner.get(rid, -1)
	if o == fid or o < 0 or not hostile(fid, o):
		return NavGrid.FRIEND
	return NavGrid.FOE

## Weg planen; Landtruppen schiffen sich fuer andere Inseln selbst ein.
func go(s: Squad, p: Vector2) -> bool:
	s.goal = p
	s.pi = 0
	s.repath = 2.0
	if s.def.ship:
		var path := nav.sea_path(s.x, s.z, p.x, p.y)
		s.legs = [[1, path]] if path.size() > 0 else []
		s.state = Squad.MOVE if path.size() > 0 else Squad.IDLE
		return path.size() > 0
	var from := w.island_of(int(s.x / 4.0), int(s.z / 4.0))
	var to := w.island_of(int(p.x / 4.0), int(p.y / 4.0))
	if to == 0:
		to = _near_island(p)
		if to == 0:
			return false
	if not s.at_sea and from == to:
		var path := nav.land_path(to, _mode(s.fid, to), s.x, s.z, p.x, p.y)
		s.legs = [[0, path]] if path.size() > 0 else []
		s.state = Squad.MOVE if path.size() > 0 else Squad.IDLE
		return path.size() > 0
	var legs := []
	var sx := s.x
	var sz := s.z
	if not s.at_sea:
		var e := _embark(s, from)
		if e.x < 0.0:
			return false
		var lp := nav.land_path(from, _mode(s.fid, from), s.x, s.z, e.x, e.y)
		if lp.size() > 0:
			legs.append([0, lp])
		sx = e.x
		sz = e.y
	var land := nav.landing(to, p.x, p.y)
	if land.x < 0.0:
		return false
	var sp := nav.sea_path(sx, sz, land.x, land.y)
	if sp.size() == 0:
		return false
	sp.append(land)
	legs.append([1, sp])
	var last := nav.land_path(to, _mode(s.fid, to), land.x, land.y, p.x, p.y)
	if last.size() > 0:
		legs.append([0, last])
	s.legs = legs
	s.state = Squad.MOVE
	return true

func _near_island(p: Vector2) -> int:
	var cx := int(p.x / 4.0)
	var cz := int(p.y / 4.0)
	for r in range(2, 26, 2):
		for q in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r), Vector2i(r, r), Vector2i(-r, r), Vector2i(r, -r), Vector2i(-r, -r)]:
			var i := w.island_of(cx + q.x, cz + q.y)
			if i != 0:
				return i
	return 0

func _embark(s: Squad, rid: int) -> Vector2:
	var best := Vector2(-1, -1)
	var bd := INF
	for h: Building in w.hubs.get(s.fid, []):
		if h.type == "harbor" and _rid(h) == rid:
			var c := nav.front(h, -15.0)
			var d := (c.x - s.x) * (c.x - s.x) + (c.y - s.z) * (c.y - s.z)
			if d < bd:
				bd = d
				best = c
	if best.x >= 0.0:
		return best
	return nav.landing(rid, s.x, s.z)

func _rid(b: Building) -> int:
	for z in range(b.cz, b.cz + b.d):
		for x in range(b.cx, b.cx + b.w):
			var r := w.island_of(x, z)
			if r != 0:
				return r
	return 0

# ---------------------------------------------------------------- Takt

func watch(b: Building, on: bool) -> void:
	if not b.def.has("guard") and b.type != "naval_base":
		return
	_guards.erase(b)
	if on:
		_guards.append(b)
		_guards.sort_custom(func(p: Building, q: Building) -> bool: return p.id < q.id)

func _scan_foes() -> void:
	_foes.clear()
	for f in w.factions:
		var l: Array[Squad] = []
		for s in list:
			if s.fid != f.id and not s.def.civil and f.at_war(s.fid):
				l.append(s)
		_foes[f.id] = l

func tick(dt: float) -> void:
	if w.n % 5 == 0 or _foes.is_empty():
		_scan_foes()
	var i := 0
	while i < list.size():
		var s := list[i]
		i += 1
		if s.def.civil:
			continue
		s.cool = maxf(0.0, s.cool - dt)
		if (w.n + s.id) % 5 == 0:
			_think(s)
		if s.wait > 0.0:
			s.wait -= dt
			continue
		if s.state == Squad.MOVE:
			_move(s, dt)
		elif s.state == Squad.FIGHT:
			_fight(s, dt)
	if w.n % 5 == 1:
		_buildings(1.0)
		_capture(1.0)
		_heal(1.0)

func _think(s: Squad) -> void:
	# Ziel noch gueltig?
	if s.tq != 0 and not squads.has(s.tq):
		s.tq = 0
		s.forced = 0
	if s.tb != 0 and not w.buildings.has(s.tb):
		s.tb = 0
		s.forced_b = 0
	if s.at_sea:
		return
	if s.forced != 0:
		s.tq = s.forced
	elif s.forced_b != 0:
		s.tb = s.forced_b
	if not s.attack and s.state == Squad.MOVE:
		return
	if s.forced == 0:
		var t := _nearest(s, maxf(AGGRO, s.def.range + 6.0))
		if t:
			s.tq = t.id
		elif s.tq != 0:
			s.tq = 0
	if s.tq != 0:
		if s.state != Squad.FIGHT:
			s.state = Squad.FIGHT
			s.legs = []
		return
	if s.tb == 0 and s.forced_b == 0:
		var b := _near_building(s, (s.def.range if s.def.ranged else 14.0))
		if b and (s.state == Squad.IDLE or b.def.has("guard")):
			s.tb = b.id
	if s.tb != 0:
		if s.state != Squad.FIGHT:
			s.state = Squad.FIGHT
			s.legs = []
		return
	if s.state == Squad.FIGHT:
		# Kampf vorbei: Marsch fortsetzen
		var dx := s.goal.x - s.x
		var dz := s.goal.y - s.z
		if dx * dx + dz * dz > 200.0:
			if not go(s, s.goal):
				s.state = Squad.IDLE
		else:
			s.state = Squad.IDLE

func _nearest(s: Squad, r: float) -> Squad:
	var best: Squad = null
	var bd := r * r
	for o: Squad in _foes.get(s.fid, []):
		if o.hp <= 0.0 or not s.def.ranged and o.on_water() != s.on_water():
			continue
		var dx := o.x - s.x
		var dz := o.z - s.z
		var d := dx * dx + dz * dz
		if d < bd:
			bd = d
			best = o
	return best

func _near_building(s: Squad, r: float) -> Building:
	var rid := w.island_of(int(s.x / 4.0), int(s.z / 4.0))
	var o: int = w.owner.get(rid if rid != 0 else _near_island(s.pos()), -1)
	if o < 0 or not hostile(s.fid, o):
		return null
	var best: Building = null
	var bd := INF
	for b in w.own(o):
		if b.type == "harbor":
			continue
		var d := _rect_dist(b, s.x, s.z)
		if d > r:
			continue
		if b.def.has("guard"):
			d -= 30.0
		if d < bd:
			bd = d
			best = b
	return best

static func _rect_dist(b: Building, x: float, z: float) -> float:
	var dx := maxf(maxf(b.cx * 4.0 - x, 0.0), x - (b.cx + b.w) * 4.0)
	var dz := maxf(maxf(b.cz * 4.0 - z, 0.0), z - (b.cz + b.d) * 4.0)
	return sqrt(dx * dx + dz * dz)

func _move(s: Squad, dt: float) -> void:
	if s.legs.is_empty():
		s.state = Squad.IDLE
		return
	var leg: Array = s.legs[0]
	var path: PackedVector2Array = leg[1]
	var sea: bool = int(leg[0]) == 1
	if sea and not s.def.ship and not s.at_sea:
		s.at_sea = true
		s.wait = 2.5
		w.fx.emit("embark", Vector3(s.x, 1.0, s.z), Vector3.ZERO)
		return
	if not sea and s.at_sea:
		s.at_sea = false
		s.wait = 2.0
		w.fx.emit("embark", Vector3(s.x, 1.0, s.z), Vector3.ZERO)
		return
	var step := s.speed_now() * dt
	if not sea:
		var i := int(s.z / 4.0) * N + int(s.x / 4.0)
		if w.road[i] != 0:
			step *= 1.25
	while step > 0.0:
		if s.pi >= path.size():
			s.legs.pop_front()
			s.pi = 0
			if s.legs.is_empty():
				s.state = Squad.IDLE
				if s.at_sea:
					s.at_sea = false
				_arrived(s)
			return
		var p := path[s.pi]
		var dx := p.x - s.x
		var dz := p.y - s.z
		var d := sqrt(dx * dx + dz * dz)
		if d > 0.01:
			# weich drehen
			var k := 0.35 if not s.on_water() else 0.12
			var nx := s.hx + (dx / d - s.hx) * k
			var nz := s.hz + (dz / d - s.hz) * k
			var l := sqrt(nx * nx + nz * nz)
			if l > 0.01:
				s.hx = nx / l
				s.hz = nz / l
			else:
				s.hx = dx / d
				s.hz = dz / d
		if d <= step:
			s.x = p.x
			s.z = p.y
			s.pi += 1
			step -= d
		else:
			var tx := s.x + dx / d * step
			var tz := s.z + dz / d * step
			if not s.on_water() and _blocked(s, s.x + dx / d * 4.5, s.z + dz / d * 4.5):
				return
			s.x = tx
			s.z = tz
			return

## Feindliches Bauwerk im Weg? Dann angreifen.
func _blocked(s: Squad, x: float, z: float) -> bool:
	var b := w.building_at(int(x / 4.0), int(z / 4.0))
	if b == null or b.fid == s.fid or not hostile(s.fid, b.fid):
		return false
	s.tb = b.id
	s.state = Squad.FIGHT
	return true

func _arrived(s: Squad) -> void:
	if s.tag == "retreat":
		s.tag = ""

func _face(s: Squad, x: float, z: float) -> void:
	var dx := x - s.x
	var dz := z - s.z
	var d := sqrt(dx * dx + dz * dz)
	if d > 0.01:
		s.hx = dx / d
		s.hz = dz / d

func _fight(s: Squad, dt: float) -> void:
	var def := s.def
	if s.tq != 0:
		var t: Squad = squads.get(s.tq)
		if t == null:
			s.tq = 0
			return
		var dx := t.x - s.x
		var dz := t.z - s.z
		var d := sqrt(dx * dx + dz * dz)
		var reach: float = def.range + (0.0 if def.ranged else 6.0)
		if d > reach:
			if s.forced == 0 and d > AGGRO * 2.4:
				s.tq = 0
				return
			_approach(s, t.x, t.z, d, dt)
			return
		_face(s, t.x, t.z)
		if s.cool <= 0.0:
			s.cool = def.rate
			_strike(s, t)
		return
	if s.tb != 0:
		var b: Building = w.buildings.get(s.tb)
		if b == null:
			s.tb = 0
			return
		var c := b.center()
		var d := _rect_dist(b, s.x, s.z)
		if d > (def.range if def.ranged else 5.0):
			_approach(s, c.x, c.y, d + 4.0, dt)
			return
		_face(s, c.x, c.y)
		if s.cool <= 0.0:
			s.cool = def.rate
			var f := w.factions[s.fid]
			var v: float = s.men() * def.atk * def.wall * 0.055 * (1.0 + f.bonus("siege")) * (1.0 + f.bonus("unit_atk"))
			if def.ranged:
				w.fx.emit("bolt" if def.men <= 3 else "arrows", Vector3(s.x, 0, s.z), Vector3(c.x, 2.0, c.y))
			else:
				w.fx.emit("hit", Vector3(c.x, 2.0, c.y), Vector3.ZERO)
			w.factions[b.fid].brain["alarm"] = w.time
			w.damage(b, v, s.fid)
		return
	s.state = Squad.IDLE

func _approach(s: Squad, x: float, z: float, d: float, dt: float) -> void:
	s.repath -= dt
	var direct: bool = d < 26.0 and not s.def.ship
	if direct:
		var dx := x - s.x
		var dz := z - s.z
		var l := maxf(sqrt(dx * dx + dz * dz), 0.01)
		var nx: float = s.x + dx / l * s.def.speed * dt
		var nz: float = s.z + dz / l * s.def.speed * dt
		var b := w.building_at(int(nx / 4.0), int(nz / 4.0))
		if w.map.is_water(int(nx / 4.0), int(nz / 4.0)):
			direct = false
		elif b == null or b.def.kind == "gate" and not hostile(s.fid, b.fid):
			s.hx = dx / l
			s.hz = dz / l
			s.x = nx
			s.z = nz
			return
		else:
			direct = false
	# laengerer Anmarsch ueber die Wegsuche
	if s.legs.is_empty() or s.repath <= 0.0:
		var keep := s.goal
		var tq := s.tq
		var tb := s.tb
		if not go(s, Vector2(x, z)):
			s.tq = 0
			s.tb = 0
			s.forced = 0
			s.forced_b = 0
			s.goal = keep
			s.state = Squad.IDLE
			return
		s.goal = keep
		s.tq = tq
		s.tb = tb
		s.state = Squad.FIGHT
		s.repath = 2.4
	var st := s.state
	_move(s, dt)
	if s.state != Squad.FIGHT and st == Squad.FIGHT:
		s.state = Squad.FIGHT

func _strike(s: Squad, t: Squad) -> void:
	var f := w.factions[s.fid]
	var g := w.factions[t.fid]
	var def := s.def
	var k := 0.25 * w.rng.randf_range(0.85, 1.15) * (1.0 + f.bonus("unit_atk"))
	if def.ship:
		k = 1.0 * w.rng.randf_range(0.85, 1.15) * (1.0 + f.bonus("navy"))
		if not t.on_water():
			k *= 0.30
	match [s.type, t.type]:
		["cavalry", "archers"], ["cavalry", "ballista"]: k *= 1.7
		["legion", "cavalry"]: k *= 1.35
		["archers", "legion"]: k *= 0.8
		["auxilia", "ballista"]: k *= 1.4
	if t.at_sea:
		k *= 1.5
	var armor: float = t.def.def * (1.0 + g.bonus("unit_def"))
	var v: float = s.men() * def.atk * k * 100.0 / (100.0 + armor * 12.0)
	if def.ranged:
		w.fx.emit("bolt" if def.men <= 3 else "arrows", Vector3(s.x, 0, s.z), Vector3(t.x, 0, t.z))
	else:
		w.fx.emit("clash", Vector3((s.x + t.x) * 0.5, 0, (s.z + t.z) * 0.5), Vector3.ZERO)
	hurt(t, v, s.fid)
	# zurueckschlagen, falls untaetig
	if squads.has(t.id) and t.state == Squad.IDLE and t.tq == 0 and not t.at_sea and (t.def.ranged or t.on_water() == s.on_water()):
		t.tq = s.id
		t.state = Squad.FIGHT

func hurt(t: Squad, v: float, by: int) -> void:
	t.hp -= v
	t.hit = w.time
	w.factions[t.fid].brain["alarm"] = w.time
	if t.hp <= 0.0:
		var f := w.factions[t.fid]
		f.war_weary = minf(40.0, f.war_weary + 3.0)
		if by >= 0:
			w.factions[by].fame_extra += 1.0
		w.fx.emit("death", Vector3(t.x, 0, t.z), Vector3(1 if t.on_water() else 0, 0, 0))
		if not f.ai and not f.npc:
			w.note.emit(t.fid, "alert", "n.squadlost", {"u": "u." + t.type}, t.pos())
		w.story.on_event("kill", by, t.type)
		remove(t)

func _buildings(dt: float) -> void:
	for b in _guards:
		b.cool -= dt
		if not b.def.has("guard"):
			continue
		var foes: Array = _foes.get(b.fid, [])
		if b.cool > 0.0 or b.fire > 0.0 or b.ruin or foes.is_empty():
			continue
		var c := b.center()
		var r: float = b.def.guard[0] * 1.7
		var best: Squad = null
		var bd := r * r
		for s: Squad in foes:
			if s.hp > 0.0:
				var dx := s.x - c.x
				var dz := s.z - c.y
				var d := dx * dx + dz * dz
				if d < bd:
					bd = d
					best = s
		if best:
			b.cool = b.def.guard[2]
			var heavy: bool = b.def.guard[2] > 3.0
			w.fx.emit("bolt" if heavy else "arrows", Vector3(c.x, b.y + 11.0, c.y), Vector3(best.x, 0, best.z))
			hurt(best, b.def.guard[1] * 4.2 * 100.0 / (100.0 + best.def.def * 8.0), b.fid)
	# Ausbildung
	for b in w.blist:
		if b.queue.is_empty() or not b.done:
			continue
		var q: Array = b.queue[0]
		q[1] -= dt
		if q[1] <= 0.0:
			b.queue.pop_front()
			_graduate(b, q[0])
			w.building_changed.emit(b)

func _graduate(b: Building, type: String) -> void:
	var f := w.factions[b.fid]
	var def: Dictionary = DB.units[type]
	if def.civil:
		w.market.add_ship(f, type)
		w.note.emit(b.fid, "trade", "n.shipready", {"u": "u." + type}, b.center())
		w.story.on_event("ship", b.fid, type)
		return
	var p := nav.front(b, b.def.d * 2.0 + (22.0 if def.ship else 6.0))
	var s := spawn(b.fid, type, p.x, p.y)
	if def.ship:
		var q := nav.sea_path(p.x, p.y, p.x, p.y)
		if q.size() > 0:
			s.x = q[0].x
			s.z = q[0].y
	if b.rally != Vector2.ZERO:
		go(s, b.rally)
	elif not def.ship:
		# neben dem Lager antreten
		var k := of(b.fid).size() % 6
		var v := nav.front(b, b.def.d * 2.0 + 12.0 + 12.0 * (k / 3))
		go(s, Vector2(v.x + (k % 3 - 1) * 13.0, v.y))
	if not f.ai:
		w.note.emit(b.fid, "military", "n.trained", {"u": "u." + type}, b.center())
	w.story.on_event("train", b.fid, type)

func _heal(dt: float) -> void:
	for s in list:
		if s.hp >= s.hp_max or w.time - s.hit < 9.0 or s.state == Squad.FIGHT or s.at_sea:
			continue
		for b in _guards:
			if b.fid == s.fid and (b.type == "castra" or b.type == "naval_base") and w.buildings.has(b.id):
				if _rect_dist(b, s.x, s.z) < 90.0:
					s.hp = minf(s.hp_max, s.hp + s.hp_max * 0.009 * dt)
					break
		if s.def.ship:
			for h: Building in w.hubs.get(s.fid, []):
				if h.type == "harbor" and _rect_dist(h, s.x, s.z) < 90.0:
					s.hp = minf(s.hp_max, s.hp + s.hp_max * 0.007 * dt)
					break

# ---------------------------------------------------------------- Eroberung

func _capture(dt: float) -> void:
	for fid: int in w.hubs.keys():
		for h: Building in w.hubs[fid].duplicate():
			if h.type != "harbor":
				continue
			var c := h.center()
			var foe := -1
			var guard := false
			for s in list:
				if s.on_water():
					continue
				var dx := s.x - c.x
				var dz := s.z - c.y
				var d := dx * dx + dz * dz
				if s.fid == fid or w.factions[s.fid].allied(fid):
					if d < 3600.0:
						guard = true
				elif d < 2700.0 and hostile(s.fid, fid):
					foe = s.fid
			if foe >= 0 and not guard:
				if h.capture <= 0.0 and not w.factions[fid].ai:
					w.note.emit(fid, "alert", "n.siege", {"b": "b.harbor"}, c)
				h.capture_by = foe
				h.capture += dt / CAPTURE_TIME
				if h.capture >= 1.0:
					h.capture = 0.0
					if w.factions[foe].npc:
						_plunder(foe, fid, h)
					else:
						conquer(_rid(h), foe)
					return
			elif h.capture > 0.0:
				h.capture = maxf(0.0, h.capture - dt / CAPTURE_TIME * 1.5)

func _plunder(by: int, fid: int, h: Building) -> void:
	var f := w.factions[fid]
	var v := clampf(f.money * 0.22, 0.0, 6000.0)
	f.money -= v
	for g in f.stock:
		f.stock[g] = floorf(f.stock[g] * 0.75)
	f.shock = minf(30.0, f.shock + 10.0)
	w.note.emit(fid, "alert", "n.plunder", {"v": roundf(v)}, h.center())
	for s in of(by).duplicate():
		s.tag = "leave"

func conquer(rid: int, by: int) -> void:
	var old: int = w.owner.get(rid, -1)
	if old < 0 or old == by:
		return
	var a := w.factions[by]
	var f := w.factions[old]
	for b: Building in w.buildings.values():
		if b.fid != old or _rid(b) != rid:
			continue
		if b.done:
			w._unregister(b)
		w.change_owner(b, by)
		b.hp *= w.rng.randf_range(0.55, 0.95)
		b.pop = int(b.pop * 0.6)
		b.queue = []
		b.cart = 0
		b.load = {}
		b.paused = false
		b.sv = {}
		if b.done:
			w._register(b)
		w.building_changed.emit(b)
	w.owner[rid] = by
	f.islands.erase(rid)
	if not a.islands.has(rid):
		a.islands.append(rid)
	a.fame_extra += 60.0
	a.money += maxf(0.0, f.money * 0.5)
	f.money = maxf(0.0, f.money * 0.5)
	w.net.mark(by)
	w.net.mark(old)
	w.ppl.water_dirty = true
	nav.land.erase(rid)
	nav.forget_routes()
	var nm: String = w.map.island_by_id(rid).get("name", "")
	for g in w.factions:
		if not g.ai and not g.npc:
			w.note.emit(g.id, "military", "n.conquer", {"f": a.name, "i": nm}, Vector2.ZERO)
	w.story.on_event("conquer", by, str(rid))
	if f.islands.is_empty():
		eliminate(f, by)
	elif f.home == rid:
		f.home = f.islands[0]

func eliminate(f: Faction, by: int) -> void:
	f.alive = false
	for s in of(f.id):
		remove(s)
	f.routes = []
	for g in w.factions:
		if g.id != f.id:
			g.treaty[f.id] = {}
			f.treaty[g.id] = {}
	for g in w.factions:
		if not g.ai and not g.npc:
			w.note.emit(g.id, "military", "n.fallen", {"f": f.name}, Vector2.ZERO)
	w.story.on_event("eliminate", by, str(f.id))
	if not f.ai and not f.npc:
		w.ended.emit(f.id, false)
	var left := 0
	var last := -1
	for g in w.factions:
		if g.alive and not g.npc:
			left += 1
			last = g.id
	if left == 1 and w.factions.size() > 2 and not w.factions[last].ai:
		w.ended.emit(last, true)

func on_peace(a: int, b: int) -> void:
	for s in list:
		if (s.fid == a or s.fid == b):
			s.tq = 0
			s.tb = 0
			s.forced = 0
			s.forced_b = 0
			var other := b if s.fid == a else a
			var rid := w.island_of(int(s.x / 4.0), int(s.z / 4.0))
			if not s.def.ship and (w.owner.get(rid, -1) == other or s.at_sea):
				send_home(s)

func send_home(s: Squad) -> void:
	var f := w.factions[s.fid]
	for h: Building in w.hubs.get(f.id, []):
		if h.type == "harbor":
			var p := nav.front(h, 45.0 if s.def.ship else -26.0)
			s.attack = false
			s.tag = "retreat"
			go(s, p)
			return

func save() -> Array:
	var a := []
	for s in list:
		a.append(s.save())
	return a

func restore(a: Array) -> void:
	for q in a:
		var s := Squad.from_save(q)
		squads[s.id] = s
		list.append(s)
