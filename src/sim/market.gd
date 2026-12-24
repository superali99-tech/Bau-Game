class_name Market
extends RefCounted
## Dynamische Warenpreise, fremde Kaufleute, Werft, Handelsschiffe und Soforthandel.

const SELL_CUT := 0.72        ## Kaufleute zahlen unter Marktpreis
const BUY_CUT := 1.28
const SAIL := 150.0           ## Anfahrt fremder Kaufleute in Sekunden
const CITY_BUY := 1.42        ## Aufschlag gesuchter Waren in einer Stadt
const CITY_SELL := 0.64       ## Abschlag bei Ueberschuss

var w: GameWorld
var mult := {}                ## Ware -> aktueller Preisfaktor
var trend := {}               ## Ware -> Faktor, dem der Preis zustrebt
var hist := {}                ## Ware -> letzte Faktoren (alle 20 s)
var local := {}               ## "stadt/ware" -> Saettigung
var _t := 0.0
var _h := 0.0
var _news := 150.0

func _init(world: GameWorld) -> void:
	w = world

func setup() -> void:
	for g in DB.good_ids:
		var m := w.rng.randf_range(0.90, 1.10)
		mult[g] = m
		trend[g] = m
		hist[g] = [m]

func depth(g: String) -> float:
	return clampf(1000.0 / DB.price(g), 14.0, 220.0)

func price(g: String) -> float:
	return DB.price(g) * mult.get(g, 1.0)

func has_center(f: Faction) -> bool:
	return w.count(f.id, "trade_center", true) > 0

func sell_price(f: Faction, g: String) -> float:
	return price(g) * SELL_CUT * (1.0 + f.bonus("sell")) * (1.12 if f.brain.get("tc", false) else 1.0)

func buy_price(f: Faction, g: String) -> float:
	return price(g) * BUY_CUT * (1.0 + f.bonus("buy")) * (0.93 if f.brain.get("tc", false) else 1.0)

func city_factor(city: String, g: String) -> float:
	var c: Dictionary = DB.cities[city]
	var k := 1.0
	if g in c.buy:
		k = CITY_BUY
	elif g in c.sell:
		k = CITY_SELL
	return k * (1.0 + local.get(city + "/" + g, 0.0))

func city_price(city: String, g: String) -> float:
	return price(g) * city_factor(city, g)

## Preis nach Menge verschieben; q > 0 = Verkauf an den Markt.
func shift(g: String, q: float) -> void:
	mult[g] = clampf(mult.get(g, 1.0) * Det.exp(-q / (2.0 * depth(g))), 0.30, 3.2)

func step(dt: float) -> void:
	_t += dt
	_h += dt
	_news -= dt
	_shipyards(dt)
	var k := dt * 0.0055
	for g in DB.good_ids:
		mult[g] += (trend[g] * _season(g) - mult[g]) * k
	for l: String in local.keys():
		local[l] *= 1.0 - dt * 0.004
		if absf(local[l]) < 0.004:
			local.erase(l)
	if _t >= 45.0:
		_t = 0.0
		for g in DB.good_ids:
			trend[g] = clampf(trend[g] + (1.0 - trend[g]) * 0.10 + w.rng.randf_range(-0.07, 0.07), 0.6, 1.6)
	if _h >= 20.0:
		_h = 0.0
		for g in DB.good_ids:
			var a: Array = hist[g]
			a.append(mult[g])
			if a.size() > 90:
				a.pop_front()
	if _news <= 0.0:
		_news = w.rng.randf_range(160.0, 340.0)
		var g: String = DB.good_ids[w.rng.randi() % DB.good_ids.size()]
		var up := w.rng.randf() < 0.5
		trend[g] = clampf(trend[g] * (1.45 if up else 0.68), 0.5, 1.9)
		w.note.emit(-1, "trade", "n.price_up" if up else "n.price_down", {"g": "g." + g}, Vector2.ZERO)

func _season(g: String) -> float:
	var s := w.season()
	if s > 2.9 and g in ["grain", "vegetables", "flour", "bread", "wood", "charcoal", "wool"]:
		return 1.18
	if s > 1.0 and s < 2.4 and g in ["grain", "vegetables", "figs", "olives", "grapes"]:
		return 0.90
	return 1.0

# ---------------------------------------------------------------- je Statthalter

func faction_step(f: Faction, dt: float) -> void:
	if f.ai:
		return
	if (w.n / 5) % 10 == 0:
		f.brain["tc"] = has_center(f)
		f.brain["light"] = w.count(f.id, "lighthouse", true) > 0
	var harbor := main_harbor(f)
	if harbor:
		f.visit -= dt * (1.6 if f.brain.get("tc", false) else 1.0)
		if f.visit <= 0.0:
			f.visit = w.rng.randf_range(85.0, 125.0)
			var cs := DB.cities.keys()
			var v := {"id": w.next_id, "city": cs[w.rng.randi() % cs.size()], "t0": w.time, "arrive": w.time + SAIL, "leave": w.time + SAIL + 20.0, "hb": harbor.id, "done": false}
			w.next_id += 1
			f.visits.append(v)
			w.visit_started.emit(f.id, v)
	for v: Dictionary in f.visits:
		if not v.done and w.time >= v.arrive:
			v.done = true
			_trade_visit(f, v)
	if f.visits.size() > 0 and w.time > f.visits[0].leave + 170.0:
		f.visits.pop_front()
	for r: Dictionary in f.routes:
		_route_step(f, r, dt)

func main_harbor(f: Faction) -> Building:
	for h: Building in w.hubs.get(f.id, []):
		if h.type == "harbor" and h.fire <= 0.0:
			return h
	return null

func _trade_visit(f: Faction, v: Dictionary) -> void:
	var lot := 40.0 if f.brain.get("tc", false) else 26.0
	var earned := 0.0
	var spent := 0.0
	var list := {}
	for g: String in f.rules:
		var r: Array = f.rules[g]
		var have := f.amount(g)
		if int(r[0]) == 1 and have > r[1]:
			var q := minf(floorf(have - r[1]), lot)
			if q >= 1.0:
				earned += _sell(f, g, q, sell_price(f, g))
				list[g] = -q
		elif int(r[0]) == 2 and have < r[1]:
			var q := minf(ceilf(r[1] - have), lot)
			var p := buy_price(f, g)
			q = minf(q, floorf(maxf(f.money, 0.0) / p))
			q = minf(q, floorf(f.capacity - have))
			if q >= 1.0:
				spent += _buy(f, g, q, p)
				list[g] = q
	v["list"] = list
	v["sum"] = earned - spent
	f.trade_flow += earned - spent
	if not list.is_empty():
		w.note.emit(f.id, "trade", "n.visit", {"city": "city." + v.city, "sum": roundf(earned - spent), "goods": list}, Vector2.ZERO)
	elif f.rules.is_empty() and f.brain.get("hint_trade", 0) < 2:
		f.brain["hint_trade"] = f.brain.get("hint_trade", 0) + 1
		w.note.emit(f.id, "trade", "n.visit_none", {"city": "city." + v.city}, Vector2.ZERO)

func _sell(f: Faction, g: String, q: float, p: float) -> float:
	var before: float = mult[g]
	shift(g, q)
	var avg: float = p * (1.0 + mult[g] / before) * 0.5
	f.stock[g] = f.amount(g) - q
	f.used[g] = f.used.get(g, 0.0) + q
	f.money += avg * q
	w.story.on_event("sold", f.id, g, q)
	return avg * q

func _buy(f: Faction, g: String, q: float, p: float) -> float:
	var before: float = mult[g]
	shift(g, -q)
	var avg: float = p * (1.0 + mult[g] / before) * 0.5
	f.add(g, q)
	f.made[g] = f.made.get(g, 0.0) + q
	f.money -= avg * q
	return avg * q

# ---------------------------------------------------------------- Werft

func ship_unlocked(f: Faction, type: String) -> bool:
	var u: Array = DB.units[type].unlock
	return f.all_unlocked or f.brain.get("peak", [0, 0, 0, 0, 0])[int(u[0]) - 1] >= int(u[1])

## "" = Schiff darf gebaut werden, sonst Textschluessel.
func ship_err(f: Faction, b: Building, type: String) -> String:
	if b == null or b.fid != f.id or not b.done or b.fire > 0.0 or b.ruin or not (type in b.def.get("ships", [])):
		return "err.unknown"
	if not ship_unlocked(f, type):
		return "err.locked"
	if b.queue.size() >= 5:
		return "err.queue"
	if not f.can_pay(DB.units[type].cost):
		return "err.cost"
	var p: Array = DB.units[type].pop
	if not f.free_build and f.pop[p[0] - 1] < p[1] + 4:
		return "err.nopop"
	return ""

## Mannschaft aus den Haeusern einer Stufe anheuern.
func _crew(f: Faction, tier: int, count: int) -> void:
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

func _shipyards(dt: float) -> void:
	for b in w.blist:
		if b.queue.is_empty() or not b.done:
			continue
		var q: Array = b.queue[0]
		q[1] -= dt
		if q[1] <= 0.0:
			b.queue.pop_front()
			add_ship(w.factions[b.fid], q[0])
			w.note.emit(b.fid, "trade", "n.shipready", {"u": "u." + q[0]}, b.center())
			w.story.on_event("ship", b.fid, q[0])
			w.building_changed.emit(b)

## Unterhalt der Handelsflotte je Minute.
func upkeep(f: Faction) -> float:
	var u := 0.0
	for r: Dictionary in f.routes:
		u += DB.units[r.type].up
	return u

# ---------------------------------------------------------------- Routen

func add_ship(f: Faction, type: String) -> void:
	f.routes.append({"id": w.next_id, "type": type, "city": "", "sell": [], "buy": [], "state": 0, "t": 0.0, "len": 12.0, "cargo": {}, "profit": 0.0, "last": 0.0, "trips": 0, "earned": 0.0})
	w.next_id += 1

func travel_time(f: Faction, type: String, city: String) -> float:
	var sp: float = DB.units[type].speed * (1.0 + f.bonus("ship")) * (1.1 if f.brain.get("light", false) else 1.0)
	return DB.cities[city].dist * 1.9 / sp

func _route_step(f: Faction, r: Dictionary, dt: float) -> void:
	if r.city == "" and int(r.state) == 0:
		return
	r.t += dt
	if r.t < r.len:
		return
	r.t = 0.0
	var hold: float = DB.units[r.type].hold
	match int(r.state):
		0: # laden
			var room := hold
			for e: Array in r.sell:
				var q := minf(minf(floorf(f.amount(e[0])), e[1]), room)
				if q > 0.0:
					f.stock[e[0]] -= q
					f.used[e[0]] = f.used.get(e[0], 0.0) + q
					r.cargo[e[0]] = r.cargo.get(e[0], 0.0) + q
					room -= q
			if room >= hold and r.buy.is_empty():
				r.len = 10.0
				return
			r.state = 1
			r.len = travel_time(f, r.type, r.city)
			r.earned = 0.0
		1: # in der fremden Stadt handeln
			if _lost(f, r):
				return
			var sum := 0.0
			for g: String in r.cargo.keys():
				var q: float = r.cargo[g]
				var p := city_price(r.city, g) * (1.0 + f.bonus("sell"))
				local[r.city + "/" + g] = clampf(local.get(r.city + "/" + g, 0.0) - q / depth(g) * 0.35, -0.6, 0.6)
				shift(g, q * 0.35)
				sum += p * q
				w.story.on_event("sold", f.id, g, q)
			r.cargo = {}
			var room := hold
			var purse := f.money + sum
			for e: Array in r.buy:
				var p: float = city_price(r.city, e[0]) * (1.0 + f.bonus("buy"))
				var q := minf(minf(e[1], room), floorf(maxf(purse, 0.0) / p))
				q = minf(q, maxf(0.0, floorf(f.capacity - f.amount(e[0]))))
				if q > 0.0:
					r.cargo[e[0]] = q
					room -= q
					purse -= p * q
					sum -= p * q
					local[r.city + "/" + e[0]] = clampf(local.get(r.city + "/" + e[0], 0.0) + q / depth(e[0]) * 0.35, -0.6, 0.6)
					shift(e[0], -q * 0.35)
			r.earned = sum
			r.state = 2
			r.len = 14.0
		2:
			r.state = 3
			r.len = travel_time(f, r.type, r.city)
		3: # zurueck im Heimathafen
			if _lost(f, r):
				return
			for g: String in r.cargo:
				f.add(g, r.cargo[g])
				f.made[g] = f.made.get(g, 0.0) + r.cargo[g]
			r.cargo = {}
			f.money += r.earned
			f.trade_flow += r.earned
			r.profit += r.earned
			r.last = r.earned
			r.trips += 1
			r.state = 0
			r.len = 12.0
			w.note.emit(f.id, "trade", "n.route", {"city": "city." + r.city, "sum": roundf(r.earned)}, Vector2.ZERO)
			w.story.on_event("route", f.id, r.city)

## Im Sturm kann ein Schiff untergehen; ein Leuchtturm schuetzt davor.
func _lost(f: Faction, r: Dictionary) -> bool:
	if w.weather.storm <= 0.5 or f.brain.get("light", false) or w.rng.randf() >= 0.10:
		return false
	w.note.emit(f.id, "alert", "n.shiplost", {"city": "city." + r.city}, Vector2.ZERO)
	f.routes.erase(r)
	return true

## Position einer Route: Anteil 0..1 zwischen Hafen (0) und fremder Stadt (1).
static func route_progress(r: Dictionary) -> float:
	match int(r.state):
		1: return clampf(r.t / r.len, 0.0, 1.0)
		2: return 1.0
		3: return 1.0 - clampf(r.t / r.len, 0.0, 1.0)
	return 0.0

# ---------------------------------------------------------------- Befehle

func command(f: Faction, c: Dictionary) -> String:
	match c.do:
		"rule":
			if not DB.goods.has(c.good):
				return "err.unknown"
			if int(c.mode) == 0:
				f.rules.erase(c.good)
			else:
				f.rules[c.good] = [clampi(c.mode, 1, 2), clampf(c.limit, 0.0, 9999.0)]
			return ""
		"buy_now":
			if main_harbor(f) == null:
				return "err.noharbor"
			var g: String = c.good
			var p := buy_price(f, g) * 1.35
			var q := minf(clampf(c.amount, 1.0, 100.0), floorf(f.capacity - f.amount(g)))
			if q < 1.0:
				return "err.storefull"
			if f.money < p * q:
				return "err.cost"
			f.trade_flow -= _buy(f, g, q, p)
			return ""
		"sell_now":
			if main_harbor(f) == null:
				return "err.noharbor"
			var g: String = c.good
			var q := minf(clampf(c.amount, 1.0, 100.0), floorf(f.amount(g)))
			if q < 1.0:
				return "err.cost"
			f.trade_flow += _sell(f, g, q, sell_price(f, g) * 0.75)
			return ""
		"ship_build":
			var b: Building = w.buildings.get(c.b)
			var e := ship_err(f, b, c.type)
			if e != "":
				return e
			var u: Dictionary = DB.units[c.type]
			f.pay(u.cost)
			if not f.free_build:
				_crew(f, u.pop[0], u.pop[1])
			var t: float = 4.0 if f.free_build else u.time
			b.queue.append([c.type, t, t])
			w.building_changed.emit(b)
			return ""
		"ship_cancel":
			var b: Building = w.buildings.get(c.b)
			if b == null or b.fid != f.id or b.queue.is_empty():
				return "err.unknown"
			f.refund(DB.units[b.queue.pop_back()[0]].cost, 1.0)
			w.building_changed.emit(b)
			return ""
		"route":
			for r: Dictionary in f.routes:
				if r.id == c.id:
					if c.city != "" and not DB.cities.has(c.city):
						return "err.unknown"
					r.sell = c.get("sell", [])
					r.buy = c.get("buy", [])
					if int(r.state) == 0:
						r.city = c.city
						r.t = 0.0
						r.len = 6.0
					elif r.city != c.city:
						return "err.atsea"
					return ""
			return "err.unknown"
		"route_del":
			for r: Dictionary in f.routes:
				if r.id == c.id:
					f.refund(DB.units[r.type].cost, 0.4)
					f.routes.erase(r)
					return ""
			return "err.unknown"
	return "err.unknown"

func save() -> Dictionary:
	return {"mult": mult, "trend": trend, "hist": hist, "local": local, "t": _t, "h": _h, "news": _news}

func restore(o: Dictionary) -> void:
	mult = o.mult
	trend = o.trend
	hist = o.hist
	local = o.local
	_t = o.t
	_h = o.h
	_news = o.news
