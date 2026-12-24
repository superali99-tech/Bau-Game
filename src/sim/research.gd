class_name Research
extends RefCounted
## Forschungsbaum: Schulen, Bibliotheken, Skriptorien und befreundete Statthalter liefern Punkte.

const RATE := 4.0
var w: GameWorld

func _init(world: GameWorld) -> void:
	w = world

func can_start(f: Faction, id: String) -> bool:
	if f.techs.has(id):
		return false
	for r in DB.research[id].get("req", []):
		if not f.techs.has(r):
			return false
	return true

func step(f: Faction, dt: float) -> void:
	var a := w.eco.agg(f.id)
	if a.is_empty() or f.ai:
		return
	f.tech_rate = a.research * RATE + (2.0 if f.total_pop() >= 40 else 0.0) + w.dip.knowledge(f)
	if f.tech_now == "":
		return
	f.tech_pts += f.tech_rate * dt / 60.0
	if f.free_build:
		f.tech_pts += 5.0 * dt
	if f.tech_pts >= DB.research[f.tech_now].cost:
		var id := f.tech_now
		f.tech_pts = 0.0
		f.tech_now = ""
		grant(f, id)
		w.note.emit(f.id, "research", "n.research", {"r": "r." + id}, Vector2.ZERO)
		w.story.on_event("research", f.id, id)
		# weiter mit dem vorgemerkten Zweig
		var q: Array = f.brain.get("techq", [])
		while q.size() > 0:
			var nx: String = q.pop_front()
			if can_start(f, nx):
				f.tech_now = nx
				break

func grant(f: Faction, id: String) -> void:
	f.techs[id] = true
	sum(f.eff, id)
	var e: Dictionary = DB.research[id].eff
	if e.has("radius") or e.has("water"):
		w.ppl.water_dirty = true
		for b in w.own(f.id):
			if b.is_house():
				w.ppl.mark_house(b)

## Zaehlt die Wirkung einer Entdeckung zu den bisherigen Boni.
static func sum(eff: Dictionary, id: String) -> void:
	var e: Dictionary = DB.research[id].eff
	for k in e:
		if k == "level":
			eff[k] = maxf(eff.get(k, 1.0), e[k])
		else:
			eff[k] = eff.get(k, 0.0) + e[k]

func command(f: Faction, c: Dictionary) -> String:
	var id: String = c.tech
	if not DB.research.has(id) or f.techs.has(id):
		return "err.unknown"
	if can_start(f, id):
		if f.tech_now != id:
			if f.tech_now != "":
				f.tech_pts *= 0.5
			f.tech_now = id
			f.brain["techq"] = []
		return ""
	# Weg dorthin vormerken
	var chain := []
	_chain(f, id, chain)
	f.brain["techq"] = chain.slice(1)
	if f.tech_now == "" or f.tech_now != chain[0]:
		f.tech_now = chain[0]
	return ""

func _chain(f: Faction, id: String, out: Array) -> void:
	if f.techs.has(id) or out.has(id):
		return
	for r in DB.research[id].get("req", []):
		_chain(f, r, out)
	out.append(id)
