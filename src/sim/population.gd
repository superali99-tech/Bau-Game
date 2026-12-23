class_name Population
extends RefCounted
## Haeuser, Beduerfnisse, Dienste, Wasserversorgung und Stimmung.

const N := MapData.SIZE

var w: GameWorld
var water_dirty := true
var _dirty: Array[Building] = []
var _in := {}
var _providers := {}          ## Fraktion -> Array[Building]
var _prov_dirty := {}
var _castella := {}           ## Fraktion -> gespeiste Wasserkastelle
var _fed := {}

func _init(world: GameWorld) -> void:
	w = world

func mark_house(b: Building) -> void:
	if not _in.has(b.id):
		_in[b.id] = true
		_dirty.append(b)

func radius_of(b: Building) -> float:
	var f := w.factions[b.fid]
	var r := 0.0
	if b.def.has("service"):
		r = b.def.service[2] * (1.0 + f.bonus("radius")) * (1.0 + 0.15 * (b.level - 1))
	if b.def.has("water_dist"):
		r = b.def.water_dist * (1.0 + f.bonus("water"))
	if b.def.has("beauty"):
		r = maxf(r, b.def.beauty[1])
	return r

func mark_area(b: Building) -> void:
	_prov_dirty[b.fid] = true
	if b.def.has("water_dist") or b.def.has("water_src"):
		water_dirty = true
	var r := radius_of(b) + 3.0
	var cx := b.cx + b.w * 0.5
	var cz := b.cz + b.d * 0.5
	for h in w.own(b.fid):
		if h.tier > 0:
			var dx := h.cx + 1.5 - cx
			var dz := h.cz + 1.5 - cz
			if dx * dx + dz * dz <= r * r:
				mark_house(h)

func providers(fid: int) -> Array:
	if _prov_dirty.get(fid, true):
		var l := []
		for b in w.own(fid):
			if b.done and (b.def.has("service") or b.def.has("beauty")):
				l.append(b)
		for b in w.dlist:
			if b.fid == fid and b.def.has("beauty"):
				l.append(b)
		_providers[fid] = l
		_prov_dirty[fid] = false
	return _providers.get(fid, [])

func update_services() -> void:
	if water_dirty:
		water_dirty = false
		_water()
	var k := mini(24, _dirty.size())
	for i in k:
		var h := _dirty[i]
		_in.erase(h.id)
		if w.buildings.has(h.id):
			coverage(h)
	if k > 0:
		_dirty = _dirty.slice(k)

func coverage(h: Building) -> void:
	var sv := {}
	var beauty := 0.0
	var hx := h.cx + 1.5
	var hz := h.cz + 1.5
	var f := w.factions[h.fid]
	var rb := 1.0 + f.bonus("radius")
	for b: Building in providers(h.fid):
		var def := b.def
		var dx := b.cx + b.w * 0.5 - hx
		var dz := b.cz + b.d * 0.5 - hz
		var d2 := dx * dx + dz * dz
		if def.has("service") and b.active:
			var r: float = def.service[2] * rb * (1.0 + 0.15 * (b.level - 1))
			if d2 <= r * r:
				var id: String = def.service[0]
				if sv.get(id, 0) < def.service[1]:
					sv[id] = def.service[1]
		if def.has("beauty"):
			var r2: float = def.beauty[1]
			if d2 <= r2 * r2:
				beauty += def.beauty[0] * (1.0 - 0.5 * sqrt(d2) / r2)
	h.sv = sv
	h.beauty = beauty

# ---------------------------------------------------------------- Wasser

func _water() -> void:
	var seen := {}
	var q := PackedInt32Array()
	_castella.clear()
	_fed.clear()
	for b in w.blist:
		if b.done and b.def.has("water_src"):
			for i in w.net.perimeter(b):
				if w.aqua[i] != 0 and not seen.has(i):
					seen[i] = true
					q.append(i)
	var k := 0
	while k < q.size():
		var i := q[k]
		k += 1
		for o: int in [1, N, -1, -N]:
			var j := i + o
			if w.aqua[j] != 0 and not seen.has(j):
				seen[j] = true
				q.append(j)
	for b in w.blist:
		if b.done and b.def.has("water_dist"):
			var fed := false
			for i in w.net.perimeter(b):
				if seen.has(i):
					fed = true
				elif w.occ[i] != 0 and w.buildings[w.occ[i]].def.has("water_src"):
					fed = true
			if fed:
				_fed[b.id] = true
				if not _castella.has(b.fid):
					_castella[b.fid] = []
				_castella[b.fid].append(b)

func is_fed(b: Building) -> bool:
	return _fed.has(b.id)

func fed_cells() -> Dictionary:
	return _fed

func piped(b: Building) -> bool:
	if w.factions[b.fid].free_build:
		return true
	return piped_at(b.fid, b.cx + b.w * 0.5, b.cz + b.d * 0.5)

func piped_at(fid: int, x: float, z: float) -> bool:
	for c: Building in _castella.get(fid, []):
		var r := radius_of(c)
		var dx := c.cx + 1.5 - x
		var dz := c.cz + 1.5 - z
		if dx * dx + dz * dz <= r * r and not c.paused:
			return true
	return false

# ---------------------------------------------------------------- Haeuser

func house_step(b: Building, dt: float) -> void:
	var f := w.factions[b.fid]
	var t := b.tier - 1
	var tr: Dictionary = DB.tiers[t]
	var cap: int = tr.house
	if b.fire > 0.0 or b.ruin:
		if b.pop > 0 and w.n % 25 < 5:
			b.pop -= 1
		return
	if f.ai:
		b.basic = 0.9
		b.comfort = 0.7
		if b.pop < cap:
			b.grow += dt * 0.25
			if b.grow >= 1.0:
				b.grow = 0.0
				b.pop += 1
		return
	var market: bool = b.dist >= 0.0 and b.sv.get("market", 0) > 0
	var sat: Dictionary = f.sat[t]
	if f.free_build:
		b.basic = 1.0
		b.comfort = 1.0
	else:
		var s := 0.0
		var c := 0
		var ba: Dictionary = tr.basic
		for k in ba.services:
			c += 1
			if b.sv.get(k, 0) >= ba.services[k]:
				s += 1.0
		for g in ba.goods:
			c += 1
			if market:
				s += sat.get(g, 0.0)
		b.basic = s / c
		s = 0.0
		c = 0
		ba = tr.comfort
		for k in ba.services:
			c += 1
			if b.sv.get(k, 0) >= ba.services[k]:
				s += 1.0
		for g in ba.goods:
			c += 1
			if market:
				s += sat.get(g, 0.0)
		b.comfort = s / c
	var hp: float = f.happy[t]
	var target := cap * (0.30 + 0.70 * b.basic)
	if b.basic > 0.96:
		target = cap
	if hp < 24.0:
		target *= 0.55
	if b.dist < 0.0 and b.link < 0:
		target = minf(target, cap * 0.25)
	if b.pop < int(target + 0.01):
		b.grow += dt * (0.16 + hp * 0.0022) * (1.0 + 0.12 * t)
		if b.grow >= 1.0:
			b.grow -= 1.0
			b.pop += 1
	elif b.pop > ceili(target):
		b.grow -= dt * 0.16
		if b.grow <= -1.0:
			b.grow += 1.0
			b.pop -= 1
	b.can_up = t < 4 and b.pop >= cap and b.basic > 0.96 and b.comfort >= 0.60 and hp > 45.0
	if b.can_up and f.auto_up[t] and (w.n / 5 + b.id) % 4 == 0:
		if w.upgrade_err(f, b) == "":
			f.pay(w.upgrade_cost(f, b))
			w.upgrade(b)

# ---------------------------------------------------------------- Fraktion

func faction_step(f: Faction, dt: float) -> void:
	var a := w.eco.agg(f.id)
	if a.is_empty():
		return
	if f.ai:
		for t in 5:
			f.happy[t] = lerpf(f.happy[t], 66.0 - f.war_weary, 0.02)
		return
	# Verbrauch
	var need := {}
	for t in 5:
		if a.served[t] <= 0:
			continue
		var tr: Dictionary = DB.tiers[t]
		for part in ["basic", "comfort"]:
			var gs: Dictionary = tr[part].goods
			for g in gs:
				need[g] = need.get(g, 0.0) + a.served[t] * gs[g] / 6000.0 * dt
	var got := {}
	for g in need:
		var have: float = f.stock.get(g, 0.0)
		var r := 1.0 if f.free_build else clampf(have / need[g], 0.0, 1.0)
		got[g] = r
		if not f.free_build:
			f.stock[g] = maxf(0.0, have - need[g])
			f.used[g] = f.used.get(g, 0.0) + need[g] * r
	for t in 5:
		if a.served[t] <= 0:
			continue
		var tr: Dictionary = DB.tiers[t]
		var s: Dictionary = f.sat[t]
		for part in ["basic", "comfort"]:
			for g in tr[part].goods:
				var o: float = s.get(g, 0.0)
				s[g] = clampf(o + clampf(got[g] - o, -0.02, 0.12) * dt, 0.0, 1.0)
	# Stimmung
	f.shock = maxf(0.0, f.shock - dt * 0.06)
	f.war_weary = maxf(0.0, f.war_weary - dt * 0.02)
	f.fest = maxf(0.0, f.fest - dt)
	f.fest_wait = maxf(0.0, f.fest_wait - dt)
	for t in 5:
		if a.pop[t] <= 0:
			f.happy[t] = lerpf(f.happy[t], 58.0, 0.05)
			f.mood[t] = {}
			continue
		var p: float = a.pop[t]
		var idle: float = clampf(1.0 - a.need[t] / p, 0.0, 1.0) if p > 24 else 0.0
		var m := {"base": 20.0, "basic": 42.0 * a.basic[t] / p, "comfort": 22.0 * a.comfort[t] / p, "tax": float(DB.tax_mood[f.tax[t]]),
			"beauty": minf(10.0, a.beauty[t] / p), "glory": minf(16.0, a.happy), "idle": -clampf((idle - 0.4) * 18.0, 0.0, 8.0),
			"fest": 10.0 if f.fest > 0.0 else 0.0, "events": -f.shock - f.war_weary}
		f.mood[t] = m
		var goal := 0.0
		for k in m:
			goal += m[k]
		goal = clampf(goal, 0.0, 100.0)
		f.happy[t] += (goal - f.happy[t]) * 0.03 * dt
	# Freischaltungen
	if (w.n / 5) % 2 == 0:
		_unlock(f)

func _unlock(f: Faction) -> void:
	var peak: Array = f.brain.get("peak", [0, 0, 0, 0, 0])
	for t in 5:
		if f.pop[t] > peak[t]:
			peak[t] = f.pop[t]
	f.brain["peak"] = peak
	var fresh := []
	for id in DB.build_ids:
		if f.unlocked.has(id):
			continue
		var d: Dictionary = DB.buildings[id]
		if peak[d.ut - 1] >= d.un:
			f.unlocked[id] = true
			fresh.append(id)
	if fresh.size() > 0 and w.time > 2.0:
		w.note.emit(f.id, "unlock", "n.unlocked", {"list": fresh}, Vector2.ZERO)
