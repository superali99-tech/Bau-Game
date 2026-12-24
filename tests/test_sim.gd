extends Node
## Automatische Pruefung der Simulation. Aufruf: godot --headless --path . res://tests/test_sim.tscn [-- only=werft]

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
	for t in ["daten", "bauen", "wirtschaft", "haeuser", "wasser", "handel", "forschung", "diplomatie", "werft", "ereignisse", "kampagne", "gleichlauf", "altstand", "modi"]:
		if only != "" and not t in only.split(","):
			continue
		var a := Time.get_ticks_msec()
		var b := bad
		call("t_" + t)
		print("%-12s %s  (%d ms)" % [t, "ok" if bad == b else "FEHLER", Time.get_ticks_msec() - a])
	print("ERGEBNIS: %d Pruefungen, %d Fehler" % [n, bad])
	get_tree().quit(1 if bad > 0 else 0)

func make(cfg := {}) -> GameWorld:
	var c := {"mode": "endless", "map": "hesperia", "ai": 0, "seed": 3, "events": false, "quests": false, "players": [{"name": "Test", "color": 0}]}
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
	var used := {"incense": true}       # grosse Feste verbrauchen Weihrauch
	for id in DB.build_ids:
		for part in ["cost", "in"]:
			for g in DB.buildings[id][part]:
				used[g] = true
	for t in 5:
		for part in ["basic", "comfort"]:
			for g in DB.tiers[t][part].goods:
				used[g] = true
	for id in DB.units:
		eq(DB.units[id].model.get_slice("_", 0), "ship", "nur Schiffe: " + id)
		ok(ResourceLoader.exists("res://assets/models/units/%s.glb" % DB.units[id].model), "Modell " + id)
		for g in DB.units[id].cost:
			used[g] = true
	for g in DB.good_ids:
		ok(made.has(g) or _traded(g, "sell"), "Ware %s herstellbar oder zu kaufen" % g)
		ok(used.has(g) or _traded(g, "buy"), "Ware %s hat einen Zweck" % g)
	for q in ["weapons", "armor"]:
		ok(not DB.goods.has(q), "keine Kriegsware " + q)
	for q in SaveUpgrade.GONE_BUILDINGS:
		ok(not DB.buildings.has(q) and not Loc.has("b." + q), "kein Kriegsgebaeude " + q)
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

## Handelt eine der Staedte mit der Ware?
func _traded(g: String, side: String) -> bool:
	for c in DB.cities:
		if g in DB.cities[c][side]:
			return true
	return false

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
	var cells := w.nav.draft(a, z2, func(i: int) -> bool: return w.road_ok(f, i) == "")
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
	var line := w.nav.draft(q.door_cell(), Vector2i(c.cx + 1, c.cz - 1), func(i: int) -> bool: return w.aqua_ok(f, i) == "")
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
	var income := w.dip.trade_income(f)
	ok(income > 0.0, "Handelsvertrag bringt Geld", income)
	eq(w.execute(0, {"do": "offer", "to": 2, "kind": "ally", "gold": 0}), "", "Buendnis")
	ok(f.allied(2) and g.allied(0), "Buendnis gilt beidseitig")
	ok(w.dip.trade_income(f) > income * 1.4, "Verbuendete handeln mehr", [income, w.dip.trade_income(f)])
	eq(w.execute(0, {"do": "offer", "to": 2, "kind": "friend", "gold": 0}), "dip.wait", "Gesandter braucht eine Pause")
	run(w, 25.0)
	eq(w.dip.knowledge(f), 0.0, "ohne Freundschaft kein Wissen")
	eq(w.execute(0, {"do": "offer", "to": 2, "kind": "friend", "gold": 0}), "", "Freundschaftsvertrag")
	ok(f.befriended(2), "Freundschaft gilt")
	eq(w.dip.knowledge(f), Diplomacy.KNOWLEDGE, "Freunde teilen Wissen")
	var tech := ""
	for id in DB.research:
		if w.sci.can_start(f, id):
			tech = id
			break
	w.execute(0, {"do": "research", "tech": tech})
	run(w, 30.0)
	ok(f.tech_rate >= Diplomacy.KNOWLEDGE and f.tech_pts > 0.0, "Wissen treibt die Forschung", [f.tech_rate, f.tech_pts])
	eq(w.execute(0, {"do": "offer", "to": 2, "kind": "ally", "gold": 0}), "err.already", "doppelter Vertrag")
	eq(w.execute(0, {"do": "cancel", "to": 2, "kind": "ally"}), "", "Buendnis kuendigen")
	ok(not f.allied(2) and not g.allied(0), "Kuendigung gilt beidseitig")
	for c: Dictionary in [{"do": "declare", "to": 1}, {"do": "train", "b": 1, "unit": "legion"}, {"do": "order", "ids": [1], "x": 9.0, "z": 9.0}, {"do": "offer", "to": 1, "kind": "tribute", "gold": 0}, {"do": "offer", "to": 1, "kind": "war", "gold": 0}]:
		eq(w.execute(0, c), "err.unknown", "Kriegsbefehl abgeschafft: %s %s" % [c.do, c.get("kind", "")])
	# schlechte Laune lehnt ab, ein grosszuegiges Beigeld hilft
	w.dip.change(0, 1, -200.0)
	ok(w.dip.willingness(w.factions[1], f, "ally", 0.0) < 0.0, "Fremde wollen kein Buendnis")
	eq(w.execute(0, {"do": "offer", "to": 1, "kind": "ally", "gold": 0}), "dip.no", "Ablehnung")
	# Vorschlag einer KI annehmen und ablehnen
	f.offers.clear()
	w.dip.push_offer(f, w.factions[1], "trade", 200.0)
	w.dip.push_offer(f, w.factions[3], "friend", 0.0)
	eq(f.offers.size(), 2, "zwei Vorschlaege")
	var money := f.money
	w.factions[1].money = 5000.0
	eq(w.execute(0, {"do": "answer", "id": f.offers[0].id, "yes": true}), "", "Vorschlag annehmen")
	ok(f.has_trade(1) and f.money >= money + 199.0, "Vertrag samt Beigabe", f.money - money)
	eq(w.execute(0, {"do": "answer", "id": f.offers[0].id, "yes": false}), "", "Vorschlag ablehnen")
	ok(not f.befriended(3) and f.offers.is_empty(), "Ablehnung ohne Folgen")
	w.dispose()


# ---------------------------------------------------------------- Werft

func t_werft() -> void:
	var w := make({"ai": 1})
	var f := w.factions[0]
	var y := TownPlanner.of(w, f).put("shipyard", 1, true)
	if not ok2(y != null, "Werft"):
		return
	f.money = 0.0
	var build := {"do": "ship_build", "b": y.id, "type": "trader"}
	eq(w.execute(0, build), "err.locked", "Schiff noch gesperrt")
	f.brain["peak"] = [500, 500, 500, 0, 0]
	eq(w.execute(0, build), "err.cost", "Schiff kostet")
	rich(f)
	f.all_unlocked = false
	eq(w.execute(0, build), "err.nopop", "Schiff braucht Mannschaft")
	var need: Array = DB.units.trader.pop
	for i in 4:
		TownPlanner.of(w, f).put("house", int(need[0]), true)
	for b in w.own(0):
		if b.tier == int(need[0]):
			b.pop = 8
	run(w, 1.0)
	var pop := 0
	for b in w.own(0):
		if b.tier == int(need[0]):
			pop += b.pop
	var money := f.money
	eq(w.execute(0, build), "", "Schiff bauen")
	ok(money - f.money >= DB.units.trader.cost.money - 1.0, "Schiff bezahlt", money - f.money)
	var pop2 := 0
	for b in w.own(0):
		if b.tier == int(need[0]):
			pop2 += b.pop
	eq(pop - pop2, int(need[1]), "Mannschaft angeheuert")
	eq(w.execute(0, build), "", "zweites Schiff in der Schlange")
	eq(w.execute(0, {"do": "ship_cancel", "b": y.id}), "", "zweites Schiff abbestellen")
	eq(y.queue.size(), 1, "eins bleibt in Arbeit")
	eq(w.execute(1, {"do": "ship_cancel", "b": y.id}), "err.unknown", "fremde Werft ist tabu")
	eq(w.execute(0, {"do": "ship_build", "b": y.id, "type": "trireme"}), "err.unknown", "keine Kriegsschiffe")
	run(w, DB.units.trader.time + 2.0)
	eq(f.routes.size(), 1, "Schiff vom Stapel gelaufen")
	eq(w.market.upkeep(f), float(DB.units.trader.up), "Unterhalt")
	eq(w.execute(0, {"do": "route_del", "id": f.routes[0].id}), "", "Schiff abwracken")
	eq(f.routes.size(), 0, "Schiff weg")
	w.dispose()

func t_ereignisse() -> void:
	var w := make({"events": true, "quests": true})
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
	# Wachturm verhindert das Uebergreifen
	for tower in [false, true]:
		var v := make({"events": false})
		var a := v.factions[0]
		rich(a)
		var tw: Building = TownPlanner.of(v, a).put("tower", 1, true) if tower else null
		run(v, 3.0)
		var src: Building = null
		for q in v.own(0):
			if q.is_house() and (not tower or v.ev._near(q, "tower")):
				src = q
		if not ok2(src != null, "Haus fuer den Brandversuch"):
			continue
		if tower:
			ok(tw.active, "Turm besetzt", tw.why)
		var hit := 0
		for i in 60:
			for q in v.own(0):
				q.fire = 0.0
				q.hp = q.def.hp
			v.ev._burn.clear()
			v.ev.ignite(src)
			src.fire = 0.9
			v.weather.rain = 0.0
			for k in 60:
				v.ev._fires(0.2)
				src.hp = src.def.hp
				src.fire = 0.9
			hit += v.ev._burn.size() - 1
		if tower:
			eq(hit, 0, "Brand bleibt am Turm auf ein Haus begrenzt")
		else:
			ok(hit > 0, "ohne Turm springt Feuer ueber", hit)
		v.dispose()
	w.dispose()

func t_kampagne() -> void:
	var w := make({"mode": "campaign", "ai": 3, "events": true})
	var f := w.factions[0]
	ok(w.story.on and w.story.chapter == "c1", "Kapitel 1 laeuft")
	rich(f)
	f.money = 2.0e6
	f.free_build = true
	TownPlanner.of(w, f).put("market", 1, true)
	var plan := ["well", "lumberjack", "lumberjack", "sawmill", "fishery", "grain_farm", "shrine", "sheep_farm", "weaver", "stone_quarry", "clay_pit", "charcoal_kiln", "brickworks", "shipyard", "vigiles", "tower", "tower",
		"marble_quarry", "temple", "theater", "amphitheater", "palace", "colosseum"]
	for t in plan:
		if TownPlanner.of(w, f).put(t, 1, true) == null:
			ok(false, "Bauplatz " + t)
	for i in 14:
		TownPlanner.of(w, f).put("house", 1, true)
	for t in [2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 4, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5]:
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
					w.execute(0, {"do": "fest"})
				"c6":
					w.execute(0, {"do": "story", "act": "deliver", "good": "marble"})
				"c7":
					w.dip.change(0, 1, 100.0)
					eq(w.execute(0, {"do": "offer", "to": 1, "kind": "friend", "gold": 0}), "", "Varro als Freund gewinnen")
				"c8":
					var q := TownPlanner.of(w, f).put("castellum", 1, true)
					ok(q != null, "Kastell")
				"c9":
					f.fame_extra += 1000.0
		if w.story.chapter == "":
			break
	seen.erase("")
	eq(seen.size(), 9, "alle neun Kapitel gesehen")
	ok(done[0], "Kampagne bis zum Ende spielbar", [w.story.chapter, w.story.progress, seen])
	w.dispose()

# ---------------------------------------------------------------- Gleichlauf und Spielstand

func t_gleichlauf() -> void:
	var cfg := {"ai": 4, "events": true, "quests": true, "seed": 77, "players": [{"name": "A", "color": 0}, {"name": "B", "color": 1}]}
	var a := make(cfg)
	var b := make(cfg)
	var cmds := [[100, 0, {"do": "tax", "tier": 0, "step": 4}], [200, 1, {"do": "sell_now", "good": "planks", "amount": 20}], [300, 0, {"do": "offer", "to": 1, "kind": "trade", "gold": 0}], [320, 1, {"do": "answer", "id": 1, "yes": true}], [400, 1, {"do": "gift", "to": 3, "gold": 500}]]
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

## Spielstaende der ersten Fassung (mit Krieg) laden und friedlich weiterspielen.
func t_altstand() -> void:
	for f in ["krieg", "seekrieg"]:
		var raw := FileAccess.get_file_as_bytes("res://tests/alt/%s.pax" % f)
		if not ok2(raw.size() > 1000, "alter Spielstand " + f):
			continue
		var w := SaveGame.from_bytes(raw)
		if not ok2(w != null, "laesst sich laden: " + f):
			continue
		for b in w.blist:
			ok(DB.buildings.has(b.type) and b.hp <= b.def.hp, "Gebaeude gueltig", [b.type, b.hp])
			if b.def.kind == "wall":
				continue
			for q in b.queue:
				ok(DB.units.has(q[0]), "Warteschlange gueltig", q)
		for g in w.factions:
			for q in SaveUpgrade.GONE_GOODS:
				ok(not g.stock.has(q) and not g.rules.has(q), "keine Waffen im Lager")
			for id in g.treaty:
				for k in g.treaty[id]:
					ok(k in Diplomacy.KINDS, "Vertrag gueltig", k)
			for o in g.offers:
				ok(o.kind in Diplomacy.KINDS, "Vorschlag gueltig", o)
			ok(Diplomacy.PERSONA.has(g.persona) or not g.ai, "Wesen gueltig", g.persona)
		var pop := w.factions[0].total_pop()
		run(w, 120.0)
		ok(w.factions[0].total_pop() > pop * 0.6, "Stadt lebt weiter", [pop, w.factions[0].total_pop()])
		while w.n % 5 != 4:
			w.tick()
		var c := SaveGame.from_bytes(SaveGame.to_bytes(w))
		eq(SaveGame.checksum(c), SaveGame.checksum(w), "neu gespeichert und geladen")
		c.dispose()
		w.dispose()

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
