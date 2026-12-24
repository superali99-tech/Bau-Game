class_name GameWorld
extends RefCounted
## Gesamter Spielzustand und Takt der Simulation.
##
## Die Simulation laeuft in festen Schritten (DT Spielsekunden) und kennt keine Darstellung.
## Spielerhandlungen kommen ausschliesslich ueber execute(); dadurch koennen Mehrspieler-
## partien alle Rechner mit denselben Befehlen gleich weiterrechnen lassen.

const DT := 0.2
const N := MapData.SIZE
const DAY_LEN := 480.0
const YEAR_LEN := 1920.0
const START_YEAR := 117
const DIRT := 1
const PAVED := 2
const BRIDGE := 4
const NB := [1, N, -1, -N]

signal building_added(b: Building)
signal building_removed(b: Building)
signal building_changed(b: Building)
signal roads_changed(rect: Rect2i)
signal aqua_changed(rect: Rect2i)
signal land_changed(corners: PackedInt32Array)
signal cleared(rect: Rect2i)
signal note(fid: int, kind: String, key: String, args: Dictionary, pos: Vector2)
signal fx(kind: String, a: Vector3, b: Vector3)
signal squad_added(s: Squad)
signal squad_removed(s: Squad)
signal visit_started(fid: int, v: Dictionary)
signal ended(fid: int, won: bool)

var map: MapData
var cfg := {}
var rng := RandomNumberGenerator.new()
var n := 0
var time := 0.0
var buildings := {}
var blist: Array[Building] = []      ## wirksame Gebaeude in Baureihenfolge
var dlist: Array[Building] = []      ## reiner Schmuck ohne Unterhalt und Personal
var _own := {}                       ## Fraktion -> Array[Building], Teilmenge von blist
var next_id := 1
var occ := PackedInt32Array()
var road := PackedByteArray()
var aqua := PackedByteArray()
var bare := PackedByteArray()
var factions: Array[Faction] = []
var owner := {}
var hubs := {}                 ## Fraktion -> Array[Building]

var net: RoadNetwork
var eco: Economy
var ppl: Population
var market: Market
var sci: Research
var dip: Diplomacy
var mil: Military
var ev: Events
var ai: AIGovernor
var story: Story

var weather := {"cloud": 0.4, "rain": 0.0, "snow": 0.0, "fog": 0.0, "storm": 0.0, "wind": 0.4}
var weather_kind := "clear"
var weather_t := 120.0

func _init() -> void:
	occ.resize(N * N)
	road.resize(N * N)
	aqua.resize(N * N)
	bare.resize(N * N)
	net = RoadNetwork.new(self)
	eco = Economy.new(self)
	ppl = Population.new(self)
	market = Market.new(self)
	sci = Research.new(self)
	dip = Diplomacy.new(self)
	mil = Military.new(self)
	ev = Events.new(self)
	ai = AIGovernor.new(self)
	story = Story.new(self)

## Loest alle Ringverweise, damit der Speicher nach einer Partie frei wird.
func dispose() -> void:
	for sg: Dictionary in get_signal_list():
		for c: Dictionary in get_signal_connection_list(sg.name):
			c.signal.disconnect(c.callable)
	for s in [net, eco, ppl, market, sci, dip, mil, ev, ai, story]:
		if s:
			for sg: Dictionary in s.get_signal_list():
				for c: Dictionary in s.get_signal_connection_list(sg.name):
					c.signal.disconnect(c.callable)
			s.w = null
	if mil and mil.nav:
		mil.nav.w = null
	for a in [blist, dlist, factions]:
		a.clear()
	for d in [buildings, _own, hubs, owner]:
		d.clear()

# ---------------------------------------------------------------- Uhr

func day() -> float:
	return fposmod(time / DAY_LEN + 0.36, 1.0)

func season() -> float:
	return fposmod(time / YEAR_LEN * 4.0 + 0.25, 4.0)

func year() -> int:
	return START_YEAR + int((time + YEAR_LEN * 0.27) / YEAR_LEN)

func month() -> int:
	# Fruehling beginnt im Maerz
	return (int(season() * 3.0) + 2) % 12

func is_night() -> bool:
	var d := day()
	return d < 0.24 or d > 0.78

# ---------------------------------------------------------------- Takt

func tick() -> void:
	n += 1
	time += DT
	var slice := n % 5
	for i in range(slice, blist.size(), 5):
		var b := blist[i]
		if not b.done:
			_construct(b, 1.0)
			continue
		if b.hp < b.def.hp and b.fire <= 0.0 and not b.ruin:
			b.hp = minf(b.def.hp, b.hp + b.def.hp * 0.0012)
		if b.def.kind == "house":
			ppl.house_step(b, 1.0)
		elif not b.ruin:
			eco.step(b, 1.0)
	net.update()
	if slice == 0:
		eco.recount()
	for f in factions:
		if f.alive and (n + f.id) % 5 == 0:
			if not f.npc:
				eco.faction_step(f, 1.0)
				ppl.faction_step(f, 1.0)
				sci.step(f, 1.0)
				market.faction_step(f, 1.0)
	ppl.update_services()
	mil.tick(DT)
	if n % 5 == 2:
		market.step(1.0)
		ev.step(1.0)
		dip.step(1.0)
		story.step(1.0)
	ai.tick()

func _construct(b: Building, dt: float) -> void:
	var f := factions[b.fid]
	var speed: float = 1.0 + f.bonus("buildspeed")
	if f.free_build:
		speed *= 4.0
	b.progress = minf(1.0, b.progress + dt * speed / maxf(b.def.build, 0.5))
	if b.progress >= 1.0:
		_finish(b)

func _finish(b: Building) -> void:
	b.done = true
	b.progress = 1.0
	_register(b)
	building_changed.emit(b)
	var f := factions[b.fid]
	if b.def.has("fame") and not f.ai:
		note.emit(b.fid, "build", "n.built", {"b": "b." + b.type}, b.center())
	story.on_event("built", b.fid, b.type)

## Wirkt bei Fertigstellung (oder Laden) eines Gebaeudes.
func _register(b: Building) -> void:
	if b.def.get("hub", false):
		if not hubs.has(b.fid):
			hubs[b.fid] = []
		if not hubs[b.fid].has(b):
			hubs[b.fid].append(b)
		net.mark(b.fid)
	if b.def.has("service") or b.def.has("beauty") or b.def.has("water_dist") or b.def.has("water_src"):
		ppl.mark_area(b)
	if b.def.kind == "house":
		ppl.mark_house(b)
	eco.refresh_site(b)
	eco.mark_capacity(b.fid)
	mil.watch(b, true)

func _unregister(b: Building) -> void:
	if b.def.get("hub", false) and hubs.has(b.fid):
		hubs[b.fid].erase(b)
		net.mark(b.fid)
	if b.def.has("service") or b.def.has("beauty") or b.def.has("water_dist") or b.def.has("water_src"):
		ppl.mark_area(b)
	eco.mark_capacity(b.fid)
	mil.watch(b, false)

# ---------------------------------------------------------------- Abfragen

func building_at(x: int, z: int) -> Building:
	if x < 0 or z < 0 or x >= N or z >= N:
		return null
	return buildings.get(occ[z * N + x])

func faction(id: int) -> Faction:
	return factions[id] if id >= 0 and id < factions.size() else null

func island_of(x: int, z: int) -> int:
	return map.region[z * N + x] if x >= 0 and z >= 0 and x < N and z < N else 0

func owner_at(x: int, z: int) -> int:
	return owner.get(island_of(x, z), -1)

func is_unlocked(f: Faction, type: String) -> bool:
	if f.all_unlocked or f.unlocked.has(type):
		return true
	return false

## Wirksame Gebaeude einer Fraktion.
func own(fid: int) -> Array[Building]:
	if not _own.has(fid):
		var l: Array[Building] = []
		_own[fid] = l
	return _own[fid]

func enlist(b: Building) -> void:
	if b.def.kind == "wall":
		return
	if b.def.passive:
		dlist.append(b)
	else:
		blist.append(b)
		own(b.fid).append(b)

func change_owner(b: Building, fid: int) -> void:
	if b.def.kind != "wall" and not b.def.passive:
		own(b.fid).erase(b)
		own(fid).append(b)
	b.fid = fid

func count(fid: int, type: String, only_done := false) -> int:
	var c := 0
	for b in dlist if DB.buildings[type].passive else own(fid):
		if b.fid == fid and b.type == type and (b.done or not only_done):
			c += 1
	return c

func cost_of(f: Faction, def: Dictionary) -> Dictionary:
	var c: Dictionary = def.cost.duplicate()
	var k := 1.0 + f.bonus("buildcost")
	if k != 1.0:
		for g in c:
			c[g] = ceilf(c[g] * k)
	return c

## Mindestabstaende und Untergrund pruefen; "" = erlaubt, sonst Textschluessel.
func can_place(f: Faction, type: String, cx: int, cz: int, rot: int, ignore: Building = null) -> String:
	var def: Dictionary = DB.buildings[type]
	var w: int = def.w if rot % 2 == 0 else def.d
	var d: int = def.d if rot % 2 == 0 else def.w
	if cx < 3 or cz < 3 or cx + w > N - 4 or cz + d > N - 4:
		return "err.map"
	var place: String = def.place
	var coast := place == "coast"
	var dep := place in ["stone", "clay", "iron", "copper", "tin", "gold", "marble"]
	var gate: bool = def.kind == "gate"
	var ign := ignore.id if ignore else 0
	var lo := INF
	var hi := -INF
	var rid := 0
	var found := false
	var beach := false
	var ptype := map.type
	for z in range(cz, cz + d):
		var i := z * N + cx
		for x in w:
			var o := occ[i]
			if o != 0 and o != ign:
				if not (gate and buildings[o].def.kind == "wall"):
					return "err.occupied"
			if road[i] != 0 and not gate:
				return "err.road"
			if aqua[i] != 0:
				return "err.occupied"
			var t := ptype[i]
			if not coast:
				if t <= MapData.SHALLOW:
					return "err.water"
				if t == MapData.RIVER:
					return "err.river"
				if t == MapData.ROCK and not dep:
					return "err.rock"
			if t == MapData.BEACH:
				beach = true
			if map.region[i] != 0:
				if rid == 0:
					rid = map.region[i]
				elif rid != map.region[i]:
					return "err.terrain"
			if dep and map.deposit_at.has(i) and map.deposit_at[i].type == place:
				found = true
			var h := map.h[i]
			lo = minf(lo, h)
			hi = maxf(hi, h)
			i += 1
	if rid == 0:
		return "err.water"
	var own: int = owner.get(rid, -1)
	if own != f.id:
		if own >= 0:
			return "err.foreign"
		if type != "harbor":
			return "err.unowned"
	if coast:
		# hintere Reihe Land, vordere Reihe Wasser
		var bx := cx
		var bz := cz
		var wx := cx
		var wz := cz
		var sx := 1
		var sz := 0
		var k := w
		match rot:
			0: wz = cz + d - 1
			1:
				wx = cx + w - 1
				sx = 0
				sz = 1
				k = d
			2: bz = cz + d - 1
			3:
				bx = cx + w - 1
				sx = 0
				sz = 1
				k = d
		for q in k:
			if ptype[(bz + sz * q) * N + bx + sx * q] <= MapData.SHALLOW:
				return "err.coast"
			if ptype[(wz + sz * q) * N + wx + sx * q] > MapData.SHALLOW:
				return "err.coast"
			if map.h[(bz + sz * q) * N + bx + sx * q] > 6.0:
				return "err.slope"
		if hi > 9.0:
			return "err.slope"
	else:
		var limit: float = 2.4 + 0.30 * maxi(w, d)
		if dep:
			limit = 16.0
		if hi - lo > limit:
			return "err.slope"
	if dep and not found:
		return "err.deposit"
	if place == "beach" and not beach and not _near_type(cx, cz, w, d, 3, MapData.BEACH, MapData.BEACH):
		return "err.beach"
	if place == "near_water" and not _near_type(cx, cz, w, d, 5, MapData.SEA, MapData.SHALLOW):
		return "err.nearwater"
	if place == "spring" and not _near_type(cx, cz, w, d, 4, MapData.RIVER, MapData.ROCK):
		return "err.spring"
	return ""

func _near_type(cx: int, cz: int, w: int, d: int, r: int, a: int, b: int) -> bool:
	for z in range(cz - r, cz + d + r):
		for x in range(cx - r, cx + w + r):
			var t := map.cell_type(x, z)
			if t == a or t == b:
				return true
	return false

## Sucht um eine Zelle herum die naechste gueltige Lage (Hafen, Minen, KI).
func find_near(f: Faction, type: String, x: int, z: int, rot: int, radius: int, any_rot := false) -> Dictionary:
	var def: Dictionary = DB.buildings[type]
	var rots := [rot] if not any_rot else [rot, (rot + 1) % 4, (rot + 2) % 4, (rot + 3) % 4]
	for r in radius + 1:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				for q: int in rots:
					var w: int = def.w if q % 2 == 0 else def.d
					var d: int = def.d if q % 2 == 0 else def.w
					var px := x + dx - w / 2
					var pz := z + dz - d / 2
					if can_place(f, type, px, pz, q) == "" and (def.place == "coast" or door_open(px, pz, w, d, q)):
						return {"x": px, "z": pz, "rot": q}
	return {}

## Die Tuer ist nicht zugebaut: Zelle davor frei, und von dort geht es weiter.
func door_open(cx: int, cz: int, w: int, d: int, rot: int) -> bool:
	var x := [cx + w / 2, cx + w, cx + w / 2, cx - 1][rot] as int
	var z := [cz + d, cz + d / 2, cz - 1, cz + d / 2][rot] as int
	if x < 1 or z < 1 or x >= N - 1 or z >= N - 1 or occ[z * N + x] != 0:
		return false
	var free := 0
	for o: int in [1, -1, N, -N]:
		if occ[z * N + x + o] == 0:
			free += 1
	return free > 1        # eine der freien Nachbarzellen gehoert zum Gebaeude selbst

# ---------------------------------------------------------------- Bauen

func add_building(f: Faction, type: String, cx: int, cz: int, rot: int, variant := 0, instant := false, tier := 1) -> Building:
	var b := Building.new()
	b.id = next_id
	next_id += 1
	b.type = type
	b.def = DB.buildings[type]
	b.fid = f.id
	b.cx = cx
	b.cz = cz
	b.rot = rot
	b.variant = variant
	b.fit()
	b.hp = b.def.hp * (1.0 + (f.bonus("wall") if b.def.kind in ["wall", "gate"] or b.def.get("wallish", false) else 0.0))
	if b.is_house():
		b.tier = tier
	_insert(b)
	_level(b)
	if instant or b.def.build <= 0.0:
		b.done = true
		b.progress = 1.0
		if b.is_house():
			b.pop = 2
	building_added.emit(b)
	if b.done:
		_register(b)
	var rid := island_of(cx + b.w / 2, cz + b.d / 2)
	if type == "harbor":
		_claim(f, b)
	elif rid == 0:
		pass
	return b

func _claim(f: Faction, b: Building) -> void:
	for z in range(b.cz, b.cz + b.d):
		for x in range(b.cx, b.cx + b.w):
			var r := island_of(x, z)
			if r != 0:
				if owner.get(r, -1) != f.id:
					owner[r] = f.id
					if not f.islands.has(r):
						f.islands.append(r)
					if f.home == 0:
						f.home = r
				return

func _insert(b: Building) -> void:
	buildings[b.id] = b
	enlist(b)
	for z in range(b.cz, b.cz + b.d):
		for x in range(b.cx, b.cx + b.w):
			var i := z * N + x
			if occ[i] != 0 and b.def.kind == "gate":
				var o: Building = buildings.get(occ[i])
				if o:
					remove_building(o)
			occ[i] = b.id
			bare[i] = 1
	if b.def.kind == "gate":
		var c := b.door_axis_cell()
		road[c.y * N + c.x] = maxi(road[c.y * N + c.x], DIRT)
		net.mark(b.fid)
		roads_changed.emit(Rect2i(c.x, c.y, 1, 1))
	net.mark_building(b)
	cleared.emit(b.rect().grow(1))

## Gelaende unter dem Gebaeude einebnen. Ecken unter Nachbargebaeuden bleiben unberuehrt.
func _level(b: Building) -> void:
	if b.def.kind == "wall" or b.def.kind == "gate":
		var s := 0.0
		for z in range(b.cz, b.cz + b.d + 1):
			for x in range(b.cx, b.cx + b.w + 1):
				s += map.h[z * N + x]
		b.y = s / float((b.w + 1) * (b.d + 1))
		return
	var coast: bool = b.def.place == "coast"
	var free := PackedInt32Array()
	var sum := 0.0
	var wt := 0.0
	for z in range(b.cz, b.cz + b.d + 1):
		for x in range(b.cx, b.cx + b.w + 1):
			var i := z * N + x
			var locked := false
			for o in [occ[i], occ[i - 1], occ[i - N], occ[i - N - 1]]:
				if o != 0 and o != b.id and buildings[o].def.kind != "wall":
					locked = true
			if locked:
				sum += map.h[i] * 3.0
				wt += 3.0
			else:
				free.append(i)
				sum += map.h[i]
				wt += 1.0
	if coast:
		b.y = 0.0
		var q: float = b.def.get("quay", 0.5)
		for i in free:
			var h := map.h[i]
			if h > -0.6:
				map.set_corner(i, q - 0.12)
	else:
		b.y = maxf(sum / wt, 0.9)
		for i in free:
			map.set_corner(i, b.y)
	land_changed.emit(free)

func remove_building(b: Building) -> void:
	if not buildings.has(b.id):
		return
	buildings.erase(b.id)
	if b.def.passive:
		dlist.erase(b)
	elif b.def.kind != "wall":
		blist.erase(b)
		own(b.fid).erase(b)
	for z in range(b.cz, b.cz + b.d):
		for x in range(b.cx, b.cx + b.w):
			var i := z * N + x
			if occ[i] == b.id:
				occ[i] = 0
	if b.done:
		_unregister(b)
	building_removed.emit(b)

## Feindbeschuss oder Feuer.
func damage(b: Building, v: float, by := -1) -> void:
	if not buildings.has(b.id):
		return
	b.hp -= v
	if b.type == "harbor":
		# Haefen werden besetzt, nicht zerstoert
		b.hp = maxf(b.hp, max_hp(b) * 0.08)
	if b.hp <= 0.0:
		fx.emit("collapse", b.pos3(), Vector3(b.w * 4.0, 6.0, b.d * 4.0))
		var fid := b.fid
		var f := factions[fid]
		if not f.ai:
			note.emit(fid, "alert", "n.lost", {"b": "b." + b.type}, b.center())
		remove_building(b)
		story.on_event("destroyed", by, b.type)

func max_hp(b: Building) -> float:
	var f := factions[b.fid]
	return b.def.hp * (1.0 + (f.bonus("wall") if b.def.kind in ["wall", "gate"] or b.def.get("wallish", false) else 0.0))

# ---------------------------------------------------------------- Befehle

func execute(fid: int, c: Dictionary) -> String:
	var f := faction(fid)
	if f == null or not f.alive:
		return "err.unknown"
	match c.get("do", ""):
		"place": return _cmd_place(f, c)
		"road": return _cmd_road(f, c)
		"aqueduct": return _cmd_aqueduct(f, c)
		"wall": return _cmd_wall(f, c)
		"raze": return _cmd_raze(f, c)
		"move": return _cmd_move(f, c)
		"upgrade": return _cmd_upgrade(f, c)
		"pause": return _cmd_pause(f, c)
		"repair": return _cmd_repair(f, c)
		"tax":
			f.tax[clampi(c.tier, 0, 4)] = clampi(c.step, 0, DB.tax_steps.size() - 1)
			return ""
		"auto_up":
			f.auto_up[clampi(c.tier, 0, 3)] = bool(c.on)
			return ""
		"fest": return ev.cmd_fest(f)
		"quest": return ev.cmd_quest(f, c)
		"rule", "buy_now", "sell_now", "route", "route_del": return market.command(f, c)
		"research": return sci.command(f, c)
		"train", "untrain", "order", "stop", "disband", "rally", "merge": return mil.command(f, c)
		"offer", "answer", "declare", "gift", "cancel": return dip.command(f, c)
		"story": return story.command(f, c)
		"cheat": return _cmd_cheat(f, c)
	return "err.unknown"

## Eingriffe der Spielleitung (Mehrspieler): Statthalter an die KI geben oder zuruecknehmen.
func execute_system(c: Dictionary) -> void:
	var f := faction(int(c.get("fid", -1)))
	if f == null or f.npc:
		return
	match c.get("do", ""):
		"ai":
			f.ai = bool(c.on)
			if f.ai and f.persona == "":
				f.persona = "builder"

func _cmd_place(f: Faction, c: Dictionary) -> String:
	var type: String = c.type
	if not DB.buildings.has(type):
		return "err.unknown"
	var def: Dictionary = DB.buildings[type]
	if def.kind in ["road", "aqueduct", "wall"]:
		return "err.unknown"
	if not is_unlocked(f, type):
		return "err.locked"
	var cx: int = c.x
	var cz: int = c.z
	var rot: int = c.get("rot", 0)
	var e := can_place(f, type, cx, cz, rot)
	if e != "":
		return e
	if def.get("unique", false) and count(f.id, type) > 0:
		return "err.unique"
	var cost := cost_of(f, def)
	if not f.can_pay(cost):
		return "err.cost"
	f.pay(cost)
	var tier := 1
	if type == "house" and f.all_unlocked:
		tier = clampi(c.get("tier", 1), 1, 5)
	var b := add_building(f, type, cx, cz, rot, c.get("v", 0), false, tier)
	fx.emit("place", b.pos3(), Vector3(b.w, 0, b.d))
	return ""

func road_ok(f: Faction, i: int) -> String:
	var x := i % N
	var z := i / N
	if x < 3 or z < 3 or x > N - 5 or z > N - 5:
		return "err.map"
	var t := map.type[i]
	if t <= MapData.SHALLOW:
		return "err.water"
	if occ[i] != 0:
		var b: Building = buildings[occ[i]]
		if b.def.kind != "gate":
			return "err.occupied"
	if owner.get(int(map.region[i]), -1) != f.id:
		return "err.unowned"
	if t != MapData.RIVER and map.cell_slope(x, z) > 4.2:
		return "err.slope"
	return ""

func road_cost(cells: PackedInt32Array, kind: int) -> Dictionary:
	var c := {"money": 0.0, "planks": 0.0, "stone": 0.0}
	for i in cells:
		var old := road[i] & 3
		if old >= kind:
			continue
		if map.type[i] == MapData.RIVER and old == 0:
			c.money += 40.0
			c.planks += 2.0
		c.money += 5.0 if kind == PAVED else 2.0
		if kind == PAVED:
			c.stone += 0.25
	c.stone = ceilf(c.stone)
	if c.planks == 0.0:
		c.erase("planks")
	if c.stone == 0.0:
		c.erase("stone")
	return c

func _cmd_road(f: Faction, c: Dictionary) -> String:
	var kind: int = clampi(c.get("kind", DIRT), DIRT, PAVED)
	if kind == PAVED and not is_unlocked(f, "road_paved"):
		return "err.locked"
	var ok := PackedInt32Array()
	var err := ""
	for i: int in c.cells:
		var e := road_ok(f, i)
		if e == "":
			if (road[i] & 3) < kind:
				ok.append(i)
		else:
			err = e
	if ok.is_empty():
		return err
	var cost := road_cost(ok, kind)
	if not f.can_pay(cost):
		return "err.cost"
	f.pay(cost)
	set_roads(f, ok, kind)
	return ""

func set_roads(f: Faction, cells: PackedInt32Array, kind: int) -> void:
	var r := Rect2i(cells[0] % N, cells[0] / N, 1, 1)
	var corners := PackedInt32Array()
	for i in cells:
		var river := map.type[i] == MapData.RIVER
		road[i] = kind | (BRIDGE if river else 0)
		bare[i] = 1
		r = r.expand(Vector2i(i % N, i / N)).expand(Vector2i(i % N + 1, i / N + 1))
		if not river:
			# Querneigung mildern
			var q := [i, i + 1, i + N, i + N + 1]
			var avg := 0.0
			for k: int in q:
				avg += map.h[k] * 0.25
			for k: int in q:
				if absf(map.h[k] - avg) > 0.25 and not _corner_locked(k):
					map.set_corner(k, lerpf(map.h[k], avg, 0.5))
					corners.append(k)
	if corners.size() > 0:
		land_changed.emit(corners)
	net.mark(f.id)
	roads_changed.emit(r.grow(1))
	cleared.emit(r.grow(1))

func _corner_locked(i: int) -> bool:
	for o in [occ[i], occ[i - 1], occ[i - N], occ[i - N - 1]]:
		if o != 0 and buildings[o].def.kind != "wall":
			return true
	for k in [i, i - 1, i - N, i - N - 1]:
		if map.type[k] <= MapData.SHALLOW or map.type[k] == MapData.RIVER:
			return true
	return false

func aqua_ok(f: Faction, i: int) -> String:
	var t := map.type[i]
	if t <= MapData.SHALLOW:
		return "err.water"
	if occ[i] != 0:
		return "err.occupied"
	if owner.get(int(map.region[i]), -1) != f.id:
		return "err.unowned"
	return ""

func _cmd_aqueduct(f: Faction, c: Dictionary) -> String:
	if not is_unlocked(f, "aqueduct"):
		return "err.locked"
	var ok := PackedInt32Array()
	var err := ""
	for i: int in c.cells:
		var e := aqua_ok(f, i)
		if e != "":
			err = e
		elif aqua[i] == 0:
			ok.append(i)
	if ok.is_empty():
		return err
	var cost := cost_of(f, DB.buildings.aqueduct)
	if not f.can_pay(cost, ok.size()):
		return "err.cost"
	f.pay(cost, ok.size())
	var r := Rect2i(ok[0] % N, ok[0] / N, 1, 1)
	for i in ok:
		aqua[i] = 1
		bare[i] = 1
		r = r.expand(Vector2i(i % N, i / N)).expand(Vector2i(i % N + 1, i / N + 1))
	ppl.water_dirty = true
	aqua_changed.emit(r.grow(1))
	cleared.emit(r)
	return ""

func wall_ok(f: Faction, i: int) -> String:
	var t := map.type[i]
	if t <= MapData.SHALLOW:
		return "err.water"
	if t == MapData.RIVER:
		return "err.river"
	if occ[i] != 0 or aqua[i] != 0:
		return "err.occupied"
	if road[i] != 0:
		return "err.road"
	if owner.get(int(map.region[i]), -1) != f.id:
		return "err.unowned"
	return ""

func _cmd_wall(f: Faction, c: Dictionary) -> String:
	if not is_unlocked(f, "wall"):
		return "err.locked"
	var ok := PackedInt32Array()
	var err := ""
	for i: int in c.cells:
		var e := wall_ok(f, i)
		if e == "":
			ok.append(i)
		else:
			err = e
	if ok.is_empty():
		return err
	var cost := cost_of(f, DB.buildings.wall)
	if not f.can_pay(cost, ok.size()):
		return "err.cost"
	f.pay(cost, ok.size())
	for i in ok:
		add_building(f, "wall", i % N, i / N, 0, 0, true)
	return ""

func _cmd_raze(f: Faction, c: Dictionary) -> String:
	for id: int in c.get("ids", []):
		var b: Building = buildings.get(id)
		if b == null or b.fid != f.id:
			continue
		if b.type == "harbor" and count(f.id, "harbor") <= 1:
			return "err.lastharbor"
		f.refund(b.def.cost, 0.5 if b.fire <= 0.0 else 0.1)
		if b.is_house():
			for t in range(1, b.tier):
				f.refund(DB.tiers[t].build, 0.4)
		fx.emit("collapse", b.pos3(), Vector3(b.w * 4.0, 4.0, b.d * 4.0))
		remove_building(b)
	var rect := Rect2i()
	var any := false
	for i: int in c.get("cells", []):
		if owner.get(int(map.region[i]), -1) != f.id:
			continue
		if road[i] != 0 and occ[i] == 0:
			road[i] = 0
			net.mark(f.id)
			rect = rect.merge(Rect2i(i % N, i / N, 1, 1)) if any else Rect2i(i % N, i / N, 1, 1)
			any = true
		if aqua[i] != 0:
			aqua[i] = 0
			ppl.water_dirty = true
			aqua_changed.emit(Rect2i(i % N - 1, i / N - 1, 3, 3))
	if any:
		roads_changed.emit(rect.grow(1))
	return ""

func _cmd_move(f: Faction, c: Dictionary) -> String:
	var b: Building = buildings.get(c.id)
	if b == null or b.fid != f.id or b.def.kind in ["wall", "gate"]:
		return "err.unknown"
	var rot: int = c.get("rot", b.rot)
	var e := can_place(f, b.type, c.x, c.z, rot, b)
	if e != "":
		return e
	var cost := {"money": ceilf(b.def.cost.get("money", 0.0) * 0.2) + 10.0}
	if not f.can_pay(cost):
		return "err.cost"
	f.pay(cost)
	remove_building(b)
	b.cx = c.x
	b.cz = c.z
	b.rot = rot
	b.fit()
	b.cart = 0
	b.link = -1
	b.dist = -1.0
	_insert(b)
	_level(b)
	building_added.emit(b)
	if b.done:
		_register(b)
	if b.type == "harbor":
		_claim(f, b)
	fx.emit("place", b.pos3(), Vector3(b.w, 0, b.d))
	return ""

## Kosten der naechsten Ausbaustufe eines Gebaeudes ({} = nicht ausbaubar).
func upgrade_cost(f: Faction, b: Building) -> Dictionary:
	if b.is_house():
		if b.tier >= 5:
			return {}
		return DB.tiers[b.tier].build
	if b.level >= 3 or not (b.def.time > 0.0 or b.def.has("store")):
		return {}
	var c := {}
	var k := 0.8 if b.level == 1 else 1.4
	for g in b.def.cost:
		c[g] = ceilf(b.def.cost[g] * k)
	c["tools"] = c.get("tools", 0.0) + (3.0 if b.level == 1 else 6.0)
	if b.level == 2:
		c["concrete"] = c.get("concrete", 0.0) + 8.0
	return c

func upgrade_err(f: Faction, b: Building) -> String:
	var c := upgrade_cost(f, b)
	if c.is_empty():
		return "err.maxlevel"
	if b.is_house():
		if not b.can_up and not f.all_unlocked:
			return "err.notready"
	elif not f.all_unlocked and f.bonus("level") < b.level + 1:
		return "err.needtech"
	if not f.can_pay(c):
		return "err.cost"
	return ""

func _cmd_upgrade(f: Faction, c: Dictionary) -> String:
	var last := "err.unknown"
	var did := 0
	for id: int in c.ids:
		var b: Building = buildings.get(id)
		if b == null or b.fid != f.id or not b.done:
			continue
		last = upgrade_err(f, b)
		if last != "":
			continue
		f.pay(upgrade_cost(f, b))
		upgrade(b)
		did += 1
	return "" if did > 0 else last

func upgrade(b: Building) -> void:
	if b.is_house():
		b.tier += 1
		b.can_up = false
		ppl.mark_house(b)
		story.on_event("tier", b.fid, str(b.tier))
	else:
		b.level += 1
		b.hp += b.def.hp * 0.3
		eco.mark_capacity(b.fid)
	fx.emit("upgrade", b.pos3(), Vector3(b.w, 0, b.d))
	building_changed.emit(b)

func _cmd_pause(f: Faction, c: Dictionary) -> String:
	for id: int in c.ids:
		var b: Building = buildings.get(id)
		if b and b.fid == f.id:
			b.paused = bool(c.on)
			if b.def.has("service"):
				ppl.mark_area(b)
			building_changed.emit(b)
	return ""

func _cmd_repair(f: Faction, c: Dictionary) -> String:
	var b: Building = buildings.get(c.id)
	if b == null or b.fid != f.id:
		return "err.unknown"
	var frac := 1.0 - clampf(b.hp / max_hp(b), 0.0, 1.0)
	if b.ruin:
		frac = 1.0
	var cost := {}
	for g in b.def.cost:
		cost[g] = ceilf(b.def.cost[g] * frac * 0.5)
	if not f.can_pay(cost):
		return "err.cost"
	f.pay(cost)
	b.hp = max_hp(b)
	b.fire = 0.0
	if b.ruin:
		b.ruin = false
		b.done = false
		b.progress = 0.3
	building_changed.emit(b)
	return ""

func _cmd_cheat(f: Faction, c: Dictionary) -> String:
	if not cfg.get("cheats", false):
		return "err.unknown"
	f.money += c.get("money", 0)
	for g in c.get("goods", {}):
		f.add(g, c.goods[g])
	return ""

func has_vegetation(i: int) -> bool:
	return bare[i] == 0
