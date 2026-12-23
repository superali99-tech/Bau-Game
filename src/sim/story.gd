class_name Story
extends RefCounted
## Kampagne und Einstiegsaufgaben: Kapitel mit Zielen aus data/campaign.json.

signal chapter_started(ch: Dictionary)
signal chapter_done(ch: Dictionary)
signal goals_changed

var w: GameWorld
var on := false
var chapter := ""
var count := {}               ## "ereignis/was" -> Anzahl seit Kapitelbeginn
var total := {}               ## dito, seit Spielbeginn
var given := {}               ## Lieferziele: Ware -> geliefert
var progress: Array = []      ## je Ziel [ist, soll]
var finished: Array = []
var wait := 0.0
var timers: Array = []        ## [Zeitpunkt, Aktion]

func _init(world: GameWorld) -> void:
	w = world

func current() -> Dictionary:
	return DB.campaign.get("chapters", {}).get(chapter, {})

func start(id: String) -> void:
	chapter = id
	on = DB.campaign.get("chapters", {}).has(id)
	if not on:
		goals_changed.emit()
		return
	count = {}
	given = {}
	progress = []
	wait = 0.0
	var ch := current()
	for u: String in ch.get("unlock", []):
		for f in _players():
			f.unlocked[u] = true
	for a: Dictionary in ch.get("events", []):
		timers.append([w.time + float(a.after), a])
	_measure()
	chapter_started.emit(ch)
	goals_changed.emit()

func _players() -> Array[Faction]:
	var r: Array[Faction] = []
	for f in w.factions:
		if not f.ai and not f.npc:
			r.append(f)
	return r

func on_event(kind: String, fid: int, what: String, n := 1.0) -> void:
	if fid < 0 or fid >= w.factions.size() or w.factions[fid].ai or w.factions[fid].npc:
		return
	for k in [kind, kind + "/" + what]:
		count[k] = count.get(k, 0.0) + n
		total[k] = total.get(k, 0.0) + n

func _value(g: Dictionary) -> float:
	var f := _players()[0]
	match g.type:
		"count":
			var c := 0
			for t in (g.what if g.what is Array else [g.what]):
				c += w.count(f.id, t, true)
			return c
		"linked":
			var c := 0
			for b in w.blist:
				if b.fid == f.id and b.type == g.what and b.done and b.dist >= 0.0:
					c += 1
			return c
		"pop":
			return f.total_pop() if int(g.tier) == 0 else f.pop[int(g.tier) - 1]
		"stock":
			return floorf(f.amount(g.what))
		"money":
			return f.money
		"income":
			return f.income - f.expense
		"happy":
			return f.avg_happy() if f.total_pop() > 0 else 0.0
		"fame":
			return f.fame
		"event":
			return (total if g.get("ever", false) else count).get(g.kind + ("/" + g.what if g.has("what") else ""), 0.0)
		"deliver":
			return given.get(g.what, 0.0)
		"rule":
			return f.rules.size()
		"research":
			return f.techs.size()
		"islands":
			return f.islands.size()
		"resolve":
			# Rivale ausgeschaltet oder vertraglich gebunden
			var o := w.faction(int(g.get("who", 1)))
			if o == null or not o.alive or o.npc:
				return 1.0
			return 1.0 if f.allied(o.id) or f.treaty.get(o.id, {}).get("nap", false) else 0.0
		"norai":
			for s in w.mil.list:
				if w.factions[s.fid].npc:
					return 0.0
			return 1.0 if count.get("raidstart", 0.0) > 0.0 else 0.0
	return 0.0

func _measure() -> bool:
	var all := true
	var goals: Array = current().get("goals", [])
	var changed := progress.size() != goals.size()
	progress.resize(goals.size())
	for i in goals.size():
		var g: Dictionary = goals[i]
		var need: float = g.get("n", 1)
		var old: Array = progress[i] if progress[i] is Array else [0.0, need]
		var v := minf(_value(g), need)
		# Erreichtes bleibt erreicht, ausser bei laufenden Werten
		if old[0] >= need and g.get("keep", true):
			v = need
		if floorf(v) != floorf(old[0]):
			changed = true
		progress[i] = [v, need]
		if v < need:
			all = false
	if changed:
		goals_changed.emit()
	return all and goals.size() > 0

func step(dt: float) -> void:
	for i in range(timers.size() - 1, -1, -1):
		if w.time >= timers[i][0]:
			var a: Dictionary = timers[i][1]
			timers.remove_at(i)
			_action(a)
	if not on:
		return
	if wait > 0.0:
		wait -= dt
		if wait <= 0.0:
			var nx: String = current().get("next", "")
			start(nx)
		return
	if _measure():
		var ch := current()
		finished.append(chapter)
		for f in _players():
			var r: Dictionary = ch.get("reward", {})
			for g in r:
				if g == "money":
					f.money += r[g]
				elif g == "fame":
					f.fame_extra += r[g]
				else:
					f.add(g, r[g])
		chapter_done.emit(ch)
		wait = 5.0

func _action(a: Dictionary) -> void:
	match a.do:
		"raid":
			count["raidstart"] = count.get("raidstart", 0.0) + 1.0
			w.ev.raid(_players()[0], a.get("scale", 1.0))
		"war":
			var o := w.faction(int(a.get("who", 1)))
			if o and o.alive and not o.npc and not o.at_war(0):
				w.dip.declare(o.id, 0)
		"mood":
			w.dip.change(0, int(a.get("who", 1)), a.v)
		"note":
			w.note.emit(0, "quest", a.key, {}, Vector2.ZERO)

func command(f: Faction, c: Dictionary) -> String:
	match c.act:
		"deliver":
			for g: Dictionary in current().get("goals", []):
				if g.type == "deliver" and g.what == c.good:
					var left: float = g.n - given.get(g.what, 0.0)
					var v := minf(left, floorf(f.amount(g.what)))
					if v < 1.0:
						return "err.cost"
					f.stock[g.what] -= v
					given[g.what] = given.get(g.what, 0.0) + v
					_measure()
					goals_changed.emit()
					return ""
			return "err.unknown"
		"skip":
			on = false
			chapter = ""
			goals_changed.emit()
			return ""
	return "err.unknown"

func save() -> Dictionary:
	return {"on": on, "chapter": chapter, "count": count, "total": total, "given": given, "progress": progress, "finished": finished, "wait": wait, "timers": timers}

func restore(o: Dictionary) -> void:
	for k in o:
		set(k, o[k])
