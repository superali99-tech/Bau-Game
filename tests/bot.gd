class_name TestBot
extends RefCounted
## Spielt die Wirtschaft nach festen Regeln durch, um Spielbarkeit und Balance zu pruefen.
## Zahlt alle Kosten wie ein Mensch; nur die Platzsuche uebernimmt der TownPlanner.

var w: GameWorld
var f: Faction
var made_by := {}
var log_lines := PackedStringArray()
var blocked := {}
var tiers_at := {}

func _init(world: GameWorld, fid := 0) -> void:
	w = world
	f = w.factions[fid]
	for id in DB.build_ids:
		for g in DB.buildings[id].out:
			if not made_by.has(g):
				made_by[g] = id
	made_by["meat"] = "pig_farm"

func count(t: String) -> int:
	return w.count(f.id, t)

var goal := ""
var goal_money := 0.0
var goal_t := 0

func build(t: String, near := Vector2i(-1, -1), n := 1) -> bool:
	if blocked.get(t, 0.0) > w.time or not w.is_unlocked(f, t):
		return false
	var c := w.cost_of(f, DB.buildings[t])
	var money: float = c.get("money", 0.0)
	if goal != "" and goal != t and f.money < goal_money + money + 200.0:
		return false
	if f.money < money + 150.0:
		# auf groessere Anschaffungen sparen
		if goal == "" and money > 400.0:
			goal = t
			goal_money = money
		return false
	if not f.can_pay(c):
		_want(c, t)
		return false
	var b := TownPlanner.of(w, f).put(t, 1, false, near)
	if goal == t:
		goal = ""
		goal_money = 0.0
	if b == null:
		blocked[t] = w.time + 120.0
		log_lines.append("%.1f kein Platz: %s" % [w.time / 60.0, t])
		return false
	f.pay(c)
	return true

func _want(c: Dictionary, t: String) -> void:
	# fehlende Baustoffe zukaufen, wenn genug Geld bleibt
	for g in c:
		if g == "money" or f.amount(g) >= c[g]:
			continue
		var v := ceilf(c[g] - f.amount(g))
		if f.capacity < c[g]:
			build("warehouse")
			return
		if f.money > c.get("money", 0.0) + DB.price(g) * v * 1.9 + 150.0:
			w.execute(f.id, {"do": "buy_now", "good": g, "amount": v})
		elif goal == "" and DB.price(g) * v > 300.0:
			goal = t
			goal_money = c.get("money", 0.0) + DB.price(g) * v * 2.0

func rate(t: String) -> float:
	var d: Dictionary = DB.buildings[t]
	var r := 0.0
	for b in w.blist:
		if b.fid == f.id and b.type == t:
			r += 60.0 / d.time * (b.site if b.done else 1.0) * 0.95
	return r

var demand := {}

func add(g: String, q: float, depth := 0) -> void:
	demand[g] = demand.get(g, 0.0) + q
	if depth > 6 or not made_by.has(g):
		return
	var d: Dictionary = DB.buildings[made_by[g]]
	for i in d.in:
		add(i, q * d.in[i] / d.out[g] * 1.04, depth + 1)

## Baut den dringendsten fehlenden Betrieb; true = es wurde gebaut.
func supply() -> bool:
	var worst := ""
	var wr := 0.97
	for g in demand:
		if not made_by.has(g) or not w.is_unlocked(f, made_by[g]):
			continue
		var t: String = made_by[g]
		if blocked.get(t, 0.0) > w.time or count(t) >= 16:
			continue
		var r: float = rate(t) * DB.buildings[t].out[g] / demand[g]
		# Rohstoffe zuerst
		if DB.buildings[t].in.is_empty():
			r -= 0.05
		if r < wr:
			wr = r
			worst = t
	return worst != "" and build(worst)

func step() -> void:
	for t in 5:
		if f.pop[t] > 0 and not tiers_at.has(t + 1):
			tiers_at[t + 1] = w.time / 60.0
	for b in w.blist:
		if b.fid == f.id and b.ruin:
			w.execute(f.id, {"do": "repair", "id": b.id})
	# Steuern und Aufstieg
	if goal != "" and f.money > goal_money + 160.0:
		goal_t += 1
		if goal_t > 15:
			goal = ""
			goal_money = 0.0
			goal_t = 0
	for t in 4:
		var spare: bool = f.pop[t] > maxf(f.need[t] * 1.15 + 14, [90.0, 215.0, 260.0, 260.0][t])
		if f.auto_up[t] != spare:
			w.execute(f.id, {"do": "auto_up", "tier": t, "on": spare})
	if f.tech_now == "":
		for id in DB.research:
			if w.sci.can_start(f, id):
				w.execute(f.id, {"do": "research", "tech": id})
				break
	if f.rules.is_empty():
		for g in ["planks", "wool", "tunics", "bricks", "olive_oil", "wine", "amphorae", "tools", "sandals", "cheese"]:
			w.execute(f.id, {"do": "rule", "good": g, "mode": 1, "limit": 60})
		w.execute(f.id, {"do": "rule", "good": "papyrus", "mode": 2, "limit": 20})
	var h := count("house")
	var big: bool = f.pop[1] > 100
	demand = {}
	add("planks", 2.5 if h < 20 else (4.0 if not big else 5.0))
	for t in 5:
		var p: float = f.houses[t] * DB.tiers[t].house
		if p <= 0.0:
			continue
		for part in ["basic", "comfort"]:
			for g in DB.tiers[t][part].goods:
				add(g, p * DB.tiers[t][part].goods[g] / 100.0 * 1.12)
	if f.pop[0] > 60:
		add("stone", 2.0)
	if f.pop[0] > 80:
		add("bricks", 2.2 if not big else 4.0)
	if f.pop[1] > 80:
		add("tools", 1.2)
	if f.pop[2] > 20:
		add("concrete", 1.8)
	if f.pop[2] > 60:
		add("marble", 0.8)
		add("columns", 1.2)
	if f.pop[3] > 80:
		add("mosaics", 0.8)
	if f.pop[4] > 10:
		add("statues", 0.4)
	if supply():
		return
	# Dienste
	var miss := {}
	var at := {}
	for b in w.blist:
		if b.fid == f.id and b.tier > 0:
			for part in ["basic", "comfort"]:
				var s: Dictionary = DB.tiers[b.tier - 1][part].services
				for k in s:
					if b.sv.get(k, 0) < s[k]:
						miss["%s%d" % [k, s[k]]] = miss.get("%s%d" % [k, s[k]], 0) + 1
						at["%s%d" % [k, s[k]]] = Vector2i(b.cx, b.cz)
	var by := {"market1": "market", "water1": "well", "water2": "fountain", "religion1": "shrine", "religion2": "temple", "tavern1": "tavern", "safety1": "vigiles", "bath1": "bath_small", "bath2": "thermae",
		"education1": "school", "education2": "library", "culture1": "theater", "health1": "hospital", "entertainment1": "amphitheater", "entertainment2": "circus", "justice1": "basilica"}
	for m: String in miss:
		var t: String = by.get(m, "")
		if t == "" or miss[m] < (3 if h < 30 else 5):
			continue
		var pos: Vector2i = at[m]
		if m in ["water2", "bath1", "bath2"] and w.is_unlocked(f, "castellum"):
			var c := _castellum_for(pos)
			if c == null:
				return
			pos = Vector2i(c.cx + 1, c.cz + 1)
		if _pending(t):
			continue
		if count(t) > 2 + h / 12:
			continue
		if build(t, pos):
			return
	if h > 26 * (count("warehouse") + 1) and build("warehouse"):
		return
	# Haeuser nach Arbeitsbedarf
	var fine := f.money > 1200.0
	for t in 2:
		for g in f.sat[t]:
			if f.pop[t] > 0 and DB.tiers[t].basic.goods.has(g) and f.sat[t][g] < 0.9:
				fine = false
	var short: bool = f.pop_max[0] < f.need[0] * 1.2 + 30 or fine
	if (short or h < 12) and goal == "" and f.money > 500.0 and _growing() < 5:
		build("house")

func _pending(t: String) -> bool:
	for b in w.blist:
		if b.fid == f.id and b.type == t and (not b.done or not b.active):
			return true
	return false

func _growing() -> int:
	var n := 0
	for b in w.blist:
		if b.fid == f.id and b.tier == 1 and b.pop < 5:
			n += 1
	return n

## Gespeistes Wasserkastell in Reichweite; baut noetigenfalls Quelle, Kastell und Leitung.
func _castellum_for(pos: Vector2i) -> Building:
	var src: Building = null
	var dry: Building = null
	for b in w.blist:
		if b.fid != f.id:
			continue
		if b.type == "spring":
			src = b
		if b.type == "castellum":
			if w.ppl.is_fed(b):
				if Vector2(b.cx + 1 - pos.x, b.cz + 1 - pos.y).length() < w.ppl.radius_of(b) - 3.0:
					return b
			else:
				dry = b
	if src == null:
		build("spring")
		return null
	if dry == null:
		build("castellum", pos)
		return null
	if not dry.done or not src.done or blocked.get("leitung", 0.0) > w.time:
		return null
	# kuerzeste Verbindung von einer vorhandenen Leitung oder der Quelle
	var goal_c := Vector2i(dry.cx + 1, dry.cz - 1)
	var from := Vector2i(src.cx + 1, src.cz + 3)
	var bd := Vector2(from - goal_c).length()
	for i in GameWorld.N * GameWorld.N:
		if w.aqua[i] != 0:
			var q := Vector2i(i % GameWorld.N, i / GameWorld.N)
			var d := Vector2(q - goal_c).length()
			if d < bd:
				bd = d
				from = q
	var c := w.mil.nav.draft(from, goal_c, func(i: int) -> bool: return w.aqua[i] != 0 or w.aqua_ok(f, i) == "")
	if c.is_empty():
		log_lines.append("%.1f Aquaedukt: kein Weg" % (w.time / 60.0))
		blocked["leitung"] = w.time + 120.0
		return null
	var one := w.cost_of(f, DB.buildings.aqueduct)
	var all := {}
	for g in one:
		all[g] = one[g] * c.size()
	if not f.can_pay(all):
		_want(all, "aqueduct")
		return null
	var e := w.execute(f.id, {"do": "aqueduct", "cells": c})
	w.ppl._water()
	if not w.ppl.is_fed(dry):
		log_lines.append("%.1f Aquaedukt ohne Wirkung: %s (%d Zellen)" % [w.time / 60.0, e, c.size()])
		blocked["leitung"] = w.time + 60.0
	return null
