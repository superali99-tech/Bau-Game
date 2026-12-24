class_name Events
extends RefCounted
## Wetter, Braende, Seuchen, Auftraege aus Rom und Feste.

const WEATHER := {
	"clear": {"cloud": 0.35, "rain": 0.0, "snow": 0.0, "fog": 0.0, "storm": 0.0, "wind": 0.35},
	"cloudy": {"cloud": 0.72, "rain": 0.0, "snow": 0.0, "fog": 0.05, "storm": 0.0, "wind": 0.55},
	"rain": {"cloud": 0.92, "rain": 0.65, "snow": 0.0, "fog": 0.12, "storm": 0.0, "wind": 0.7},
	"storm": {"cloud": 1.0, "rain": 1.0, "snow": 0.0, "fog": 0.18, "storm": 1.0, "wind": 1.25},
	"fog": {"cloud": 0.6, "rain": 0.0, "snow": 0.0, "fog": 0.55, "storm": 0.0, "wind": 0.15},
	"snow": {"cloud": 0.9, "rain": 0.0, "snow": 0.75, "fog": 0.12, "storm": 0.0, "wind": 0.4},
}
# Gewichte je Jahreszeit
const ODDS := [
	{"clear": 50, "cloudy": 25, "rain": 18, "storm": 3, "fog": 4},
	{"clear": 72, "cloudy": 18, "rain": 5, "storm": 4, "fog": 1},
	{"clear": 38, "cloudy": 26, "rain": 22, "storm": 7, "fog": 7},
	{"clear": 26, "cloudy": 26, "rain": 14, "storm": 5, "fog": 7, "snow": 22},
]
const RANKS := [0, 40, 120, 260, 480, 800, 1300, 2000]

var w: GameWorld
var _burn: Array[Building] = []

func _init(world: GameWorld) -> void:
	w = world

func setup() -> void:
	set_weather("clear", 150.0)

func set_weather(kind: String, dur: float) -> void:
	w.weather_kind = kind
	w.weather = WEATHER[kind].duplicate()
	w.weather_t = dur

func step(dt: float) -> void:
	w.weather_t -= dt
	if w.weather_t <= 0.0:
		var o: Dictionary = ODDS[int(w.season()) % 4]
		var sum := 0
		for k in o:
			sum += o[k]
		var r := w.rng.randi() % sum
		for k in o:
			r -= o[k]
			if r < 0:
				set_weather(k, w.rng.randf_range(70.0, 190.0))
				break
	_fires(dt)
	for f in w.factions:
		if f.ai or not f.alive:
			continue
		_quests(f, dt)
		_plague(f, dt)
		_ranks(f)
		if f.money < -400.0 and f.emergency < 2 and not f.free_build:
			f.emergency += 1
			f.money += 4000.0
			f.fame_extra -= 15.0
			w.note.emit(f.id, "alert", "n.loan", {"v": 4000}, Vector2.ZERO)

# ---------------------------------------------------------------- Feuer

func ignite(b: Building) -> void:
	if b.fire <= 0.0 and b.done and not b.ruin:
		b.fire = 0.15
		_burn.append(b)
		w.building_changed.emit(b)
		if not w.factions[b.fid].ai:
			w.note.emit(b.fid, "alert", "n.fire", {"b": "b." + b.type}, b.center())

func _fires(dt: float) -> void:
	if cfg_on("fire"):
		for f in w.factions:
			if f.ai or not f.alive or f.total_pop() < 160 or not w.is_unlocked(f, "vigiles"):
				continue
			var risk := clampf(f.total_pop() / 260000.0, 0.0006, 0.0055) * (1.35 if int(w.season()) == 1 else 1.0)
			if f.avg_happy() < 28.0:
				risk *= 4.0
			if w.weather.rain > 0.3:
				risk *= 0.2
			if w.rng.randf() < risk * dt:
				var c: Array[Building] = []
				for b in w.own(f.id):
					if b.done and (b.tier > 0 or b.def.time > 0.0) and b.def.place == "land":
						c.append(b)
				if c.size() > 0:
					ignite(c[w.rng.randi() % c.size()])
	var i := 0
	while i < _burn.size():
		var b := _burn[i]
		if not w.buildings.has(b.id) or b.fire <= 0.0 or b.ruin:
			_burn.remove_at(i)
			continue
		i += 1
		if b.fire > 0.3 and _near(b, "vigiles") or w.weather.rain > 0.5:
			b.brain_fire(-0.055 * dt)
			if b.fire <= 0.0:
				b.fire = 0.0
				w.building_changed.emit(b)
				if not w.factions[b.fid].ai:
					w.note.emit(b.fid, "info", "n.fireout", {"b": "b." + b.type}, b.center())
				continue
		else:
			b.brain_fire(0.035 * dt)
		b.hp -= b.def.hp * 0.013 * b.fire * dt
		if b.hp < b.def.hp * 0.14:
			b.hp = b.def.hp * 0.14
			b.fire = 0.0
			b.ruin = true
			b.pop = 0
			b.cart = 0
			w.fx.emit("collapse", b.pos3(), Vector3(b.w * 4.0, 5.0, b.d * 4.0))
			if b.def.has("service"):
				b.active = false
				w.ppl.mark_area(b)
			if b.def.get("hub", false):
				w.net.mark(b.fid)
			w.building_changed.emit(b)
			if not w.factions[b.fid].ai:
				w.note.emit(b.fid, "alert", "n.burned", {"b": "b." + b.type}, b.center())
		elif b.fire > 0.7 and w.rng.randf() < 0.012 * dt and not _near(b, "tower"):
			for o in w.own(b.fid):
				if o != b and o.fire <= 0.0 and o.def.place == "land" and absi(o.cx - b.cx) < 7 and absi(o.cz - b.cz) < 7 and w.rng.randf() < 0.3:
					ignite(o)
					break

## Steht das Gebaeude im Umkreis einer besetzten Wache oder eines Wachturms?
func _near(b: Building, type: String) -> bool:
	for p: Building in w.ppl.providers(b.fid):
		if p.type == type and p.active:
			var r := w.ppl.radius_of(p)
			var dx := p.cx - b.cx
			var dz := p.cz - b.cz
			if dx * dx + dz * dz <= r * r:
				return true
	return false

func cfg_on(k: String) -> bool:
	return bool(w.cfg.get("events", true)) and bool(w.cfg.get(k, true))

# ---------------------------------------------------------------- Seuchen

func _plague(f: Faction, dt: float) -> void:
	if f.plague > 0.0:
		f.plague -= dt
		if (w.n / 5) % 4 == 0:
			for b in w.own(f.id):
				if b.tier > 0 and b.pop > 2 and b.sv.get("health", 0) == 0 and w.rng.randf() < 0.05:
					b.pop -= 1
		if f.plague <= 0.0:
			w.note.emit(f.id, "info", "n.plagueend", {}, Vector2.ZERO)
		return
	if cfg_on("plague") and f.total_pop() > 500 and w.rng.randf() < 0.00045 * dt:
		f.plague = 90.0
		f.shock = minf(30.0, f.shock + 9.0)
		w.note.emit(f.id, "alert", "n.plague", {}, Vector2.ZERO)

# ---------------------------------------------------------------- Auftraege

func _producible(f: Faction) -> Array:
	var r := []
	for id in DB.build_ids:
		if w.is_unlocked(f, id):
			for g in DB.buildings[id].out:
				if g != "money" and not r.has(g):
					r.append(g)
	return r

func _quests(f: Faction, dt: float) -> void:
	if not bool(w.cfg.get("quests", true)):
		return
	if f.quest.is_empty():
		f.quest_wait -= dt
		if f.quest_wait <= 0.0:
			var l := _producible(f)
			if l.is_empty():
				f.quest_wait = 60.0
				return
			var g: String = l[w.rng.randi() % l.size()]
			var q := clampf(roundf(420.0 / DB.price(g) / 5.0) * 5.0, 5.0, 60.0) * (1.0 + minf(1.5, w.time / 3600.0))
			q = minf(roundf(q), f.capacity * 0.8)
			var cs := DB.cities.keys()
			f.quest = {"good": g, "qty": q, "from": cs[w.rng.randi() % cs.size()], "gold": roundf((DB.price(g) * q * 1.6 + 150.0) / 10.0) * 10.0,
				"fame": 6.0 + roundf(w.time / 600.0), "until": w.time + 540.0, "on": false}
			w.note.emit(f.id, "quest", "n.quest", {"city": "city." + f.quest.from, "q": q, "g": "g." + g}, Vector2.ZERO)
	elif w.time > f.quest.until:
		if f.quest.on:
			f.fame_extra -= 3.0
			w.note.emit(f.id, "quest", "n.questfail", {"city": "city." + f.quest.from}, Vector2.ZERO)
		f.quest = {}
		f.quest_wait = w.rng.randf_range(150.0, 280.0)

func cmd_quest(f: Faction, c: Dictionary) -> String:
	if f.quest.is_empty():
		return "err.unknown"
	match c.act:
		"accept":
			f.quest.on = true
			return ""
		"decline":
			f.quest = {}
			f.quest_wait = w.rng.randf_range(150.0, 280.0)
			return ""
		"deliver":
			var g: String = f.quest.good
			if f.amount(g) < f.quest.qty:
				return "err.cost"
			f.stock[g] -= f.quest.qty
			f.used[g] = f.used.get(g, 0.0) + f.quest.qty
			f.money += f.quest.gold
			f.fame_extra += f.quest.fame
			w.note.emit(f.id, "quest", "n.questdone", {"city": "city." + f.quest.from, "v": f.quest.gold}, Vector2.ZERO)
			w.story.on_event("quest", f.id, g)
			f.quest = {}
			f.quest_wait = w.rng.randf_range(200.0, 340.0)
			return ""
	return "err.unknown"

func fest_cost(f: Faction) -> Dictionary:
	var c := {"money": 250.0 + f.total_pop() * 1.2, "bread" if f.houses[1] > 0 else "grain": 10.0, "wine" if w.is_unlocked(f, "winery") else "fish": 8.0}
	if f.houses[4] > 0:
		c["incense"] = 4.0
	return c

func cmd_fest(f: Faction) -> String:
	if f.fest_wait > 0.0:
		return "err.festwait"
	var c := fest_cost(f)
	if not f.can_pay(c):
		return "err.cost"
	f.pay(c)
	f.fest = 200.0
	f.fest_wait = 620.0
	f.fame_extra += 4.0
	w.note.emit(f.id, "info", "n.fest", {}, Vector2.ZERO)
	w.fx.emit("fest", Vector3(f.id, 0, 0), Vector3.ZERO)
	w.story.on_event("fest", f.id, "")
	return ""

func _ranks(f: Faction) -> void:
	var r := f.rank
	while r + 1 < RANKS.size() and f.fame >= RANKS[r + 1]:
		r += 1
	if r > f.rank:
		f.rank = r
		var gift := 500.0 * r
		f.money += gift
		w.note.emit(f.id, "rank", "n.rank", {"r": "rank.%d" % r, "v": gift}, Vector2.ZERO)
		w.story.on_event("rank", f.id, str(r))

func save() -> Dictionary:
	var ids := []
	for b in _burn:
		ids.append(b.id)
	return {"burn": ids}

func restore(o: Dictionary) -> void:
	for id in o.burn:
		if w.buildings.has(id):
			_burn.append(w.buildings[id])
