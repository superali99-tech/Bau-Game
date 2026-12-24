class_name SaveUpgrade
extends RefCounted
## Hebt aeltere Spielstaende auf den heutigen Stand.
##
## Fassung 1 kannte noch Krieg und Piraten. Beim Laden verschwinden Truppen, Piraten und
## Kasernen; Nichtangriffspakte werden Freundschaften, und wer Kasernen gebaut hatte, bekommt
## das Geld dafuer zurueck.

const GONE_GOODS := ["weapons", "armor"]
const GONE_BUILDINGS := {"castra": 3000.0, "weaponsmith": 1100.0, "archery_range": 1200.0, "stables": 1800.0, "armorer": 1900.0, "ballista_tower": 1600.0, "naval_base": 6000.0}
const GONE_CFG := ["pirates", "peaceful", "raid_first", "raid_rate", "raid_size", "ai_army"]
const TYPE := 1               ## Plaetze in Building.SAVED
const FID := 2
const HP := 11
const QUEUE := 34

static func run(o: Dictionary) -> void:
	if int(o.v) < 2:
		_v2(o)
	o.v = SaveGame.VERSION

static func _v2(o: Dictionary) -> void:
	for k: String in GONE_CFG:
		o.cfg.erase(k)
	o.erase("squads")
	# Die Piraten standen immer am Ende der Liste
	var sea := -1
	if o.factions.size() > 0 and o.factions[-1].get("npc", false):
		sea = int(o.factions.pop_back().id)
	for f: Dictionary in o.factions:
		_faction(f, sea)
	o.buildings = _buildings(o, o.buildings)
	o.walls = _buildings(o, o.walls)
	for part in ["mult", "trend", "hist"]:
		_drop(o.market[part], GONE_GOODS)
	for k: String in o.market.local.keys():
		if k.get_slice("/", 1) in GONE_GOODS:
			o.market.local.erase(k)
	o.ev.erase("raid")
	_story(o.story)

static func _drop(d: Dictionary, keys: Array) -> void:
	for k in keys:
		d.erase(k)

static func _faction(f: Dictionary, sea: int) -> void:
	for k in ["npc", "soldiers", "truce", "war_weary"]:
		f.erase(k)
	if f.persona == "general":
		f.persona = "noble"
	f.relation.erase(sea)
	f.treaty.erase(sea)
	for id in f.treaty:
		var t: Dictionary = f.treaty[id]
		if t.erase("war"):
			f.relation[id] = maxf(f.relation.get(id, 0.0), -20.0)
		if t.erase("nap"):
			t["friend"] = true
	var offers := []
	for q: Dictionary in f.offers:
		if q.kind == "nap":
			q.kind = "friend"
		if q.kind in Diplomacy.KINDS and int(q.from) != sea:
			offers.append(q)
	f.offers = offers
	# Waren
	for part in ["stock", "flow", "made", "used", "rules"]:
		_drop(f[part], GONE_GOODS)
	for s: Dictionary in f.sat:
		_drop(s, GONE_GOODS)
	var keep := func(e: Array) -> bool: return not (e[0] in GONE_GOODS)
	for r: Dictionary in f.routes:
		r.sell = r.sell.filter(keep)
		r.buy = r.buy.filter(keep)
		_drop(r.cargo, GONE_GOODS)
	if f.quest.get("good", "") in GONE_GOODS:
		f.quest = {}
		f.quest_wait = 60.0
	_drop(f.unlocked, GONE_BUILDINGS.keys())
	# Forschung ohne den Zweig der Kriegskunst neu aufsummieren
	var eff := {}
	for id: String in f.techs.keys():
		if not DB.research.has(id):
			f.techs.erase(id)
			continue
		Research.sum(eff, id)
	f.eff = eff
	if not DB.research.has(f.tech_now):
		f.tech_now = ""
	f.brain["techq"] = f.brain.get("techq", []).filter(func(id: String) -> bool: return DB.research.has(id))
	for k: String in f.brain.keys():
		if k.begins_with("snub") or k.begins_with("trib") or k.begins_with("atk") or k == "alarm":
			f.brain.erase(k)

static func _buildings(o: Dictionary, list: Array) -> Array:
	var r := []
	for a: Array in list:
		a.remove_at(QUEUE + 2)        # Sammelpunkt
		a.remove_at(QUEUE + 1)        # Nachladezeit
		if GONE_BUILDINGS.has(a[TYPE]):
			for f: Dictionary in o.factions:
				if f.id == a[FID]:
					f.money += GONE_BUILDINGS[a[TYPE]]
			_regrow(o, a)
			continue
		a[QUEUE] = a[QUEUE].filter(func(q: Array) -> bool: return DB.units.has(q[0]))
		a[HP] = minf(a[HP], DB.buildings[a[TYPE]].hp)
		r.append(a)
	return r

## Auf dem geraeumten Bauplatz waechst wieder Gras.
static func _regrow(o: Dictionary, a: Array) -> void:
	var size: Array = {"castra": [8, 8], "weaponsmith": [3, 4], "archery_range": [4, 6], "stables": [5, 5], "armorer": [3, 4], "ballista_tower": [2, 2], "naval_base": [5, 7]}[a[TYPE]]
	var w: int = size[0] if int(a[5]) % 2 == 0 else size[1]
	var d: int = size[1] if int(a[5]) % 2 == 0 else size[0]
	for z in range(int(a[4]), int(a[4]) + d):
		for x in range(int(a[3]), int(a[3]) + w):
			o.bare[z * MapData.SIZE + x] = 0

static func _story(s: Dictionary) -> void:
	s.timers = s.timers.filter(func(t: Array) -> bool: return not (t[1].do in ["raid", "war"]))
	for part in ["count", "total"]:
		for k: String in s[part].keys():
			if k.get_slice("/", 0) in ["raidstart", "train", "kill", "war", "destroyed"]:
				s[part].erase(k)
	# geaenderte Ziele neu messen
	if s.chapter in ["c5", "t4"]:
		s.progress = []
