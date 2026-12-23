class_name Diplomacy
extends RefCounted
## Beziehungen, Vertraege und Angebote zwischen Statthaltern.

const PERSONA := {
	"merchant": {"aggr": 0.15, "trade": 1.4, "mood": 12.0},
	"builder": {"aggr": 0.25, "trade": 1.0, "mood": 6.0},
	"general": {"aggr": 0.85, "trade": 0.8, "mood": -10.0},
	"schemer": {"aggr": 0.60, "trade": 1.0, "mood": -4.0},
	"scholar": {"aggr": 0.10, "trade": 1.1, "mood": 10.0},
}
const KINDS := ["trade", "nap", "ally"]
const NEEDS := {"trade": 5.0, "nap": 15.0, "ally": 45.0}

var w: GameWorld
var _next := 1

func _init(world: GameWorld) -> void:
	w = world

func setup() -> void:
	for a in w.factions:
		for b in w.factions:
			if a.id == b.id:
				continue
			if a.npc or b.npc:
				a.treaty[b.id] = {"war": true}
				a.relation[b.id] = -100.0
			else:
				a.relation[b.id] = base_mood(a, b)
				a.treaty[b.id] = {}

func base_mood(a: Faction, b: Faction) -> float:
	var v := 0.0
	for f in [a, b]:
		if f.ai and PERSONA.has(f.persona):
			v += PERSONA[f.persona].mood
	return v

func rel(a: int, b: int) -> float:
	return w.factions[a].relation.get(b, 0.0)

func change(a: int, b: int, v: float) -> void:
	for p in [[a, b], [b, a]]:
		var f := w.factions[p[0]]
		f.relation[p[1]] = clampf(f.relation.get(p[1], 0.0) + v, -100.0, 100.0)

func strength(f: Faction) -> float:
	return w.mil.power(f.id) + 60.0 + f.fame * 0.6

func trade_income(f: Faction) -> float:
	var s := 0.0
	for o: int in f.treaty:
		if f.treaty[o].get("trade", false):
			var g := w.factions[o]
			s += minf(f.total_pop(), g.total_pop() + 60.0) * 0.16 * (1.0 + maxf(0.0, rel(f.id, o)) / 150.0)
	return s

# ---------------------------------------------------------------- Zeitverlauf

func step(dt: float) -> void:
	if (w.n / 5) % 10 != 3:
		return
	var k := dt * 10.0 / 60.0
	for a in w.factions:
		if a.npc or not a.alive:
			continue
		for i in range(a.offers.size() - 1, -1, -1):
			if w.time > a.offers[i].until:
				a.offers.remove_at(i)
		for b in w.factions:
			if b.id <= a.id or b.npc or not b.alive:
				continue
			var t: Dictionary = a.treaty[b.id]
			var goal := base_mood(a, b) + a.bonus("diplomacy") + b.bonus("diplomacy")
			if t.get("trade", false):
				goal += 25.0
			if t.get("nap", false):
				goal += 10.0
			if t.get("ally", false):
				goal += 35.0
			if t.get("war", false):
				goal = -80.0
			for c in w.factions:
				if c.id != a.id and c.id != b.id and not c.npc:
					if a.at_war(c.id) and b.at_war(c.id):
						goal += 12.0
					elif a.at_war(c.id) and b.allied(c.id) or b.at_war(c.id) and a.allied(c.id):
						goal -= 25.0
			var r: float = a.relation.get(b.id, 0.0)
			r += clampf(goal - r, -4.0, 4.0) * k
			a.relation[b.id] = r
			b.relation[a.id] = r

# ---------------------------------------------------------------- Vertraege

func set_treaty(a: int, b: int, kind: String, on: bool) -> void:
	for p in [[a, b], [b, a]]:
		var t: Dictionary = w.factions[p[0]].treaty[p[1]]
		if on:
			t[kind] = true
		else:
			t.erase(kind)

func make_peace(a: int, b: int) -> void:
	set_treaty(a, b, "war", false)
	var fa := w.factions[a]
	var fb := w.factions[b]
	fa.truce[b] = w.time + 420.0
	fb.truce[a] = w.time + 420.0
	change(a, b, 25.0)
	w.mil.on_peace(a, b)
	_tell(a, "n.peace", {"f": fb.name})
	_tell(b, "n.peace", {"f": fa.name})

func declare(a: int, b: int) -> String:
	var fa := w.factions[a]
	var fb := w.factions[b]
	if fa.at_war(b):
		return "err.already"
	if fa.truce.get(b, 0.0) > w.time:
		return "err.truce"
	var broke: bool = fa.treaty[b].get("nap", false) or fa.treaty[b].get("ally", false)
	for k in KINDS:
		set_treaty(a, b, k, false)
	set_treaty(a, b, "war", true)
	change(a, b, -60.0)
	if broke:
		# Vertragsbruch spricht sich herum
		for c in w.factions:
			if c.id != a and c.id != b and not c.npc:
				change(a, c.id, -20.0)
	_tell(b, "n.war", {"f": fa.name}, "alert")
	_tell(a, "n.war2", {"f": fb.name}, "alert")
	w.story.on_event("war", a, str(b))
	# Verbuendete des Angegriffenen eilen zu Hilfe
	for c in w.factions:
		if c.id != a and c.id != b and not c.npc and c.alive and c.ai and fb.allied(c.id) and not c.allied(a) and not c.at_war(a):
			declare(c.id, a)
	return ""

func _tell(fid: int, key: String, args: Dictionary, kind := "diplomacy") -> void:
	if not w.factions[fid].ai:
		w.note.emit(fid, kind, key, args, Vector2.ZERO)

## Bereitschaft einer KI, einen Vorschlag anzunehmen (>= 0 = ja).
func willingness(ai_: Faction, from: Faction, kind: String, gold: float) -> float:
	var r := rel(ai_.id, from.id)
	var p: Dictionary = PERSONA.get(ai_.persona, PERSONA.builder)
	var ratio := strength(from) / maxf(strength(ai_), 1.0)
	var sweet := minf(gold / 60.0, 35.0)
	match kind:
		"trade":
			return r - NEEDS.trade + sweet + (p.trade - 1.0) * 30.0
		"nap":
			return r - NEEDS.nap + sweet + clampf((ratio - 1.0) * 25.0, -20.0, 25.0) - p.aggr * 15.0
		"ally":
			return r - NEEDS.ally + sweet + clampf((ratio - 1.0) * 12.0, -12.0, 12.0)
		"peace":
			var tired: float = ai_.war_weary + clampf((ratio - 0.8) * 45.0, -30.0, 60.0)
			return tired + sweet * 1.4 - 12.0 - p.aggr * 12.0
		"tribute":
			return (ratio - 2.2) * 40.0 - r * 0.2 - 10.0
	return -1.0

func command(f: Faction, c: Dictionary) -> String:
	var to: int = c.get("to", -1)
	match c.do:
		"declare":
			if to < 0 or to >= w.factions.size() or to == f.id or w.factions[to].npc:
				return "err.unknown"
			return declare(f.id, to)
		"cancel":
			if to < 0 or not (c.kind in KINDS) or not f.treaty.get(to, {}).get(c.kind, false):
				return "err.unknown"
			set_treaty(f.id, to, c.kind, false)
			change(f.id, to, -15.0)
			_tell(to, "n.cancel", {"f": f.name, "k": "tr." + c.kind})
			return ""
		"gift":
			var g := w.faction(to)
			var v := clampf(c.gold, 0.0, 100000.0)
			if g == null or g.npc or f.money < v or v < 50.0:
				return "err.cost"
			f.money -= v
			g.money += v
			change(f.id, to, minf(30.0, v / 90.0))
			_tell(to, "n.gift", {"f": f.name, "v": v})
			return ""
		"offer":
			var g := w.faction(to)
			if g == null or g.npc or not g.alive or to == f.id:
				return "err.unknown"
			var kind: String = c.kind
			var gold := clampf(c.get("gold", 0.0), 0.0, maxf(f.money, 0.0))
			if kind == "peace" and not f.at_war(to):
				return "err.unknown"
			if kind in KINDS and (f.at_war(to) or f.treaty[to].get(kind, false)):
				return "err.already"
			if g.ai:
				if f.brain.get("ask%d" % to, 0.0) > w.time:
					return "dip.wait"
				f.brain["ask%d" % to] = w.time + 20.0
				if willingness(g, f, kind, gold) >= 0.0:
					_accept(f, g, kind, gold)
					return ""
				change(f.id, to, -1.0)
				return "dip.no"
			_push_offer(g, f, kind, gold)
			return ""
		"answer":
			for i in f.offers.size():
				var o: Dictionary = f.offers[i]
				if o.id == c.id:
					f.offers.remove_at(i)
					var g := w.factions[o.from]
					if c.yes:
						if o.kind == "tribute":
							if f.money < o.gold:
								return "err.cost"
							f.money -= o.gold
							g.money += o.gold
							change(f.id, g.id, 18.0)
						elif o.kind == "help":
							declare(f.id, o.target)
							change(f.id, g.id, 25.0)
						else:
							_accept(g, f, o.kind, o.gold)
					else:
						change(f.id, g.id, -4.0 if o.kind != "tribute" else -18.0)
						if o.kind == "tribute":
							g.brain["snub%d" % f.id] = w.time
						_tell(g.id, "n.declined", {"f": f.name, "k": "tr." + o.kind})
					return ""
			return "err.unknown"
	return "err.unknown"

func _push_offer(to: Faction, from: Faction, kind: String, gold: float, target := -1) -> void:
	for o in to.offers:
		if o.from == from.id and o.kind == kind:
			return
	to.offers.append({"id": _next, "from": from.id, "kind": kind, "gold": gold, "until": w.time + 180.0, "target": target})
	_next += 1
	w.note.emit(to.id, "diplomacy", "n.offer", {"f": from.name, "k": "tr." + kind}, Vector2.ZERO)

## Vorschlag von a wird durch b angenommen; Gold fliesst von a an b.
func _accept(a: Faction, b: Faction, kind: String, gold: float) -> void:
	gold = minf(gold, maxf(a.money, 0.0))
	a.money -= gold
	b.money += gold
	match kind:
		"trade", "nap", "ally":
			set_treaty(a.id, b.id, kind, true)
			change(a.id, b.id, 8.0)
			_tell(a.id, "n.treaty", {"f": b.name, "k": "tr." + kind})
			_tell(b.id, "n.treaty", {"f": a.name, "k": "tr." + kind})
			w.story.on_event("treaty", a.id, kind)
			w.story.on_event("treaty", b.id, kind)
		"peace":
			make_peace(a.id, b.id)
		"tribute":
			var v := minf(b.money * 0.25, 400.0 + b.total_pop() * 2.0)
			b.money -= v
			a.money += v
			change(a.id, b.id, -12.0)
			_tell(a.id, "n.tribute", {"f": b.name, "v": roundf(v)})

func save() -> int:
	return _next

func restore(v: int) -> void:
	_next = v
