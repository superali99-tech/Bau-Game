class_name WorldSetup
extends RefCounted
## Erzeugt neue Welten fuer alle Spielmodi.

const GOVERNORS := [
	["Lucius Cassius Varro", "general"], ["Julia Terentia", "merchant"], ["Publius Ovidius Crassus", "builder"], ["Servius Nerva Galba", "schemer"],
	["Claudia Philippa", "scholar"], ["Titus Aurelius Drusus", "general"], ["Decimus Valerius Flaccus", "merchant"], ["Octavia Serena", "builder"]]

const START := [
	{"money": 16000.0, "goods": {"wood": 50, "planks": 70, "stone": 30, "tools": 30, "grain": 35, "fish": 25, "bricks": 20}},
	{"money": 11000.0, "goods": {"wood": 40, "planks": 55, "stone": 20, "tools": 20, "grain": 25, "fish": 20}},
	{"money": 7500.0, "goods": {"wood": 30, "planks": 40, "stone": 12, "tools": 12, "grain": 15, "fish": 12}},
]

## cfg: mode, map, difficulty, seed, ai, players [{name, color, start}], pirates, events, fire, plague, peaceful, money ...
static func create(cfg: Dictionary) -> GameWorld:
	var w := GameWorld.new()
	w.cfg = cfg
	w.rng.seed = int(cfg.get("seed", 1))
	w.map = MapData.load_map(cfg.get("map", "hesperia"))
	var mode: String = cfg.get("mode", "endless")
	var players: Array = cfg.get("players", [{"name": "Statthalter", "color": 0}])
	var starts: Array = w.map.starts
	var used := {}
	for p: Dictionary in players:
		var f := Faction.new()
		f.id = w.factions.size()
		f.name = p.name
		f.color = DB.COLORS[int(p.get("color", f.id)) % DB.COLORS.size()]
		used[int(p.get("color", f.id)) % DB.COLORS.size()] = true
		w.factions.append(f)
	var n_ai := mini(int(cfg.get("ai", 3)), starts.size() - players.size())
	for i in n_ai:
		var f := Faction.new()
		f.id = w.factions.size()
		f.ai = true
		var g: Array = GOVERNORS[i % GOVERNORS.size()]
		f.name = g[0]
		f.persona = g[1]
		var c := 0
		while used.has(c):
			c += 1
		used[c] = true
		f.color = DB.COLORS[c % DB.COLORS.size()]
		w.factions.append(f)
	if cfg.get("pirates", true) and mode != "creative":
		var f := Faction.new()
		f.id = w.factions.size()
		f.npc = true
		f.ai = true
		f.name = "Pirata"
		f.color = Color(0.08, 0.08, 0.09)
		w.factions.append(f)
	w.market.setup()
	w.dip.setup()
	w.mil.setup()
	w.ev.setup()
	var diff := clampi(int(cfg.get("difficulty", 1)), 0, 2)
	for f in w.factions:
		if f.npc:
			continue
		var s0: Dictionary = START[diff]
		f.money = float(cfg.get("money", s0.money)) if not f.ai else 6000.0
		for d in DB.build_ids:
			if DB.buildings[d].ut == 1 and DB.buildings[d].un == 0:
				f.unlocked[d] = true
		if not f.ai:
			for g in s0.goods:
				f.stock[g] = float(s0.goods[g])
			if mode == "sandbox" or mode == "creative":
				f.all_unlocked = true
				if mode == "sandbox":
					f.money = float(cfg.get("money", 100000.0))
					for g in DB.good_ids:
						f.stock[g] = 60.0
			if mode == "creative":
				f.free_build = true
				for id in DB.research:
					f.techs[id] = true
				for id in DB.research:
					var e: Dictionary = DB.research[id].eff
					for k in e:
						f.eff[k] = maxf(f.eff.get(k, 1.0), e[k]) if k == "level" else f.eff.get(k, 0.0) + e[k]
		if f.id < starts.size():
			var st: Dictionary = starts[f.id]
			var p := TownPlanner.of(w, f)
			var level := 1
			if mode == "campaign" and not f.ai or mode == "creative":
				level = 0
			if not p.found(st, level):
				push_warning("Startsiedlung fehlgeschlagen: " + f.name)
			f.capacity = 80.0
	if mode == "creative":
		for isl in w.map.islands:
			if w.owner.get(int(isl.rid), -1) < 0:
				w.owner[int(isl.rid)] = 0
				w.factions[0].islands.append(int(isl.rid))
	w.eco.recount()
	for k in 3:
		w.net.update()
	for f in w.factions:
		w.net.rebuild(f.id)
	w.ppl.water_dirty = true
	if mode == "campaign":
		w.story.start(DB.campaign.get("start", ""))
	elif mode == "endless" or mode == "coop":
		w.story.start(DB.campaign.get("tutorial", ""))
	return w

## Kulissenstadt fuer das Hauptmenue.
static func showcase(seed_: int) -> GameWorld:
	var cfg := {"mode": "creative", "map": "hesperia", "seed": seed_, "ai": 0, "pirates": false, "events": false, "players": [{"name": "Roma", "color": 0}]}
	var w := create(cfg)
	var f := w.factions[0]
	var p := TownPlanner.of(w, f)
	p.pave = GameWorld.PAVED
	p.store()
	var list := ["forum", "grand_temple", "colosseum", "thermae", "basilica", "temple", "senate", "theater", "palace", "market", "library", "triumphal_arch", "amphitheater", "victory_column"]
	for t in list:
		TownPlanner.of(w, f).put(t, 1, true)
	for i in 250:
		var tier := 5 if i < 24 else (4 if i < 90 else (3 if i < 170 else 2))
		TownPlanner.of(w, f).put("house", tier, true)
		if i % 14 == 7:
			TownPlanner.of(w, f).put(["garden", "temple", "market", "bath_small", "tavern", "school", "theater", "garden", "library", "temple"][(i / 14) % 10], 1, true)
	for t in ["shipyard", "lighthouse", "fishery", "vineyard", "olive_grove", "grain_farm", "vineyard", "orchard", "grain_farm", "naval_base"]:
		TownPlanner.of(w, f).put(t, 1, true)
	for b in w.blist:
		if b.is_house():
			b.pop = DB.tiers[b.tier - 1].house
	w.eco.recount()
	w.net.rebuild(0)
	return w
