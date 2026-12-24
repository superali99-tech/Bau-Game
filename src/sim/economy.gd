class_name Economy
extends RefCounted
## Produktion, Warenkarren, Arbeitskraefte, Unterhalt und Steuern.

const N := MapData.SIZE
const LEVEL_OUT := [0.0, 1.0, 1.5, 2.1]
const LEVEL_WORK := [0.0, 1.0, 1.25, 1.55]
const LEVEL_UP := [0.0, 1.0, 1.4, 1.9]
const LEVEL_STORE := [0.0, 1.0, 1.5, 2.0]
const CART_SPEED := 4.2
const CART_LOAD := 10.0
const DEPOSITS := ["stone", "clay", "iron", "copper", "tin", "gold", "marble"]

var w: GameWorld
var _agg := []            ## je Fraktion Summen aus recount()

func _init(world: GameWorld) -> void:
	w = world

func mark_capacity(_fid: int) -> void:
	pass

## Standortguete neu bestimmen.
func refresh_site(b: Building) -> void:
	var def := b.def
	if def.get("crop", false) or def.get("pasture", false):
		var s := 0.0
		for z in range(b.cz, b.cz + b.d):
			for x in range(b.cx, b.cx + b.w):
				s += w.map.fertility[z * N + x]
		s /= 255.0 * b.w * b.d
		b.site = 0.55 + 0.75 * s if def.get("crop", false) else 0.80 + 0.30 * s
	elif def.has("forest"):
		b.site = forest_quality(b.cx + b.w / 2, b.cz + b.d / 2, int(def.forest))
	elif def.place in DEPOSITS:
		b.site = 1.0
		for z in range(b.cz, b.cz + b.d):
			for x in range(b.cx, b.cx + b.w):
				var dp: Variant = w.map.deposit_at.get(z * N + x)
				if dp != null:
					b.site = 0.85 + 0.15 * float(dp.get("rich", 1))
	else:
		b.site = 1.0

func forest_quality(cx: int, cz: int, r: int) -> float:
	var c := 0
	for z in range(cz - r, cz + r + 1):
		for x in range(cx - r, cx + r + 1):
			var i := z * N + x
			if w.map.veg[i] != 0 and w.bare[i] == 0 and w.map.forest[i] > 40:
				c += 1
	return clampf(c / 70.0, 0.10, 1.15)

func site_preview(def: Dictionary, cx: int, cz: int, ww: int, d: int) -> float:
	if def.get("crop", false) or def.get("pasture", false):
		var s := 0.0
		for z in range(cz, cz + d):
			for x in range(cx, cx + ww):
				s += w.map.fertility[z * N + x]
		s /= 255.0 * ww * d
		return 0.55 + 0.75 * s if def.get("crop", false) else 0.80 + 0.30 * s
	if def.has("forest"):
		return forest_quality(cx + ww / 2, cz + d / 2, int(def.forest))
	return -1.0

func season_yield(f: Faction) -> float:
	var s := w.season()
	# Fruehling, Sommer, Herbst, Winter mit weichen Uebergaengen
	var k := [1.0, 1.15, 1.10, minf(1.0, 0.55 + f.bonus("winter"))]
	var i := int(s) % 4
	return lerpf(k[i], k[(i + 1) % 4], smoothstep(0.75, 1.0, s - floorf(s)))

func prod_bonus(f: Faction, def: Dictionary) -> float:
	if def.get("crop", false):
		return 1.0 + f.bonus("farm")
	if def.get("pasture", false):
		return 1.0 + f.bonus("pasture")
	if def.place in DEPOSITS:
		return 1.0 + f.bonus("mine")
	if def.cat == "food":
		return 1.0 + f.bonus("food")
	return 1.0 + f.bonus("craft")

func mood_factor(f: Faction, t: int) -> float:
	var h: float = f.happy[t]
	if h < 38.0:
		return lerpf(0.45, 1.0, h / 38.0)
	return 1.0 + maxf(0.0, h - 72.0) / 28.0 * 0.12

func step(b: Building, dt: float) -> void:
	var def := b.def
	var f := w.factions[b.fid]
	if b.fire > 0.0:
		b.eff = 0.0
		b.why = "why.fire"
		_set_active(b, false)
		return
	if f.ai:
		b.eff = b.site
		b.active = true
		return
	if def.has("forest") and (w.n / 5 + b.id) % 45 == 0:
		refresh_site(b)
	var wt: int = def.wt
	var staff: float = f.ratio[wt - 1] if wt > 0 else 1.0
	if def.has("service") or def.has("water_dist"):
		_service_state(b, f, staff)
	if def.time <= 0.0:
		b.eff = staff
		return
	_cart(b, f, dt)
	if b.paused:
		b.eff = 0.0
		b.why = "why.paused"
		return
	var e: float = staff * b.site * LEVEL_OUT[b.level] * prod_bonus(f, def)
	if def.get("crop", false):
		e *= season_yield(f)
	if wt > 0:
		e *= mood_factor(f, wt - 1)
	if f.money < 0.0 and not f.free_build:
		e *= 0.7
	b.eff = e
	var full := true
	var cyc := 0
	for g in def.out:
		if g == "money":
			full = false
		elif b.out.get(g, 0.0) < maxf(5.0, def.out[g] * 4.0) * b.level:
			full = false
		cyc += 1
	if full:
		b.eff = 0.0
		if b.dist < 0.0:
			b.why = "why.road"
		else:
			b.why = "why.store"
		return
	for g in def.in:
		if b.inv.get(g, 0.0) + 0.001 < def.in[g]:
			b.why = "why.road" if b.dist < 0.0 else "why.input." + g
			b.eff = 0.0
			return
	b.why = "why.staff" if staff < 0.55 else ""
	b.t += dt * e
	if b.t < def.time:
		return
	b.t -= def.time
	for g in def.in:
		b.inv[g] = b.inv.get(g, 0.0) - def.in[g]
	for g in def.out:
		var v: float = def.out[g]
		if g == "money":
			f.money += v
			f.trade_flow += v
		else:
			b.out[g] = b.out.get(g, 0.0) + v
			f.made[g] = f.made.get(g, 0.0) + v
	b.made += 1.0

func _service_state(b: Building, f: Faction, staff: float) -> void:
	var def := b.def
	var ok := not b.paused and b.dist >= 0.0
	if def.has("water_dist"):
		ok = not b.paused and w.ppl.is_fed(b)
	b.why = "" if ok else ("why.paused" if b.paused else ("why.aqueduct" if def.has("water_dist") else "why.road"))
	if ok and def.get("piped", false) and not w.ppl.piped(b):
		ok = false
		b.why = "why.water"
	if ok and staff < (0.38 if b.active else 0.55):
		ok = false
		b.why = "why.staff"
	_set_active(b, ok)

func _set_active(b: Building, on: bool) -> void:
	if b.active != on:
		b.active = on
		if b.def.has("service"):
			w.ppl.mark_area(b)
		if b.def.has("water_dist"):
			w.ppl.mark_area(b)

func cart_speed(f: Faction) -> float:
	return CART_SPEED * (1.0 + f.bonus("cart"))

func _cart(b: Building, f: Faction, dt: float) -> void:
	var def := b.def
	match b.cart:
		0:
			if b.dist < 0.0:
				return
			var amount := 0.0
			for g in b.out:
				if f.stock.get(g, 0.0) < f.capacity - 0.5:
					amount += floorf(b.out[g])
			var want := false
			for g in def.in:
				if b.inv.get(g, 0.0) < def.in[g] * 2.0 * b.level + 1.0 and f.stock.get(g, 0.0) >= 1.0:
					want = true
			if amount >= 3.0 or want or (amount >= 1.0 and (w.n / 5 + b.id) % 12 == 0):
				b.load = {}
				var room := CART_LOAD
				for g in b.out:
					var v := minf(floorf(b.out[g]), room)
					if v > 0.0:
						b.load[g] = v
						b.out[g] -= v
						room -= v
				b.cart = 1
				b.cart_t = 0.0
				b.cart_len = maxf(b.dist * MapData.CELL, 5.0) / cart_speed(f)
		1:
			b.cart_t += dt
			if b.cart_t >= b.cart_len:
				for g in b.load:
					var rest: float = b.load[g] - f.add(g, b.load[g])
					if rest > 0.0:
						b.out[g] = b.out.get(g, 0.0) + rest
				b.load = {}
				var room := CART_LOAD
				for g in def.in:
					var v := minf(minf(floorf(f.stock.get(g, 0.0)), ceilf(def.in[g] * 6.0 * b.level - b.inv.get(g, 0.0))), room)
					if v > 0.0:
						f.stock[g] -= v
						f.used[g] = f.used.get(g, 0.0) + v
						b.load[g] = v
						room -= v
				b.cart = 2
				b.cart_t = 0.0
		2:
			b.cart_t += dt
			if b.cart_t >= b.cart_len:
				for g in b.load:
					b.inv[g] = b.inv.get(g, 0.0) + b.load[g]
				b.load = {}
				b.cart = 0

## Summen je Fraktion: Bevoelkerung, Bedarf an Arbeit, Unterhalt, Lagerraum, Ruhm.
func recount() -> void:
	var c := w.factions.size()
	_agg.resize(c)
	for i in c:
		_agg[i] = {"pop": [0, 0, 0, 0, 0], "max": [0, 0, 0, 0, 0], "houses": [0, 0, 0, 0, 0], "need": [0.0, 0.0, 0.0, 0.0, 0.0], "up": 0.0, "store": 0.0,
			"fame": 0.0, "basic": [0.0, 0.0, 0.0, 0.0, 0.0], "comfort": [0.0, 0.0, 0.0, 0.0, 0.0], "beauty": [0.0, 0.0, 0.0, 0.0, 0.0],
			"served": [0, 0, 0, 0, 0], "happy": 0.0, "tax": 0.0, "research": 0.0, "prod": {}}
	for b in w.blist:
		if not b.done:
			continue
		var a: Dictionary = _agg[b.fid]
		var def := b.def
		if b.tier > 0:
			var t := b.tier - 1
			a.pop[t] += b.pop
			a.max[t] += DB.tiers[t].house
			a.houses[t] += 1
			a.basic[t] += b.basic * b.pop
			a.comfort[t] += b.comfort * b.pop
			a.beauty[t] += minf(b.beauty, 12.0) * b.pop
			if b.dist >= 0.0 and b.sv.get("market", 0) > 0:
				a.served[t] += b.pop
			continue
		if b.ruin:
			continue
		var k: float = 0.35 if b.paused else LEVEL_UP[b.level]
		a.up += def.up * k
		if def.wt > 0 and not b.paused:
			a.need[def.wt - 1] += def.wn * LEVEL_WORK[b.level]
		if def.has("store"):
			a.store += (def.store + w.factions[b.fid].bonus("store")) * LEVEL_STORE[b.level]
		if def.has("fame"):
			a.fame += def.fame
		if def.has("happy") and b.active:
			a.happy += def.happy
		elif def.has("happy") and not def.has("service"):
			a.happy += def.happy
		if def.has("tax_bonus"):
			a.tax += def.tax_bonus
		if def.has("research") and (b.active or def.time > 0.0):
			a.research += def.research * (b.eff if def.time > 0.0 else 1.0)
		if def.time > 0.0:
			a.prod[b.type] = a.prod.get(b.type, 0.0) + LEVEL_OUT[b.level] * b.site

func agg(fid: int) -> Dictionary:
	return _agg[fid] if fid < _agg.size() else {}

## Steuereinnahmen eines Standes je Minute; schlecht versorgte Haeuser zahlen weniger.
func tax_income(f: Faction, t: int) -> float:
	var a := agg(f.id)
	if a.is_empty() or a.pop[t] <= 0:
		return 0.0
	return a.pop[t] * DB.tiers[t].tax * DB.tax_steps[f.tax[t]] * (0.55 + 0.45 * a.basic[t] / a.pop[t]) * (1.0 + f.bonus("tax") + a.tax)

func faction_step(f: Faction, dt: float) -> void:
	if _agg.size() != w.factions.size():
		recount()
	var a: Dictionary = _agg[f.id]
	for t in 5:
		f.pop[t] = a.pop[t]
		f.pop_max[t] = a.max[t]
		f.houses[t] = a.houses[t]
		f.need[t] = int(a.need[t])
		var avail: float = maxf(0.0, a.pop[t])
		var r := 1.0
		if a.need[t] > 0.0:
			r = clampf(avail / a.need[t], 0.0, 1.0)
		if f.free_build:
			r = 1.0
		f.ratio[t] = lerpf(f.ratio[t], r, 0.25)
	f.capacity = maxf(40.0, a.store)
	if f.free_build:
		f.capacity = 9999.0
	# Steuern
	var inc := 0.0
	for t in 5:
		inc += tax_income(f, t)
	inc += w.dip.trade_income(f)
	var up: float = a.up + w.market.upkeep(f)
	if f.ai:
		inc = inc * w.ai.income_factor(f) + 40.0
	f.income = inc
	f.expense = up
	if not f.free_build:
		f.money += (inc - up) * dt / 60.0
	f.trade_flow *= 1.0 - dt / 90.0
	# Statistik: geglaettete Mengen je Minute
	if w.n % 150 == f.id % 5:
		pass
	var target: float = a.fame * (1.0 + f.bonus("fame")) + (a.pop[0] + a.pop[1] * 1.5 + a.pop[2] * 2.0 + a.pop[3] * 3.0 + a.pop[4] * 5.0) / 20.0 + f.fame_extra
	f.fame = lerpf(f.fame, target, 0.05)
	if f.ai:
		_ai_goods(f, a, dt)
	_stats(f, dt)

func _ai_goods(f: Faction, a: Dictionary, dt: float) -> void:
	for type: String in a.prod:
		var def: Dictionary = DB.buildings[type]
		for g in def.out:
			if g != "money":
				f.add(g, def.out[g] * a.prod[type] * dt / def.time * 0.55)

func _stats(f: Faction, dt: float) -> void:
	# made/used laufen als Rohsummen und werden einmal je 20 s in Raten umgerechnet
	var k: float = f.brain.get("st", 0.0) + dt
	if k >= 20.0:
		var rate := {}
		for g in DB.good_ids:
			var m: float = f.made.get(g, 0.0)
			var u: float = f.used.get(g, 0.0)
			if m > 0.0 or u > 0.0 or f.flow.has(g):
				var old: Array = f.flow.get(g, [0.0, 0.0])
				var a0 := lerpf(old[0], m * 60.0 / k, 0.45)
				var b0 := lerpf(old[1], u * 60.0 / k, 0.45)
				if a0 > 0.005 or b0 > 0.005:
					rate[g] = [a0, b0]
		f.flow = rate
		f.made = {}
		f.used = {}
		k = 0.0
		if not f.ai or w.n % 300 < 100:
			f.hist.append([w.time, f.money, f.total_pop(), f.income - f.expense, f.fame, f.avg_happy()])
			if f.hist.size() > 360:
				# aeltere Haelfte ausduennen
				var h := []
				for i in f.hist.size():
					if i >= 180 or i % 2 == 0:
						h.append(f.hist[i])
				f.hist = h
	f.brain["st"] = k

## Laufende Kosten eines Gebaeudes je Minute.
func upkeep_of(b: Building) -> float:
	return b.def.up * (0.35 if b.paused else LEVEL_UP[b.level])

func workers_of(b: Building) -> int:
	return int(b.def.wn * LEVEL_WORK[b.level])

## Erwarteter Ausstoss je Minute bei aktueller Leistung.
func rate_of(b: Building, g: String) -> float:
	return b.def.out.get(g, 0.0) * 60.0 / b.def.time * b.eff if b.def.time > 0.0 else 0.0
