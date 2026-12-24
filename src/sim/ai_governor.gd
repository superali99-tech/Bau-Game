class_name AIGovernor
extends RefCounted
## Rivalisierende Statthalter: bauen ihre Staedte, wetteifern um Ruhm und schliessen Vertraege.

const LEVELS := [
	{"pace": 0.65, "income": 0.7},
	{"pace": 1.0, "income": 1.0},
	{"pace": 1.35, "income": 1.4},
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
		if not f.ai or not f.alive:
			continue
		var k := w.n + f.id * 7
		if k % 12 == 0:
			_build(f)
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
	var nb: bool = f.persona == "noble"
	var bl: bool = f.persona == "builder"
	var o := {"market": 1 + h / 24, "well": 1 + h / 10, "fishery": 1 + h / 16, "lumberjack": 1 + h / 18, "grain_farm": 1 + h / 12, "shrine": h / 14, "sawmill": 1 + h / 40}
	var late := {
		"weaver": 3.0, "sheep_farm": 3.0, "stone_quarry": 4.0, "clay_pit": 5.0, "brickworks": 5.5, "warehouse": 4.0, "tavern": 6.0, "bakery": 6.5, "mill": 6.5, "vegetable_farm": 6.0,
		"vineyard": 8.0, "winery": 8.5, "olive_grove": 9.0, "oil_press": 9.5, "temple": 9.0, "vigiles": 10.0, "pottery": 8.0, "iron_mine": 11.0, "iron_smelter": 11.5, "toolmaker": 12.0, "horse_farm": 20.0,
		"school": 13.0, "trade_center": 12.0 if f.persona == "merchant" else 20.0, "garden": 7.0 if nb else 11.0, "bath_small": 16.0, "tannery": 14.0, "cobbler": 15.0, "ceramics": 17.0, "marble_quarry": 18.0,
		"stonemason": 19.0, "theater": 16.0 if nb else 21.0, "shipyard": 15.0, "lighthouse": 24.0, "hospital": 25.0, "library": 24.0 if f.persona == "scholar" else 33.0, "amphitheater": 27.0 if bl else 32.0,
		"basilica": 34.0, "forum": 36.0, "thermae": 40.0, "victory_column": 30.0 if nb else 38.0, "triumphal_arch": 44.0, "senate": 46.0, "grand_temple": 50.0, "palace": 52.0, "colosseum": 56.0 if bl else 75.0,
	}
	for t in late:
		if m >= late[t]:
			o[t] = 1
	if m > 18.0:
		for t in ["temple", "tavern", "bakery", "weaver", "garden", "vigiles", "vineyard", "warehouse"]:
			o[t] = o.get(t, 0) + h / 26
	if m > 12.0:
		o["tower"] = 1 + int(m / 20.0)
	return o

func _build(f: Faction) -> void:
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

# ---------------------------------------------------------------- Politik

func _politics(f: Faction) -> void:
	var ps: Dictionary = Diplomacy.PERSONA.get(f.persona, Diplomacy.PERSONA.builder)
	for o in w.factions:
		if o.id == f.id or not o.alive:
			continue
		var r := w.dip.rel(f.id, o.id)
		var t: Dictionary = f.treaty[o.id]
		if not t.get("trade", false) and r > 10.0 and w.rng.randf() < 0.30 * ps.trade:
			_propose(f, o, "trade")
		elif not t.get("friend", false) and r > 24.0 and w.rng.randf() < 0.25:
			_propose(f, o, "friend")
		elif not t.get("ally", false) and r > 52.0 and w.rng.randf() < 0.20:
			_propose(f, o, "ally")
		elif t.get("ally", false) and not o.ai and w.rng.randf() < 0.07:
			# Verbuendete stecken einander ab und zu etwas zu
			var v := floorf(minf(f.money * 0.1, 200.0 + o.total_pop() * 1.2) / 50.0) * 50.0
			if v >= 100.0:
				w.dip.gift(f, o, v)

func _propose(f: Faction, o: Faction, kind: String) -> void:
	if o.ai:
		if w.dip.willingness(o, f, kind, 0.0) >= 0.0:
			w.dip.set_treaty(f.id, o.id, kind, true)
			w.dip.change(f.id, o.id, 6.0)
	elif f.brain.get("prop%d%s" % [o.id, kind], 0.0) < w.time:
		f.brain["prop%d%s" % [o.id, kind]] = w.time + 600.0
		w.dip.push_offer(o, f, kind, 0.0)
