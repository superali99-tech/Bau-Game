class_name TownPlanner
extends RefCounted
## Legt roemische Rasterstaedte an: Bloecke (Insulae) aus 12x6 Zellen mit umlaufenden Strassen.
## Wird von der KI, der Startsiedlung und der Kulissenstadt im Hauptmenue benutzt.

const N := MapData.SIZE
const BW := 13
const BH := 7
const FREE := 0
const OPEN := 1
const BAD := 2

var w: GameWorld
var f: Faction
var rid := 0
var ox := 0
var oz := 0
var blocks := {}
var slots: Array = []          ## freie 3x3-Plaetze [x, z, rot]
var strips: Array = []         ## angebrochene Bloecke fuer tiefe Gebaeude [x, z0, xEnde]
var pave := GameWorld.DIRT

static func of(world: GameWorld, fac: Faction) -> TownPlanner:
	var p := TownPlanner.new()
	p.w = world
	p.f = fac
	var d: Dictionary = fac.brain.get("plan", {})
	if not d.is_empty():
		p.rid = d.rid
		p.ox = d.ox
		p.oz = d.oz
		p.blocks = d.blocks
		p.slots = d.slots
		p.strips = d.strips
		p.pave = d.pave
	return p

func store() -> void:
	f.brain["plan"] = {"rid": rid, "ox": ox, "oz": oz, "blocks": blocks, "slots": slots, "strips": strips, "pave": pave}

func setup(island: int, cx: int, cz: int) -> void:
	rid = island
	ox = cx - BW / 2
	oz = cz - BH / 2
	store()

func _origin(b: Vector2i) -> Vector2i:
	return Vector2i(ox + b.x * BW, oz + b.y * BH)

func state(b: Vector2i) -> int:
	if blocks.has(b):
		return blocks[b]
	var o := _origin(b)
	var ok := _area_ok(o.x, o.y, BW + 1, BH + 1)
	blocks[b] = FREE if ok else BAD
	return blocks[b]

func _area_ok(x0: int, z0: int, ww: int, d: int) -> bool:
	if x0 < 5 or z0 < 5 or x0 + ww > N - 6 or z0 + d > N - 6:
		return false
	for dp: Dictionary in w.map.deposits:
		if int(dp.cell[0]) > x0 - 5 and int(dp.cell[0]) < x0 + ww + 4 and int(dp.cell[1]) > z0 - 5 and int(dp.cell[1]) < z0 + d + 4:
			return false
	var lo := INF
	var hi := -INF
	for z in range(z0, z0 + d):
		var i := z * N + x0
		for x in ww:
			var t := w.map.type[i]
			if t != MapData.LAND and t != MapData.BEACH or w.map.region[i] != rid or w.occ[i] != 0:
				return false
			var h := w.map.h[i]
			lo = minf(lo, h)
			hi = maxf(hi, h)
			i += 1
	return hi - lo < 8.5

func _ring(x0: int, z0: int, ww: int, d: int) -> PackedInt32Array:
	var c := PackedInt32Array()
	for x in range(x0, x0 + ww):
		c.append(z0 * N + x)
		c.append((z0 + d - 1) * N + x)
	for z in range(z0 + 1, z0 + d - 1):
		c.append(z * N + x0)
		c.append(z * N + x0 + ww - 1)
	return c

func _lay(cells: PackedInt32Array) -> void:
	var c := PackedInt32Array()
	for i in cells:
		if (w.road[i] & 3) < pave and w.road_ok(f, i) == "":
			c.append(i)
	if c.size() > 0:
		w.set_roads(f, c, pave)

## Naechster freier Block (oder Blockgruppe k x l) nahe der Mitte, der an Offenes grenzt.
func _pick(k: int, l: int, far := false, near := Vector2i(-1, -1)) -> Variant:
	var best: Variant = null
	var bd := INF
	var first := true
	for b in blocks:
		if blocks[b] == OPEN:
			first = false
			break
	if first and k == 1 and l == 1:
		for r in 5:
			for y in range(-r, r + 1):
				for x in range(-r, r + 1):
					if state(Vector2i(x, y)) == FREE:
						return Vector2i(x, y)
		return null
	var cand := {}
	for b: Vector2i in blocks.keys():
		if blocks[b] != OPEN:
			continue
		for q in [Vector2i(1, 0), Vector2i(-k, 0), Vector2i(0, 1), Vector2i(0, -l), Vector2i(1, -l + 1), Vector2i(-k, -l + 1), Vector2i(-k + 1, 1), Vector2i(-k + 1, -l)]:
			cand[b + q] = true
	for c: Vector2i in cand:
		var ok := true
		for y in l:
			for x in k:
				if state(c + Vector2i(x, y)) != FREE:
					ok = false
		if not ok:
			continue
		var mx := (c.x + k * 0.5) * BW
		var my := (c.y + l * 0.5) * BH
		var d := mx * mx + my * my
		if near.x >= 0:
			mx += ox - near.x
			my += oz - near.y
			d = mx * mx + my * my
		if far:
			d = -d if d < 5200.0 else d
		if d < bd:
			bd = d
			best = c
	return best

func _open(c: Vector2i, k: int, l: int) -> Vector2i:
	var o := _origin(c)
	_lay(_ring(o.x, o.y, k * BW + 1, l * BH + 1))
	for y in l:
		for x in k:
			blocks[c + Vector2i(x, y)] = OPEN
	return o

## Platz fuer ein Gebaeude beschaffen und bauen.
func put(type: String, tier := 1, instant := false, near := Vector2i(-1, -1)) -> Building:
	var def: Dictionary = DB.buildings[type]
	if def.place != "land":
		return _put_special(type, instant)
	if def.has("forest"):
		return _put_forest(type, instant)
	var ww: int = def.w
	var d: int = def.d
	if maxi(ww, d) <= 3:
		for guard in 40:
			if slots.is_empty() or near.x >= 0 and _slot_dist(near) > 12.0 and guard == 0:
				var c: Variant = _pick(1, 1, false, near)
				if c == null:
					if slots.is_empty():
						return null
				else:
					var o := _open(c, 1, 1)
					for i in 4:
						slots.append([o.x + 1 + i * 3, o.y + 4, 0])
					for i in 4:
						slots.append([o.x + 1 + i * 3, o.y + 1, 2])
			var best := 0
			if near.x >= 0:
				var bd := INF
				for i in slots.size():
					var q := Vector2(slots[i][0] + 1 - near.x, slots[i][1] + 1 - near.y).length_squared()
					if q < bd:
						bd = q
						best = i
			var s: Array = slots.pop_at(best)
			var x: int = s[0]
			var z: int = s[1]
			if s[2] == 0:
				z += 3 - d
			if w.can_place(f, type, x, z, s[2]) == "":
				store()
				return w.add_building(f, type, x, z, s[2], w.rng.randi() % 3, instant, tier)
		return null
	if mini(ww, d) <= 6 and maxi(ww, d) <= 12:
		var rot := 0
		if d > 6:
			rot = 1
			var t := ww
			ww = d
			d = t
		for i in strips.size():
			var s: Array = strips[i]
			if s[0] + ww <= s[2]:
				var z: int = s[1] + 6 - d
				if w.can_place(f, type, s[0], z, rot) == "":
					var b := w.add_building(f, type, s[0], z, rot, 0, instant)
					s[0] += ww
					if s[2] - s[0] < 3:
						strips.remove_at(i)
					store()
					return b
		for guard in 12:
			var c: Variant = _pick(1, 1, def.get("crop", false) or def.get("pasture", false), near)
			if c == null:
				break
			var o := _open(c, 1, 1)
			var z2: int = o.y + 1 + 6 - d
			if w.can_place(f, type, o.x + 1, z2, rot) != "":
				# zu uneben: Block fuer kleine Haeuser freigeben
				for i in 4:
					slots.append([o.x + 1 + i * 3, o.y + 4, 0])
					slots.append([o.x + 1 + i * 3, o.y + 1, 2])
				continue
			var b2 := w.add_building(f, type, o.x + 1, z2, rot, 0, instant)
			if ww <= 9:
				strips.append([o.x + 1 + ww, o.y + 1, o.x + 13])
			store()
			return b2
		store()
		return null
	# Grossbau ueber mehrere Bloecke
	var rot2 := 0
	if d > ww and d > 13:
		rot2 = 1
		var t2 := ww
		ww = d
		d = t2
	var k := int(ceil((ww + 1) / float(BW)))
	var l := int(ceil((d + 1) / float(BH)))
	for guard in 8:
		var c2: Variant = _pick(k, l, false, near)
		if c2 == null:
			return null
		var o2 := _origin(c2)
		var px := o2.x + 1 + (k * BW - 1 - ww) / 2
		var pz := o2.y + l * BH - d
		if w.can_place(f, type, px, pz, rot2) != "":
			blocks[c2] = BAD
			continue
		_open(c2, k, l)
		var b3 := w.add_building(f, type, px, pz, rot2, 0, instant)
		_adorn(o2.x + 1, o2.y + 1, k * BW - 1, l * BH - 1, instant)
		store()
		return b3
	store()
	return null

func _slot_dist(p: Vector2i) -> float:
	var d := INF
	for s: Array in slots:
		d = minf(d, Vector2(s[0] + 1 - p.x, s[1] + 1 - p.y).length())
	return d

## Holzfaeller und Harzsammler: dichter Wald in Reichweite der Stadt.
func _put_forest(type: String, instant: bool) -> Building:
	var def: Dictionary = DB.buildings[type]
	var cx := ox + BW / 2
	var cz := oz + BH / 2
	var l := []
	for ring in range(4, 22):
		var r := ring * 4
		var n := 10 + ring * 2
		for k in n:
			var a := TAU * k / n + ring * 0.7
			var x := cx + int(round(Det.cos(a) * r))
			var z := cz + int(round(Det.sin(a) * r))
			if x < 14 or z < 14 or x > N - 14 or z > N - 14 or w.map.region[z * N + x] != rid or w.occ[z * N + x] != 0:
				continue
			# grob vorpruefen, dann genau
			if w.map.forest[z * N + x] < 60:
				continue
			var q := w.eco.forest_quality(x, z, int(def.forest))
			for b in w.own(f.id):
				if b.def.has("forest") and absi(b.cx - x) < 11 and absi(b.cz - z) < 11:
					q *= 0.6
			if q > 0.45:
				l.append([q - r * 0.007, x, z])
	l.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	for q: Array in l.slice(0, 5):
		var spot := w.find_near(f, type, q[1], q[2], w.rng.randi() % 4, 3, true)
		if spot.is_empty():
			continue
		var b := w.add_building(f, type, spot.x, spot.z, spot.rot, w.rng.randi() % 3, instant)
		if connect_building(b):
			return b
		w.remove_building(b)
	return null

## Restflaechen begruenen.
func _adorn(x0: int, z0: int, ww: int, d: int, instant: bool) -> void:
	for z in range(z0, z0 + d):
		for x in range(x0, x0 + ww):
			if w.occ[z * N + x] == 0 and w.road[z * N + x] == 0 and (x + z * 3) % 5 == 0:
				var t: String = ["cypress_deco", "flowerbed", "hedge_deco", "pine_deco"][w.rng.randi() % 4]
				if w.can_place(f, t, x, z, 0) == "":
					w.add_building(f, t, x, z, w.rng.randi() % 4, 0, instant)

## Kueste, Vorkommen, Quelle: passende Stelle suchen und per Strasse anbinden.
func _put_special(type: String, instant: bool) -> Building:
	var def: Dictionary = DB.buildings[type]
	var spot := {}
	var cx := ox + BW / 2
	var cz := oz + BH / 2
	if def.place in Economy.DEPOSITS:
		var l := []
		for i: int in w.map.deposit_at:
			var dp: Dictionary = w.map.deposit_at[i]
			if dp.type == def.place and int(dp.island) == rid and int(dp.cell[1]) * N + int(dp.cell[0]) == i and w.occ[i] == 0:
				var x := i % N
				var z := i / N
				l.append([(x - cx) * (x - cx) + (z - cz) * (z - cz), x, z])
		l.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		for q: Array in l.slice(0, 4):
			spot = w.find_near(f, type, q[1], q[2], 0, 2, true)
			if spot.is_empty():
				continue
			var m := w.add_building(f, type, spot.x, spot.z, spot.rot, 0, instant)
			if connect_building(m):
				return m
			w.remove_building(m)
		return null
	elif def.place == "spring":
		for ring in range(5, 40):
			var r := ring * 3
			for k in 24:
				var a := TAU * k / 24.0 + ring * 0.37
				var x := cx + int(round(Det.cos(a) * r))
				var z := cz + int(round(Det.sin(a) * r))
				if x < 9 or z < 9 or x > N - 9 or z > N - 9 or w.map.region[z * N + x] != rid:
					continue
				if not w._near_type(x, z, 1, 1, 4, MapData.RIVER, MapData.ROCK):
					continue
				spot = w.find_near(f, type, x, z, k % 4, 2, true)
				if not spot.is_empty():
					var q := w.add_building(f, type, spot.x, spot.z, spot.rot, 0, instant)
					if connect_building(q):
						return q
					w.remove_building(q)
					spot = {}
		return null
	else:
		var base := Vector2i(cx, cz)
		for h: Building in w.hubs.get(f.id, []):
			if h.type == "harbor":
				base = Vector2i(h.cx + h.w / 2, h.cz + h.d / 2)
		for a in 16:
			var r := 9 + a * 3
			var q := base + Vector2i(w.rng.randi_range(-r, r), w.rng.randi_range(-r, r))
			spot = w.find_near(f, type, q.x, q.y, w.rng.randi() % 4, 7, true)
			if not spot.is_empty():
				break
	if spot.is_empty():
		return null
	var b := w.add_building(f, type, spot.x, spot.z, spot.rot, 0, instant)
	if not connect_building(b):
		w.remove_building(b)
		return null
	return b

func connect_building(b: Building) -> bool:
	var g := w.mil.nav.grid(rid)
	if g == null:
		return false
	w.mil.nav.set_mode(rid, NavGrid.FRIEND)
	var start := Vector2i(-1, -1)
	if b.def.place == "coast":
		# Landseite
		match b.rot:
			0: start = Vector2i(b.cx + b.w / 2, b.cz - 1)
			1: start = Vector2i(b.cx - 1, b.cz + b.d / 2)
			2: start = Vector2i(b.cx + b.w / 2, b.cz + b.d)
			3: start = Vector2i(b.cx + b.w, b.cz + b.d / 2)
	else:
		start = b.door_cell()
	if not g.is_in_boundsv(start) or g.is_point_solid(start):
		start = Vector2i(-1, -1)
		for i in w.net.perimeter(b):
			var q := Vector2i(i % N, i / N)
			if g.is_in_boundsv(q) and not g.is_point_solid(q):
				start = q
				break
	if start.x < 0:
		return false
	if w.road[start.y * N + start.x] != 0:
		return true
	var goal := nearest_road(start, b)
	if goal.x < 0:
		return false
	return road_between(start, goal)

func nearest_road(c: Vector2i, except: Building = null) -> Vector2i:
	for r in range(1, 120):
		for dz in range(-r, r + 1):
			var step := 1 if absi(dz) == r else 2 * r
			for dx in range(-r, r + 1, step):
				var x := c.x + dx
				var z := c.y + dz
				if x < 1 or z < 1 or x >= N - 1 or z >= N - 1:
					continue
				var i := z * N + x
				if w.road[i] != 0 and w.map.region[i] == rid:
					return Vector2i(x, z)
	return Vector2i(-1, -1)

func road_between(a: Vector2i, b: Vector2i) -> bool:
	var c := w.mil.nav.draft(a, b, func(i: int) -> bool: return w.road_ok(f, i) == "")
	if c.is_empty():
		return false
	_lay(c)
	return true

## Hafen am Startpunkt mit Strasse zur Siedlung.
func found(start: Dictionary, level: int) -> bool:
	var hx: int = int(start.harbor[0])
	var hz: int = int(start.harbor[1])
	var s := w.find_near(f, "harbor", hx, hz, 0, 16, true)
	if s.is_empty():
		push_warning("Kein Hafenplatz auf Insel %d" % int(start.island))
		return false
	var h := w.add_building(f, "harbor", s.x, s.z, s.rot, 0, true)
	setup(int(start.island), int(start.cell[0]), int(start.cell[1]))
	var c: Variant = _pick(1, 1)
	if c == null:
		return false
	var o := _open(c, 1, 1)
	for i in 4:
		slots.append([o.x + 1 + i * 3, o.y + 4, 0])
	for i in 4:
		slots.append([o.x + 1 + i * 3, o.y + 1, 2])
	store()
	connect_building(h)
	if level > 0:
		put("market", 1, true)
		put("house", 1, true)
		put("house", 1, true)
		put("well", 1, true)
		put("house", 1, true)
		put("house", 1, true)
	return true
