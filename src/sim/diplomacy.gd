class_name Diplomacy
extends RefCounted
## Beziehungen, Vertraege und Geschenke zwischen Statthaltern.

const PERSONA := {
	"merchant": {"trade": 1.4, "mood": 12.0},
	"builder": {"trade": 1.0, "mood": 6.0},
	"noble": {"trade": 0.8, "mood": -10.0},
	"schemer": {"trade": 1.0, "mood": -4.0},
	"scholar": {"trade": 1.1, "mood": 10.0},
}
const KINDS := ["trade", "friend", "ally"]
const NEEDS := {"trade": 5.0, "friend": 15.0, "ally": 45.0}
const WARMTH := {"trade": 25.0, "friend": 10.0, "ally": 35.0}
const ALLY_TRADE := 1.5       ## Verbuendete handeln um die Haelfte mehr
const KNOWLEDGE := 0.5        ## Wissen je Minute aus einem Freundschaftsvertrag

var w: GameWorld
var _next := 1

func _init(world: GameWorld) -> void:
	w = world

func setup() -> void:
	for a in w.factions:
		for b in w.factions:
			if a.id != b.id:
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

func trade_income(f: Faction) -> float:
	var s := 0.0
	for o: int in f.treaty:
		if f.has_trade(o):
			var g := w.factions[o]
			s += minf(f.total_pop(), g.total_pop() + 60.0) * 0.16 * (1.0 + maxf(0.0, rel(f.id, o)) / 150.0) * (ALLY_TRADE if f.allied(o) else 1.0)
	return s

## Wissen je Minute durch Gelehrte befreundeter Statthalter.
func knowledge(f: Faction) -> float:
	var s := 0.0
	for o: int in f.treaty:
		if f.befriended(o):
			s += KNOWLEDGE
	return s

# ---------------------------------------------------------------- Zeitverlauf

func step(dt: float) -> void:
	if (w.n / 5) % 10 != 3:
		return
	var k := dt * 10.0 / 60.0
	for a in w.factions:
		if not a.alive:
			continue
		for i in range(a.offers.size() - 1, -1, -1):
			if w.time > a.offers[i].until:
				a.offers.remove_at(i)
		for b in w.factions:
			if b.id <= a.id or not b.alive:
				continue
			var goal := base_mood(a, b) + a.bonus("diplomacy") + b.bonus("diplomacy")
			for q: String in KINDS:
				if a.treaty[b.id].get(q, false):
					goal += WARMTH[q]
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

func _tell(fid: int, key: String, args: Dictionary) -> void:
	if not w.factions[fid].ai:
		w.note.emit(fid, "diplomacy", key, args, Vector2.ZERO)

## Bereitschaft einer KI, einen Vorschlag anzunehmen (>= 0 = ja).
## Ein gutes Verhaeltnis, eine Beigabe und der Ruhm des Bittstellers ueberzeugen.
func willingness(ai_: Faction, from: Faction, kind: String, gold: float) -> float:
	if not NEEDS.has(kind):
		return -1.0
	var v: float = rel(ai_.id, from.id) - NEEDS[kind] + minf(gold / 60.0, 35.0)
	if kind == "trade":
		return v + (PERSONA.get(ai_.persona, PERSONA.builder).trade - 1.0) * 30.0
	return v + clampf((from.fame - ai_.fame) / 40.0, -8.0, 12.0)

func command(f: Faction, c: Dictionary) -> String:
	if c.do == "answer":
		return _answer(f, c)
	var to: int = c.get("to", -1)
	var g := w.faction(to)
	if g == null or not g.alive or to == f.id:
		return "err.unknown"
	match c.do:
		"cancel":
			if not (c.kind in KINDS) or not f.treaty[to].get(c.kind, false):
				return "err.unknown"
			set_treaty(f.id, to, c.kind, false)
			change(f.id, to, -15.0)
			_tell(to, "n.cancel", {"f": f.name, "k": "tr." + c.kind})
			return ""
		"gift":
			var v := clampf(c.gold, 0.0, 100000.0)
			if f.money < v or v < 50.0:
				return "err.cost"
			gift(f, g, v)
			return ""
		"offer":
			var kind: String = c.kind
			var gold := clampf(c.get("gold", 0.0), 0.0, maxf(f.money, 0.0))
			if not (kind in KINDS):
				return "err.unknown"
			if f.treaty[to].get(kind, false):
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
			push_offer(g, f, kind, gold)
			return ""
	return "err.unknown"

func gift(from: Faction, to: Faction, v: float) -> void:
	from.money -= v
	to.money += v
	change(from.id, to.id, minf(30.0, v / 90.0))
	_tell(to.id, "n.gift", {"f": from.name, "v": v})

func _answer(f: Faction, c: Dictionary) -> String:
	for i in f.offers.size():
		var o: Dictionary = f.offers[i]
		if o.id == c.id:
			f.offers.remove_at(i)
			var g := w.factions[o.from]
			if c.yes:
				_accept(g, f, o.kind, o.gold)
			else:
				change(f.id, g.id, -4.0)
				_tell(g.id, "n.declined", {"f": f.name, "k": "tr." + o.kind})
			return ""
	return "err.unknown"

func push_offer(to: Faction, from: Faction, kind: String, gold: float) -> void:
	for o in to.offers:
		if o.from == from.id and o.kind == kind:
			return
	to.offers.append({"id": _next, "from": from.id, "kind": kind, "gold": gold, "until": w.time + 180.0})
	_next += 1
	w.note.emit(to.id, "diplomacy", "n.offer", {"f": from.name, "k": "tr." + kind}, Vector2.ZERO)

## Vorschlag von a wird durch b angenommen; Gold fliesst von a an b.
func _accept(a: Faction, b: Faction, kind: String, gold: float) -> void:
	gold = minf(gold, maxf(a.money, 0.0))
	a.money -= gold
	b.money += gold
	set_treaty(a.id, b.id, kind, true)
	change(a.id, b.id, 8.0)
	_tell(a.id, "n.treaty", {"f": b.name, "k": "tr." + kind})
	_tell(b.id, "n.treaty", {"f": a.name, "k": "tr." + kind})
	w.story.on_event("treaty", a.id, kind)
	w.story.on_event("treaty", b.id, kind)

func save() -> int:
	return _next

func restore(v: int) -> void:
	_next = v
