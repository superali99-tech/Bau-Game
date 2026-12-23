extends Node
## Automatische Pruefung der Simulation. Aufruf: godot --headless --path . res://tests/test_sim.tscn [-- only=militaer]

var bad := 0
var n := 0

func ok(c: bool, what: String, info: Variant = null) -> void:
	n += 1
	if not c:
		bad += 1
		print("  FEHLER: ", what, "" if info == null else "  (%s)" % [info])

func eq(a: Variant, b: Variant, what: String) -> void:
	ok(a == b, what, "ist %s, soll %s" % [a, b])

func _ready() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
	for t in ["daten", "bauen", "wirtschaft", "haeuser", "wasser", "handel", "forschung", "diplomatie", "militaer", "ereignisse", "kampagne", "gleichlauf", "modi"]:
		if only != "" and not t in only.split(","):
			continue
		var a := Time.get_ticks_msec()
		var b := bad
		call("t_" + t)
		print("%-12s %s  (%d ms)" % [t, "ok" if bad == b else "FEHLER", Time.get_ticks_msec() - a])
	print("ERGEBNIS: %d Pruefungen, %d Fehler" % [n, bad])
	get_tree().quit(1 if bad > 0 else 0)

func make(cfg := {}) -> GameWorld:
	var c := {"mode": "endless", "map": "hesperia", "ai": 0, "seed": 3, "pirates": false, "events": false, "quests": false, "players": [{"name": "Test", "color": 0}]}
	c.merge(cfg, true)
	return WorldSetup.create(c)

func run(w: GameWorld, seconds: float) -> void:
	for i in int(seconds / GameWorld.DT):
		w.tick()

func rich(f: Faction) -> void:
	f.money = 500000.0
	f.all_unlocked = true
	for g in DB.good_ids:
		f.stock[g] = 5000.0

# ---------------------------------------------------------------- Daten

func t_daten() -> void:
	ok(DB.good_ids.size() > 50, "mehr als 50 Waren", DB.good_ids.size())
	eq(DB.tiers.size(), 5, "fuenf Bevoelkerungsstufen")
	var made := {}
	for id in DB.build_ids:
		var d: Dictionary = DB.buildings[id]
		for part in ["cost", "in", "out"]:
			for g in d[part]:
				ok(g == "money" or DB.goods.has(g), "Ware %s in %s" % [g, id])
		for g in d.out:
			made[g] = true
		if not d.kind in ["road", "house", "aqueduct", "wall"]:
			ok(ResourceLoader.exists("res://assets/models/buildings/%s.glb" % id), "Modell " + id)
		for q in ["b." + id, "bd." + id]:
			ok(Loc.t(q) != q, "Text " + q)
	for t in 5:
		for part in ["basic", "comfort"]:
			for g in DB.tiers[t][part].goods:
				ok(made.has(g) or DB.goods[g].cat == "import", "Ware %s fuer Stufe %d herstellbar" % [g, t + 1])
	for id in DB.research:
		for r in DB.research[id].get("req", []):
			ok(DB.research.has(r), "Voraussetzung %s" % r)
	for m in ["hesperia", "cyclades", "magna"]:
		var map := MapData.load_map(m)
		ok(map.starts.size() >= 3, "Startplaetze " + m)
		for s in map.starts:
			var near := {}
			for d in map.deposits:
				if d.island == s.island:
					var v := Vector2(d.cell[0] - s.cell[0], d.cell[1] - s.cell[1]).length()
					near[d.type] = minf(near.get(d.type, INF), v)
			ok(near.get("clay", INF) < 60.0 and near.get("stone", INF) < 75.0, "%s: Ton und Stein nahe Start %s" % [m, s.island], near)

# ---------------------------------------------------------------- Bauen

func t_bauen() -> void:
	var w := make()
	var f := w.factions[0]
	var h := w.market.main_harbor(f)
	ok(h != null, "Starthafen")
	ok(w.count(0, "house") >= 3, "Startsiedlung hat Haeuser")
	eq(w.execute(0, {"do": "place", "type": "temple", "x": 510, "z": 680, "rot": 0}), "err.locked", "gesperrtes Gebaeude")
	eq(w.execute(0, {"do": "place", "type": "house", "x": 30, "z": 30, "rot": 0}), "err.water", "Bau im Wasser")
	var isl: Dictionary = w.map.islands[1]
	var c: Array = isl.center
	var e := w.execute(0, {"do": "place", "type": "house", "x": int(c[0]), "z": int(c[1]), "rot": 0})
	ok(e in ["err.unowned", "err.rock", "err.slope", "err.river"], "Bau auf fremder Insel", e)
	var s := w.find_near(f, "market", 514, 690, 0, 40)
	ok(not s.is_empty(), "Bauplatz Markt")
	var money := f.money
	var planks := f.amount("planks")
	eq(w.execute(0, {"do": "place", "type": "market", "x": s.x, "z": s.z, "rot": s.rot}), "", "Markt bauen")
	eq(money - f.money, 300.0, "Marktkosten Geld")
	eq(planks - f.amount("planks"), 10.0, "Marktkosten Bretter")
	var b := w.building_at(s.x, s.z)
	ok(b != null and b.type == "market" and not b.done, "Markt im Bau")
	eq(w.execute(0, {"do": "place", "type": "house", "x": s.x, "z": s.z, "rot": 0}), "err.occupied", "Platz belegt")
	run(w, 40.0)
	ok(b.done, "Markt fertig")
	for z in range(b.cz, b.cz + b.d + 1):
		for x in range(b.cx, b.cx + b.w + 1):
			ok(absf(w.map.h[z * GameWorld.N + x] - b.y) < 0.02, "Baugrund eben")
	var s2 := w.find_near(f, "market", s.x + 30, s.z - 30, 1, 40)
	eq(w.execute(0, {"do": "move", "id": b.id, "x": s2.x, "z": s2.z, "rot": s2.rot}), "", "Markt verschieben")
	ok(w.building_at(s.x, s.z) == null and w.building_at(s2.x, s2.z) == b, "Markt steht am neuen Platz")
	money = f.money
	eq(w.execute(0, {"do": "raze", "ids": [b.id]}), "", "Abriss")
	ok(w.building_at(s2.x, s2.z) == null and f.money > money, "Abriss erstattet Geld")
	eq(w.execute(0, {"do": "raze", "ids": [h.id]}), "err.lastharbor", "letzter Hafen bleibt")
	# Strassen und Mauern
	rich(f)
	var a := Vector2i(s.x, s.z)
	var z2 := a + Vector2i(14, 9)
	var cells := w.mil.nav.draft(a, z2, func(i: int) -> bool: return w.road_ok(f, i) == "")
	ok(cells.size() > 14, "Strassenverlauf", cells.size())
	eq(w.execute(0, {"do": "road", "cells": cells, "kind": 1}), "", "Weg bauen")
	eq(w.road[cells[3]] & 3, 1, "Weg liegt")
	eq(w.execute(0, {"do": "road", "cells": cells, "kind": 2}), "", "Weg pflastern")
	eq(w.road[cells[3]] & 3, 2, "Pflaster liegt")
	eq(w.execute(0, {"do": "raze", "ids": [], "cells": [cells[3]]}), "", "Weg abreissen")
	eq(w.road[cells[3]], 0, "Weg entfernt")
	var ws := w.find_near(f, "temple", s.x - 20, s.z - 20, 0, 40)
	var wc := PackedInt32Array()
	for i in 6:
		wc.append(ws.z * GameWorld.N + ws.x + i)
	eq(w.execute(0, {"do": "wall", "cells": wc}), "", "Mauer bauen")
	ok(w.building_at(ws.x + 2, ws.z).type == "wall", "Mauer steht")
	eq(w.can_place(f, "gate", ws.x + 1, ws.z, 0), "", "Tor in Mauer erlaubt")
	eq(w.execute(0, {"do": "place", "type": "gate", "x": ws.x + 1, "z": ws.z, "rot": 0}), "", "Tor in Mauer")
	ok(w.building_at(ws.x + 2, ws.z).type == "gate", "Tor ersetzt Mauer")
	# einmalige Bauten
	var p1 := w.find_near(f, "palace", 514, 670, 0, 60)
	if ok2(not p1.is_empty(), "Platz fuer Palast"):
		eq(w.execute(0, {"do": "place", "type": "palace", "x": p1.x, "z": p1.z, "rot": 0}), "", "Palast")
		var p2 := w.find_near(f, "palace", p1.x + 16, p1.z, 0, 60)
		eq(w.execute(0, {"do": "place", "type": "palace", "x": p2.x, "z": p2.z, "rot": 0}), "err.unique", "zweiter Palast")
	w.dispose()

func ok2(c: bool, what: String) -> bool:
	ok(c, what)
	return c

# ---------------------------------------------------------------- Wirtschaft

func t_wirtschaft() -> void:
	var w := make()
	var f := w.factions[0]
	var p := TownPlanner.of(w, f)
	var l := p.put("lumberjack")
	var m := p.put("sawmill")
	ok(l != null and m != null, "Holzfaeller und Saegewerk")
	for i in 3:
		TownPlanner.of(w, f).put("house")
	f.stock["wood"] = 0.0
	var planks := f.amount("planks")
	run(w, 300.0)
	ok(l.dist > 0.0, "Holzfaeller angebunden", l.dist)
	ok(l.made > 5.0, "Holz erzeugt", l.made)
	ok(f.amount("planks") > planks, "Bretter eingelagert", [f.amount("planks"), planks, m.why])
	eq(w.execute(0, {"do": "pause", "ids": [m.id], "on": true}), "", "Pause")
	var made := m.made
	run(w, 60.0)
	eq(m.made, made, "pausierter Betrieb ruht")
	w.execute(0, {"do": "pause", "ids": [m.id], "on": false})
	rich(f)
	f.techs["x"] = true
	f.eff["level"] = 3
	eq(w.execute(0, {"do": "upgrade", "ids": [l.id]}), "", "Betrieb ausbauen")
	eq(l.level, 2, "Ausbaustufe 2")
	# Strasse weg -> kein Transport
	var cut := PackedInt32Array()
	for i in w.net.perimeter(l):
		if w.road[i] != 0:
			cut.append(i)
	w.execute(0, {"do": "raze", "cells": cut, "ids": []})
	run(w, 1.0)
	ok(l.dist < 0.0, "abgeschnitten", l.dist)
	# Steuern wirken
	var inc := f.income
	for t in 5:
		w.execute(0, {"do": "tax", "tier": t, "step": 6})
	run(w, 5.0)
	ok(f.income > inc * 1.5, "hoehere Steuern bringen mehr", [inc, f.income])
	w.dispose()

func t_haeuser() -> void:
	var w := make()
	var f := w.factions[0]
	var h: Building = null
	for b in w.blist:
		if b.is_house():
			h = b
	run(w, 5.0)
	ok(h.sv.get("market", 0) == 1 and h.sv.get("water", 0) == 1, "Markt und Brunnen versorgen", h.sv)
	for g in ["grain", "fish", "tunics"]:
		f.stock[g] = 80.0
	var s := TownPlanner.of(w, f).put("shrine", 1, true, Vector2i(h.cx, h.cz))
	ok(s != null, "Schrein")
	for i in 60:
		run(w, 4.0)
		for g in ["grain", "fish", "tunics"]:
			f.stock[g] = 80.0
	eq(h.pop, 8, "Haus voll")
	ok(f.happy[0] > 70.0, "zufriedene Bauern", f.happy[0])
	ok(h.can_up, "Haus kann aufsteigen", [h.basic, h.comfort])
	f.stock["bricks"] = 20.0
	eq(w.execute(0, {"do": "upgrade", "ids": [h.id]}), "", "Haus aufwerten")
	eq(h.tier, 2, "Handwerkerhaus")
	ok(f.unlocked.has("sheep_farm") or f.pop[0] < 40, "Freischaltung nach Bevoelkerung")
	# hohe Steuern machen unzufrieden
	var before: float = f.happy[0]
	w.execute(0, {"do": "tax", "tier": 0, "step": 6})
	run(w, 60.0)
	ok(f.happy[0] < before - 15.0, "hohe Steuern druecken die Stimmung", [before, f.happy[0]])
	w.dispose()

func t_wasser() -> void:
	var w := make()
	var f := w.factions[0]
	rich(f)
	var p := TownPlanner.of(w, f)
	var c := p.put("castellum", 1, true)
	var q := TownPlanner.of(w, f).put("spring", 1, true)
	if not ok2(c != null and q != null, "Quelle und Kastell"):
		return
	run(w, 2.0)
	ok(not w.ppl.is_fed(c), "ohne Leitung trocken")
	var line := w.mil.nav.draft(q.door_cell(), Vector2i(c.cx + 1, c.cz - 1), func(i: int) -> bool: return w.aqua_ok(f, i) == "")
	ok(line.size() > 3, "Leitungsverlauf", line.size())
	eq(w.execute(0, {"do": "aqueduct", "cells": line}), "", "Aquaedukt bauen")
	run(w, 1.0)
	ok(w.ppl.is_fed(c), "Kastell gespeist")
	var fo := TownPlanner.of(w, f).put("fountain", 1, true, Vector2i(c.cx, c.cz))
	run(w, 3.0)
	ok(fo.active, "Zierbrunnen laeuft", fo.why)
	w.execute(0, {"do": "raze", "ids": [], "cells": [line[line.size() / 2]]})
	run(w, 3.0)
	ok(not fo.active, "unterbrochene Leitung legt Brunnen trocken")
	w.dispose()

# ---------------------------------------------------------------- Handel

func t_handel() -> void:
	var w := make()
	var f := w.factions[0]
	f.stock["planks"] = 70.0
	var p0 := w.market.sell_price(f, "planks")
	var money := f.money
	eq(w.execute(0, {"do": "sell_now", "good": "planks", "amount": 40}), "", "Sofortverkauf")
	ok(f.money > money, "Erloes")
	ok(w.market.sell_price(f, "planks") < p0, "Preis faellt durch Angebot", [p0, w.market.sell_price(f, "planks")])
	var b0 := w.market.buy_price(f, "iron")
	eq(w.execute(0, {"do": "buy_now", "good": "iron", "amount": 40}), "", "Sofortkauf")
	ok(w.market.buy_price(f, "iron") > b0, "Preis steigt durch Nachfrage")
	eq(f.amount("iron"), 40.0, "Ware geliefert")
	ok(w.market.buy_price(f, "iron") > w.market.sell_price(f, "iron"), "Kauf teurer als Verkauf")
	# Regel und Besuch
	f.stock["planks"] = 78.0
	eq(w.execute(0, {"do": "rule", "good": "planks", "mode": 1, "limit": 30}), "", "Handelsregel")
	run(w, 200.0)
	ok(f.amount("planks") < 60.0, "Haendler kauft Ueberschuss", f.amount("planks"))
	ok(f.amount("planks") >= 30.0, "Mindestbestand bleibt")
	# Route
	w.market.add_ship(f, "trader")
	var r: Dictionary = f.routes[0]
	f.stock["planks"] = 78.0
	eq(w.execute(0, {"do": "route", "id": r.id, "city": "roma", "sell": [["planks", 20]], "buy": [["iron", 10]]}), "", "Route")
	run(w, 700.0)
	ok(r.trips >= 1, "Route abgeschlossen", r)
	ok(r.profit != 0.0, "Route bringt Geld")
	w.dispose()

func t_forschung() -> void:
	var w := make()
	var f := w.factions[0]
	var first := ""
	for id in DB.research:
		if w.sci.can_start(f, id):
			first = id
			break
	ok(first != "", "Forschung waehlbar")
	eq(w.execute(0, {"do": "research", "tech": first}), "", "Forschung starten")
	f.tech_pts = 1e6
	run(w, 3.0)
	ok(f.techs.has(first), "Forschung abgeschlossen")
	var e: Dictionary = DB.research[first].eff
	for k in e:
		ok(f.eff.get(k, 0.0) != 0.0, "Wirkung " + k)
	w.dispose()

func t_diplomatie() -> void:
	var w := make({"ai": 3})
	var f := w.factions[0]
	f.money = 100000.0
	var g := w.factions[2]
	var r := w.dip.rel(0, 2)
	eq(w.execute(0, {"do": "gift", "to": 2, "gold": 3000}), "", "Geschenk")
	ok(w.dip.rel(0, 2) > r, "Geschenk hebt Beziehung")
	w.dip.change(0, 2, 60.0)
	eq(w.execute(0, {"do": "offer", "to": 2, "kind": "trade", "gold": 0}), "", "Handelsvertrag")
	ok(f.treaty[2].get("trade", false) and g.treaty[0].get("trade", false), "Vertrag gilt beidseitig")
	run(w, 25.0)
	eq(w.execute(0, {"do": "offer", "to": 2, "kind": "ally", "gold": 0}), "", "Buendnis")
	eq(w.execute(0, {"do": "declare", "to": 1}), "", "Kriegserklaerung")
	ok(f.at_war(1), "Krieg")
	eq(w.execute(0, {"do": "declare", "to": 1}), "err.already", "doppelte Kriegserklaerung")
	w.dip.make_peace(0, 1)
	ok(not f.at_war(1), "Frieden")
	eq(w.execute(0, {"do": "declare", "to": 1}), "err.truce", "Waffenruhe")
	w.dip._push_offer(f, w.factions[1], "tribute", 500.0)
	var money := f.money
	eq(w.execute(0, {"do": "answer", "id": f.offers[0].id, "yes": true}), "", "Tribut zahlen")
	ok(f.money < money - 400.0, "Tribut abgebucht")
	w.dispose()

# ---------------------------------------------------------------- Militaer

func t_militaer() -> void:
	var w := make({"ai": 2})
	var f := w.factions[0]
	var g := w.factions[1]
	rich(f)
	f.free_build = true
	var c := TownPlanner.of(w, f).put("castra", 1, true)
	ok(c != null, "Militaerlager")
	eq(w.execute(0, {"do": "train", "b": c.id, "unit": "legion"}), "", "Legion ausbilden")
	run(w, 10.0)
	eq(w.mil.of(0).size(), 1, "Legion steht")
	var s := w.mil.of(0)[0]
	var h := w.market.main_harbor(g)
	for i in 9:
		w.mil.spawn(0, "legion", s.x + i * 8.0, s.z)
	w.mil.spawn(0, "ballista", s.x, s.z + 12.0)
	w.mil.spawn(0, "archers", s.x + 12.0, s.z + 12.0)
	eq(w.execute(0, {"do": "declare", "to": 1}), "", "Krieg erklaeren")
	# Verteidiger
	for i in 3:
		var q := w.mil.nav.front(h, -20.0)
		w.mil.spawn(1, "auxilia", q.x + i * 10.0, q.y)
	var ids := []
	for q in w.mil.of(0):
		ids.append(q.id)
	var t := w.mil.nav.front(h, -12.0)
	eq(w.execute(0, {"do": "order", "ids": ids, "x": t.x, "z": t.y, "attack": true}), "", "Angriffsbefehl")
	var sea := false
	var rid: int = g.home
	for i in 60:
		run(w, 10.0)
		for q in w.mil.of(0):
			if q.at_sea:
				sea = true
		if w.owner[rid] == 0:
			break
	ok(sea, "Truppen setzen ueber")
	eq(w.owner[rid], 0, "Insel erobert nach %.0f s" % w.time)
	ok(not g.alive or g.islands.size() > 0, "Besiegter ausgeschieden")
	ok(f.islands.has(rid), "Insel im Besitz")
	for b in w.own(0):
		if b.fid != 0:
			ok(false, "Besitzerliste stimmt")
			break
	# Seeschlacht
	var hb := w.market.main_harbor(f)
	var a := w.mil.nav.front(hb, 60.0)
	var x := w.mil.spawn(0, "trireme", a.x, a.y)
	w.execute(0, {"do": "declare", "to": 2})
	var y := w.mil.spawn(2, "liburna", a.x + 60.0, a.y + 20.0)
	w.execute(0, {"do": "order", "ids": [x.id], "x": y.x, "z": y.z, "attack": true, "tq": y.id})
	run(w, 90.0)
	ok(not w.mil.squads.has(y.id) and w.mil.squads.has(x.id), "Trireme versenkt Liburne")
	# Wachturm
	var tw := TownPlanner.of(w, f).put("tower", 1, true)
	if ok2(tw != null, "Wachturm"):
		var tc := tw.center()
		var en := w.mil.spawn(2, "auxilia", tc.x + 24.0, tc.y + 10.0)
		var hp := en.hp
		run(w, 6.0)
		ok(not w.mil.squads.has(en.id) or en.hp < hp, "Turm schiesst")
	w.dispose()

func t_ereignisse() -> void:
	var w := make({"events": true, "pirates": true, "quests": true})
	var f := w.factions[0]
	rich(f)
	var kinds := {}
	for i in 400:
		w.weather_t = 0.0
		run(w, 1.0)
		kinds[w.weather_kind] = true
		w.time += 20.0
	ok(kinds.size() >= 4, "Wetter wechselt", kinds.keys())
	var b: Building = null
	for q in w.blist:
		if q.is_house():
			b = q
	w.ev.ignite(b)
	ok(b.fire > 0.0, "Haus brennt")
	run(w, 90.0)
	ok(b.ruin or b.fire == 0.0, "Feuer endet")
	if b.ruin:
		eq(w.execute(0, {"do": "repair", "id": b.id}), "", "Wiederaufbau")
		ok(not b.ruin, "Ruine beseitigt")
	eq(w.execute(0, {"do": "fest"}), "", "Fest")
	ok(f.fest > 0.0, "Fest laeuft")
	eq(w.execute(0, {"do": "fest"}), "err.festwait", "naechstes Fest erst spaeter")
	f.quest = {"good": "wood", "qty": 5.0, "from": "roma", "gold": 100.0, "fame": 5.0, "until": w.time + 100.0, "on": true}
	var m := f.money
	eq(w.execute(0, {"do": "quest", "act": "deliver"}), "", "Auftrag erfuellen")
	ok(f.money >= m + 90.0, "Belohnung")
	w.ev.raid(f, 1.0)
	ok(w.mil.of(w.ev.pirate_faction().id).size() > 0, "Piraten kommen")
	run(w, 200.0)
	ok(w.market.main_harbor(f) != null, "Hafen ueberlebt")
	w.dispose()

func t_kampagne() -> void:
	var w := make({"mode": "campaign", "ai": 3, "pirates": true, "events": true})
	var f := w.factions[0]
	ok(w.story.on and w.story.chapter == "c1", "Kapitel 1 laeuft")
	rich(f)
	f.money = 2.0e6
	f.free_build = true
	TownPlanner.of(w, f).put("market", 1, true)
	var plan := ["well", "lumberjack", "lumberjack", "sawmill", "fishery", "grain_farm", "shrine", "sheep_farm", "weaver", "stone_quarry", "clay_pit", "charcoal_kiln", "brickworks", "shipyard", "tower", "tower", "castra",
		"marble_quarry", "temple", "theater", "amphitheater", "palace", "colosseum"]
	for t in plan:
		if TownPlanner.of(w, f).put(t, 1, true) == null:
			ok(false, "Bauplatz " + t)
	for i in 14:
		TownPlanner.of(w, f).put("house", 1, true)
	for t in [2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 4, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5]:
		TownPlanner.of(w, f).put("house", t, true)
	var seen := {}
	var done := [false]
	w.story.chapter_done.connect(func(ch: Dictionary) -> void:
		if ch.get("final", false):
			done[0] = true)
	for i in 1500:
		run(w, 2.0)
		for g in DB.good_ids:
			f.stock[g] = 5000.0
		if not seen.has(w.story.chapter):
			seen[w.story.chapter] = w.time
			match w.story.chapter:
				"c4":
					w.execute(0, {"do": "rule", "good": "planks", "mode": 1, "limit": 10})
					w.market.add_ship(f, "trader")
					w.execute(0, {"do": "route", "id": f.routes[0].id, "city": "neapolis", "sell": [["planks", 30]], "buy": []})
				"c5":
					var c: Building
					for b in w.own(0):
						if b.type == "castra":
							c = b
					for k in 4:
						w.execute(0, {"do": "train", "b": c.id, "unit": "legion"})
				"c6":
					w.execute(0, {"do": "story", "act": "deliver", "good": "marble"})
				"c7":
					w.dip.make_peace(0, 1)
					w.dip.set_treaty(0, 1, "nap", true)
				"c8":
					var q := TownPlanner.of(w, f).put("castellum", 1, true)
					ok(q != null, "Kastell")
				"c9":
					f.fame_extra += 1000.0
		if w.story.chapter == "c5" and w.story.count.has("raidstart"):
			for s in w.mil.list.duplicate():
				if w.factions[s.fid].npc:
					w.mil.hurt(s, 1e6, 0)
		if w.story.chapter == "":
			break
	ok(done[0], "Kampagne bis zum Ende spielbar", [w.story.chapter, w.story.progress, seen])
	w.dispose()

# ---------------------------------------------------------------- Gleichlauf und Spielstand

func t_gleichlauf() -> void:
	var cfg := {"ai": 4, "pirates": true, "events": true, "quests": true, "seed": 77, "players": [{"name": "A", "color": 0}, {"name": "B", "color": 1}]}
	var a := make(cfg)
	var b := make(cfg)
	var cmds := [[100, 0, {"do": "tax", "tier": 0, "step": 4}], [200, 1, {"do": "sell_now", "good": "planks", "amount": 20}], [300, 0, {"do": "declare", "to": 1}]]
	for i in 6000:
		for c in cmds:
			if c[0] == i:
				a.execute(c[1], c[2].duplicate(true))
				b.execute(c[1], c[2].duplicate(true))
		a.tick()
		b.tick()
	eq(SaveGame.checksum(a), SaveGame.checksum(b), "zwei Rechner laufen gleich")
	b.dispose()
	while a.n % 5 != 4:
		a.tick()
	var raw := SaveGame.to_bytes(a)
	var c := SaveGame.from_bytes(raw)
	ok(c != null, "Spielstand lesbar")
	eq(SaveGame.checksum(a), SaveGame.checksum(c), "Spielstand vollstaendig")
	var first := -1
	for i in 3000:
		a.tick()
		c.tick()
		if first < 0 and i % 50 == 0 and SaveGame.checksum(a) != SaveGame.checksum(c):
			first = i
	eq(first, -1, "nach dem Laden gleicher Verlauf")
	print("    Spielstand %d kB, Gebaeude %d" % [raw.size() / 1024, a.blist.size()])
	# Datei
	ok(SaveGame.write("pruefung", a, "Pruefung", null), "Datei schreiben")
	var m := SaveGame.read_head("pruefung")
	eq(m.get("title", ""), "Pruefung", "Kopf lesen")
	var d := SaveGame.load_world("pruefung")
	ok(d != null and SaveGame.checksum(d) == SaveGame.checksum(a), "Datei laden")
	SaveGame.erase("pruefung")
	a.dispose()
	c.dispose()
	d.dispose()

func t_modi() -> void:
	var w := make({"mode": "creative"})
	ok(w.factions[0].free_build and w.is_unlocked(w.factions[0], "colosseum"), "Kreativmodus frei")
	run(w, 5.0)
	w.dispose()
	w = make({"mode": "sandbox", "map": "magna"})
	ok(w.factions[0].money > 50000.0 and w.is_unlocked(w.factions[0], "temple"), "Sandbox")
	w.dispose()
	var pl := []
	for i in 8:
		pl.append({"name": "S%d" % i, "color": i})
	w = make({"mode": "multi", "map": "cyclades", "players": pl})
	eq(w.factions.size(), 8, "acht Spieler")
	for f in w.factions:
		ok(w.market.main_harbor(f) != null, "Hafen fuer Spieler %d" % f.id)
	run(w, 20.0)
	w.dispose()
	w = WorldSetup.showcase(4)
	ok(w.count(0, "colosseum") == 1 and w.count(0, "house") > 80, "Kulissenstadt", [w.count(0, "colosseum"), w.count(0, "house")])
	w.dispose()
