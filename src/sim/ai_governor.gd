class_name AIGovernor
extends RefCounted
## Rivalisierende Statthalter: bauen ihre Staedte, handeln, verhandeln und fuehren Krieg.

const LEVELS := [
	{"pace": 0.65, "income": 0.7, "army": 0.55, "grace": 34.0},
	{"pace": 1.0, "income": 1.0, "army": 1.0, "grace": 22.0},
	{"pace": 1.35, "income": 1.4, "army": 1.6, "grace": 13.0},
]

var w: GameWorld

func _init(world: GameWorld) -> void:
	w = world

func lv() -> Dictionary:
	return LEVELS[clampi(int(w.cfg.get("difficulty", 1)), 0, 2)]

func income_factor(_f: Faction) -> float:
	return lv().income

func tick() -> void:
	for f in w.factions:
		if not f.ai or not f.alive or f.npc:
			continue
		var k := w.n + f.id * 7
		if k % 12 == 0:
			_build(f)
		if k % 50 == 10:
			_army(f)
		if k % 300 == 60:
			_politics(f)

func minutes(f: Faction) -> float:
	return (w.time / 60.0 + float(f.brain.get("head", 0.0))) * lv().pace

# ---------------------------------------------------------------- Stadtbau

func _count(f: Faction) -> Dictionary:
	var c := {}
	for b in w.own(f.id):
		if true:
			c[b.type] = c.get(b.type, 0) + 1
			if b.tier > 0:
				c["t%d" % b.tier] = c.get("t%d" % b.tier, 0) + 1
	return c

func wish(f: Faction, m: float, h: int) -> Dictionary:
	var g: bool = f.persona == "general"
	var bl: bool = f.persona == "builder"
	var o := {"market": 1 + h / 24, "well": 1 + h / 10, "fishery": 1 + h / 16, "lumberjack": 1 + h / 18, "grain_farm": 1 + h / 12, "shrine": h / 14, "sawmill": 1 + h / 40}
	var late := {
		"weaver": 3.0, "sheep_farm": 3.0, "stone_quarry": 4.0, "clay_pit": 5.0, "brickworks": 5.5, "warehouse": 4.0, "tavern": 6.0, "bakery": 6.5, "mill": 6.5, "vegetable_farm": 6.0,
		"vineyard": 8.0, "winery": 8.5, "olive_grove": 9.0, "oil_press": 9.5, "temple": 9.0, "vigiles": 10.0, "pottery": 8.0, "iron_mine": 11.0, "iron_smelter": 11.5, "toolmaker": 12.0,
		"school": 13.0, "trade_center": 12.0 if f.persona == "merchant" else 20.0, "garden": 11.0, "bath_small": 16.0, "tannery": 14.0, "cobbler": 15.0, "ceramics": 17.0, "marble_quarry": 18.0,
		"stonemason": 19.0, "theater": 21.0, "shipyard": 15.0, "lighthouse": 24.0, "hospital": 25.0, "library": 24.0 if f.persona == "scholar" else 33.0, "amphitheater": 27.0 if bl else 32.0,
		"basilica": 34.0, "forum": 36.0, "thermae": 40.0, "victory_column": 38.0, "triumphal_arch": 44.0, "senate": 46.0, "grand_temple": 50.0, "palace": 52.0, "colosseum": 56.0 if bl else 75.0,
		"castra": 6.0 if g else 9.0, "archery_range": 10.0 if g else 15.0, "stables": 15.0 if g else 22.0, "naval_base": 17.0 if g else 26.0, "weaponsmith": 12.0,
	}
	for t in late:
		if m >= late[t]:
			o[t] = 1
	if m > 18.0:
		for t in ["temple", "tavern", "bakery", "weaver", "garden", "vigiles", "vineyard", "warehouse"]:
			o[t] = o.get(t, 0) + h / 26
	if m > 12.0:
		o["tower"] = 2 + int(m / 14.0)
	return o

func _build(f: Faction) -> void:
	if w.time - float(f.brain.get("alarm", -999.0)) < 25.0:
		return
	var m := minutes(f)
	var c := _count(f)
	var cap: int = int(w.cfg.get("ai_houses", 40))
	var want_h := mini(cap, 5 + int(m * 1.7))
	var h: int = c.get("house", 0)
	var p := TownPlanner.of(w, f)
	if p.rid == 0 or w.owner.get(p.rid, -1) != f.id:
		return
	if m > 14.0 and p.pave == GameWorld.DIRT:
		p.pave = GameWorld.PAVED
		p.store()
		_pave(f, p)
	if h > 6 and w.rng.randf() < 0.4 and _raise(f, c, m, h):
		return
	var o := wish(f, m, h)
	for t: String in o:
		if c.get(t, 0) < int(o[t]) and f.brain.get("no_" + t, 0.0) < w.time:
			var b := p.put(t)
			if b == null:
				f.brain["no_" + t] = w.time + 240.0
			return
	if h < want_h and f.brain.get("no_house", 0.0) < w.time:
		if p.put("house") == null:
			f.brain["no_house"] = w.time + 200.0
		return
	_raise(f, c, m, h)

## Haeuser aufwerten: Pyramide je nach Alter der Stadt, groesster Rueckstand zuerst.
func _raise(f: Faction, c: Dictionary, m: float, h: int) -> bool:
	var goal := [0.0, clampf((m - 4.0) / 14.0, 0.0, 0.75), clampf((m - 13.0) / 24.0, 0.0, 0.5), clampf((m - 24.0) / 36.0, 0.0, 0.32), clampf((m - 38.0) / 50.0, 0.0, 0.16)]
	var best := 0
	var bd := 0.0
	for t in range(1, 5):
		if c.get("t%d" % t, 0) == 0:
			continue
		var at := 0
		for q in range(t + 1, 6):
			at += c.get("t%d" % q, 0)
		var lack: float = (goal[t] * h - at) / maxf(1.0, goal[t] * h) * 4.0
		if goal[t] * h - at >= 1.0 and lack > bd:
			bd = lack
			best = t
	if best == 0:
		return false
	for b in w.own(f.id):
		if b.tier == best and b.done and (b.id + w.n) % 3 == 0:
			w.upgrade(b)
			return true
	return false

func _pave(f: Faction, p: TownPlanner) -> void:
	var c := PackedInt32Array()
	for b: Vector2i in p.blocks:
		if p.blocks[b] == TownPlanner.OPEN:
			var q := p._origin(b)
			for i in p._ring(q.x, q.y, TownPlanner.BW + 1, TownPlanner.BH + 1):
				if (w.road[i] & 3) == GameWorld.DIRT:
					c.append(i)
	if c.size() > 0:
		w.set_roads(f, c, GameWorld.PAVED)

# ---------------------------------------------------------------- Heer

func _army(f: Faction) -> void:
	var m := minutes(f)
	var ps: Dictionary = Diplomacy.PERSONA.get(f.persona, Diplomacy.PERSONA.builder)
	var foes := _invaders(f)
	var mine := w.mil.of(f.id)
	if foes.size() > 0:
		# Heimat verteidigen
		var g: Array[Squad] = []
		for s in mine:
			if not s.at_sea and s.tq == 0 and s.tag != "atk":
				g.append(s)
		if g.size() > 0:
			w.mil.order(g, foes[0].pos(), true, 0, 0)
	var goal: float = (m - 5.0) * 26.0 * float(ps.aggr + 0.45) * lv().army
	if _at_war(f) >= 0:
		goal *= 1.5
	goal = clampf(goal, 0.0, float(w.cfg.get("ai_army", 1500.0)))
	if w.mil.power(f.id) < goal and mine.size() < 16:
		for b in w.own(f.id):
			if not b.done or b.queue.size() > 0:
				continue
			var t := ""
			match b.type:
				"castra": t = ["legion", "legion", "auxilia", "ballista"][w.rng.randi() % 4] if m > 12.0 else "auxilia"
				"archery_range": t = "archers"
				"stables": t = "cavalry"
				"naval_base": t = "trireme" if m > 32.0 and w.rng.randf() < 0.5 else "liburna"
			if t == "" or (t == "ballista" and m < 24.0):
				continue
			var cost: float = DB.units[t].cost.money * 1.8
			if f.money > cost:
				f.money -= cost
				b.queue.append([t, DB.units[t].time * 1.4, DB.units[t].time * 1.4])
				break
	_campaign(f, mine)

func _invaders(f: Faction) -> Array[Squad]:
	var r: Array[Squad] = []
	for s in w.mil.list:
		if w.mil.hostile(f.id, s.fid) and not s.def.civil and not s.on_water():
			if w.owner_at(int(s.x / 4.0), int(s.z / 4.0)) == f.id:
				r.append(s)
	return r

func _at_war(f: Faction) -> int:
	for o: int in f.treaty:
		if f.treaty[o].get("war", false) and w.factions[o].alive and not w.factions[o].npc:
			return o
	return -1

func _campaign(f: Faction, mine: Array[Squad]) -> void:
	var foe := _at_war(f)
	var atk: Array[Squad] = []
	for s in mine:
		if s.tag == "atk":
			atk.append(s)
	if foe < 0:
		for s in atk:
			s.tag = ""
		return
	if atk.size() > 0:
		var p := 0.0
		for s in atk:
			p += Military._value(s.def) * s.hp / s.hp_max
		if p < float(f.brain.get("atk_p", 0.0)) * 0.35:
			for s in atk:
				s.tag = ""
				w.mil.send_home(s)
			f.war_weary += 14.0
			f.brain["atk_wait"] = w.time + 260.0
			return
		# festgefahrene Trupps erneut losschicken
		var h := w.market.main_harbor(w.factions[foe])
		if h:
			var idle: Array[Squad] = []
			for s in atk:
				if s.state == Squad.IDLE and s.tq == 0 and s.tb == 0:
					idle.append(s)
			var c := w.mil.nav.front(h, -12.0)
			for s in idle:
				var dx := s.x - c.x
				var dz := s.z - c.y
				if dx * dx + dz * dz > 1600.0:
					w.mil.go(s, c)
		return
	if w.time < float(f.brain.get("atk_wait", 0.0)):
		return
	var own := 0.0
	var land: Array[Squad] = []
	var ships: Array[Squad] = []
	for s in mine:
		own += Military._value(s.def) * s.hp / s.hp_max
		if s.def.ship:
			ships.append(s)
		elif not s.at_sea and s.state == Squad.IDLE:
			land.append(s)
	if land.size() < 3 or own < w.mil.power(foe) * 0.9 + 120.0:
		return
	var h2 := w.market.main_harbor(w.factions[foe])
	if h2 == null:
		return
	var go_: Array[Squad] = land.slice(0, maxi(3, land.size() - 1))
	var val := 0.0
	for s in go_:
		s.tag = "atk"
		val += Military._value(s.def)
	for s in ships:
		s.tag = "atk"
		val += Military._value(s.def)
	f.brain["atk_p"] = val
	f.brain["atk_wait"] = w.time + 420.0
	w.mil.order(go_, w.mil.nav.front(h2, -12.0), true)
	if ships.size() > 0:
		w.mil.order(ships, w.mil.nav.front(h2, 45.0), true)
	if not w.factions[foe].ai:
		w.note.emit(foe, "alert", "n.invasion", {"f": f.name}, h2.center())

# ---------------------------------------------------------------- Politik

func _politics(f: Faction) -> void:
	var m := w.time / 60.0
	var ps: Dictionary = Diplomacy.PERSONA.get(f.persona, Diplomacy.PERSONA.builder)
	var war := _at_war(f)
	for o in w.factions:
		if o.id == f.id or o.npc or not o.alive:
			continue
		var r := w.dip.rel(f.id, o.id)
		var t: Dictionary = f.treaty[o.id]
		if t.get("war", false):
			var give := w.dip.willingness(f, o, "peace", 0.0)
			if give > 0.0 and w.rng.randf() < 0.5:
				if o.ai:
					if w.dip.willingness(o, f, "peace", 0.0) > -20.0:
						w.dip.make_peace(f.id, o.id)
				else:
					w.dip._push_offer(o, f, "peace", minf(f.money * 0.2, 1500.0) if give > 25.0 else 0.0)
			continue
		if not t.get("trade", false) and r > 10.0 and w.rng.randf() < 0.30 * ps.trade:
			_propose(f, o, "trade")
		elif not t.get("nap", false) and r > 24.0 and w.rng.randf() < 0.25:
			_propose(f, o, "nap")
		elif not t.get("ally", false) and r > 52.0 and w.rng.randf() < 0.20:
			_propose(f, o, "ally")
		if war >= 0 or m < lv().grace or bool(w.cfg.get("peaceful", false)):
			continue
		if t.get("nap", false) or t.get("ally", false):
			continue
		var ratio := w.dip.strength(f) / maxf(w.dip.strength(o), 1.0)
		if not o.ai and ratio > 1.7 and ps.aggr > 0.5 and f.brain.get("trib%d" % o.id, 0.0) < w.time and w.rng.randf() < 0.4:
			f.brain["trib%d" % o.id] = w.time + 900.0
			w.dip._push_offer(o, f, "tribute", roundf(clampf(o.money * 0.15, 200.0, 5000.0) / 50.0) * 50.0)
			continue
		var snub: bool = f.brain.has("snub%d" % o.id) and w.time - f.brain["snub%d" % o.id] < 400.0
		if r < -14.0 - (1.0 - ps.aggr) * 30.0 or snub:
			if ratio > 1.45 - ps.aggr * 0.45 and w.rng.randf() < ps.aggr * 0.5:
				w.dip.declare(f.id, o.id)
				war = o.id

func _propose(f: Faction, o: Faction, kind: String) -> void:
	if o.ai:
		if w.dip.willingness(o, f, kind, 0.0) >= 0.0:
			w.dip.set_treaty(f.id, o.id, kind, true)
			w.dip.change(f.id, o.id, 6.0)
	elif f.brain.get("prop%d%s" % [o.id, kind], 0.0) < w.time:
		f.brain["prop%d%s" % [o.id, kind]] = w.time + 600.0
		w.dip._push_offer(o, f, kind, 0.0)
