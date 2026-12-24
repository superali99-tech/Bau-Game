class_name Tools
extends Node
## Eingaben in der Spielwelt: Auswahl, Bauwerkzeuge, Truppenbefehle.
## Maus und Beruehrung teilen sich die Werkzeuge; bei Beruehrung wird mit Knoepfen bestaetigt.

signal changed                       ## Werkzeug oder Vorschau geaendert
signal picked(what: Variant)         ## Building, PeopleView.Walker oder null
signal army_changed
signal menu_wanted

const N := MapData.SIZE
const PATHS := ["road", "road_paved", "aqueduct", "wall"]
const DEPOSITS := ["stone", "clay", "iron", "copper", "tin", "gold", "marble"]

var view: WorldView
var w: GameWorld
var ghost: Ghost
var mode := ""                       ## "", place, move, raze, upgrade, rally, "road" ...
var type := ""
var rot := 0
var auto_rot := true
var variant := 0
var tier := 1
var cell := Vector2i(-1, -1)
var err := ""
var cost := {}
var info := {}                       ## Zusatzangaben fuer die Werkzeugleiste
var path := PackedInt32Array()
var marks := {}                      ## Gebaeude-Id -> true
var cells := {}                      ## markierte Weg-/Leitungszellen
var moving: Building
var rally_b: Building
var touch := false
var tap_ms := 700                    ## laenger gehalten ist kein Tippen mehr
var sel: Building
var sel_walker: PeopleView.Walker
var squads := {}
var box_mode := false
var box := Rect2()                   ## Auswahlrahmen (Bildschirm)

var _start := Vector2i(-1, -1)
var _segs: Array = []
var _hover := Vector2i(-1, -1)
var _press := Vector2.ZERO
var _press_t := 0
var _rpress := Vector2(-1, -1)
var _rdrag := false
var _down := false
var _drag := false
var _own_drag := false
var _grab := Vector2.ZERO
var _fingers := {}
var _last_tap := 0
var _last_id := 0
var _snap_t := 0

func setup(v: WorldView) -> void:
	view = v
	w = v.w
	touch = Cfg.mobile or DisplayServer.is_touchscreen_available()
	ghost = Ghost.new()
	view.add_child(ghost)
	ghost.setup(w.map)
	w.building_removed.connect(func(b: Building) -> void:
		if sel == b:
			select(null)
		if moving == b:
			cancel()
		marks.erase(b.id))
	w.squad_removed.connect(func(s: Squad) -> void:
		if squads.erase(s.id):
			_army())

func f() -> Faction:
	return Game.f()

# ---------------------------------------------------------------- Werkzeugwahl

func start(m: String, what: Variant = null) -> void:
	cancel(false)
	mode = m
	match m:
		"place":
			type = what
			rot = 0 if auto_rot else rot
			auto_rot = true
			variant = randi() % 3
			tier = 1
			cost = w.cost_of(f(), DB.buildings[type])
		"move":
			moving = what
			type = moving.type
			rot = moving.rot
			auto_rot = false
			variant = moving.variant
			tier = maxi(moving.tier, 1)
			cost = {"money": ceilf(moving.def.cost.get("money", 0.0) * 0.2) + 10.0}
		"rally":
			rally_b = what
	select(null)
	_army_clear()
	if m == "place" and DB.buildings[type].place in DEPOSITS:
		_to_deposit()
	elif m in ["place", "move"] and touch:
		var c := view.get_viewport().get_visible_rect().size * Vector2(0.5, 0.45)
		_aim(c, true)
	changed.emit()

## Gruben brauchen ein Vorkommen: zum naechsten freien auf eigenem Boden schwenken.
func _to_deposit() -> void:
	var fo := view.rig._focus
	var best := {}
	var bd := INF
	for d: Dictionary in free_deposits(DB.buildings[type].place):
		var q := Vector2(d.cell[0] * 4.0 - fo.x, d.cell[1] * 4.0 - fo.z).length_squared()
		if q < bd:
			bd = q
			best = d
	if best.is_empty():
		Game.refused.emit("err.nodeposit", {})
		return
	if bd > pow(view.rig.dist * 0.7, 2.0):
		view.rig.fly_to(Vector3(best.cell[0] * 4.0, 0, best.cell[1] * 4.0), minf(view.rig.dist, 170.0))
	if touch:
		var q := w.find_near(f(), type, int(best.cell[0]), int(best.cell[1]), rot, 5, true)
		if not q.is_empty():
			cell = Vector2i(q.x, q.z)
			rot = q.rot
			_preview()

func free_deposits(kind: String) -> Array:
	return w.map.deposits.filter(func(d: Dictionary) -> bool:
		return d.type == kind and w.occ[int(d.cell[1]) * N + int(d.cell[0])] == 0 and w.owner.get(int(d.island), -1) == f().id)

## Gesuchtes Vorkommen des gewaehlten Gebaeudes, sonst "".
func deposit_kind() -> String:
	if mode in ["place", "move"] and DB.buildings[type].place in DEPOSITS:
		return DB.buildings[type].place
	return ""

func cancel(emit := true) -> void:
	mode = ""
	moving = null
	rally_b = null
	path = PackedInt32Array()
	_segs = []
	_start = Vector2i(-1, -1)
	marks = {}
	cells = {}
	err = ""
	cost = {}
	info = {}
	cell = Vector2i(-1, -1)
	box = Rect2()
	if ghost:
		ghost.clear()
	view.ter.show_ring()
	view.ter.select_rect()
	if emit:
		changed.emit()

func rotate_piece() -> void:
	if mode in ["place", "move"]:
		auto_rot = false
		var c := _center()
		rot = (rot + 1) % 4
		_place_at(c)
		_preview()

func active() -> bool:
	return mode != ""

func needs_confirm() -> bool:
	if mode in ["place", "move"]:
		return touch
	if mode in PATHS:
		return path.size() > 0 and touch
	if mode in ["raze", "upgrade"]:
		return marks.size() + cells.size() > 0
	return false

func confirm() -> void:
	match mode:
		"place", "move": _commit_place()
		"raze": _commit_raze()
		"upgrade": _commit_upgrade()
		_:
			if mode in PATHS:
				_commit_path()

func undo_segment() -> void:
	if _segs.size() > 0:
		path.resize(_segs.pop_back())
		_start = Vector2i(path[-1] % N, path[-1] / N) if path.size() > 0 else Vector2i(-1, -1)
		_path_cost()
		_preview()

# ---------------------------------------------------------------- Gebaeude setzen

func _size() -> Vector2i:
	var d: Dictionary = DB.buildings[type]
	return Vector2i(d.w, d.d) if rot % 2 == 0 else Vector2i(d.d, d.w)

func _center() -> Vector2:
	return (Vector2(cell) + Vector2(_size()) * 0.5) * 4.0

func _place_at(p: Vector2) -> void:
	var s := _size()
	cell = Vector2i(roundi(p.x / 4.0 - s.x * 0.5), roundi(p.y / 4.0 - s.y * 0.5))

func _aim(screen: Vector2, snap := false) -> void:
	var g: Variant = view.rig.pick(screen)
	if g == null:
		return
	var before := cell
	var old_rot := rot
	_place_at(Vector2(g.x, g.z))
	if cell == before and not snap:
		return
	var def: Dictionary = DB.buildings[type]
	if auto_rot and def.place != "coast":
		_face_road()
	var e := w.can_place(f(), type, cell.x, cell.y, rot, moving)
	if e != "" and e != "err.foreign" and e != "err.unowned" and e != "err.map":
		# an gueltige Stelle einrasten: Kueste, Vorkommen und mit dem Finger ueberall
		var special: bool = def.place != "land"
		var r := (6 if special else 2) if touch or special else 0
		if snap:
			r = 14 if special else 8
		if r > 0 and (snap or Time.get_ticks_msec() - _snap_t > 70):
			_snap_t = Time.get_ticks_msec()
			var s := _size()
			var q := w.find_near(f(), type, cell.x + s.x / 2, cell.y + s.y / 2, rot, r, special and auto_rot)
			if not q.is_empty():
				cell = Vector2i(q.x, q.z)
				rot = q.rot
	if cell != before or rot != old_rot or snap:
		_preview()

## Tuer zum Weg drehen; ohne Weg in der Naehe wenigstens so, dass sie nicht zugebaut ist.
func _face_road() -> void:
	var c := _center()
	var open := -1
	for k in 4:
		var q := (rot + k) % 4
		var b := Building.new()
		b.def = DB.buildings[type]
		b.rot = q
		b.fit()
		b.cx = roundi(c.x / 4.0 - b.w * 0.5)
		b.cz = roundi(c.y / 4.0 - b.d * 0.5)
		var o := b.door_cell()
		if o.x > 0 and o.y > 0 and o.x < N and o.y < N and w.road[o.y * N + o.x] != 0:
			rot = q
			_place_at(c)
			return
		if open < 0 and w.door_open(b.cx, b.cz, b.w, b.d, q):
			open = q
	if open >= 0 and open != rot:
		rot = open
		_place_at(c)

func _preview() -> void:
	if mode in ["place", "move"]:
		if cell.x < 0:
			return
		var def: Dictionary = DB.buildings[type]
		err = w.can_place(f(), type, cell.x, cell.y, rot, moving)
		if err == "" and mode == "place" and def.get("unique", false) and w.count(f().id, type) > 0:
			err = "err.unique"
		var poor := err == "" and not f().can_pay(cost)
		var s := _size()
		var c := _center()
		var y := _level_at(def, s)
		var col := Ghost.NO if err != "" else (Ghost.MONEY if poor else Ghost.OK)
		ghost.model(DB.model_of(type, tier, variant), Transform3D(Basis(Vector3.UP, rot * PI * 0.5), Vector3(c.x, y, c.y)), col)
		view.ter.select_rect(Rect2i(cell, s))
		info = {}
		var r := _radius(def)
		view.ter.show_ring(c, r * 4.0)
		if r > 0.0:
			info.houses = _houses_in(c / 4.0, r)
		var q := w.eco.site_preview(def, cell.x, cell.y, s.x, s.y)
		if q >= 0.0:
			info.site = q
		if def.kind != "house" and def.wn > 0 or def.kind == "house":
			info.road = _touches_road(s)
		if poor:
			err = "err.cost"
	elif mode in PATHS:
		var l := []
		for i in path:
			l.append([i, Ghost.OK if _cell_ok(i) else Ghost.NO])
		if _hover.x >= 0 and path.is_empty():
			var i := _hover.y * N + _hover.x
			l.append([i, Ghost.OK if _cell_ok(i) else Ghost.NO])
		ghost.cells(l)
	elif mode in ["raze", "upgrade"]:
		var l := []
		for id: int in marks:
			var b: Building = w.buildings.get(id)
			if b:
				l.append([b, Ghost.NO if mode == "raze" else (Ghost.OK if w.upgrade_err(f(), b) == "" else Ghost.MONEY)])
		if cells.size() > 0 and l.is_empty():
			var c := []
			for i: int in cells:
				c.append([i, Ghost.NO])
			ghost.cells(c)
		else:
			ghost.boxes(l)
	changed.emit()

func _level_at(def: Dictionary, s: Vector2i) -> float:
	if def.place == "coast":
		return 0.0 if moving == null else moving.y
	var sum := 0.0
	for z in s.y + 1:
		for x in s.x + 1:
			sum += w.map.h[(cell.y + z) * N + cell.x + x]
	return sum / ((s.x + 1) * (s.y + 1))

func _radius(def: Dictionary) -> float:
	var r := 0.0
	if def.has("service"):
		r = def.service[2] * (1.0 + f().bonus("radius"))
	if def.has("water_dist"):
		r = def.water_dist * (1.0 + f().bonus("water"))
	if def.has("beauty"):
		r = maxf(r, def.beauty[1])
	if def.has("forest"):
		r = def.forest
	return r

func _houses_in(c: Vector2, r: float) -> int:
	var n := 0
	for h in w.own(f().id):
		if h.is_house() and Vector2(h.cx + 1.5, h.cz + 1.5).distance_to(c) <= r:
			n += 1
	return n

func _touches_road(s: Vector2i) -> bool:
	for x in range(cell.x, cell.x + s.x):
		if w.road[(cell.y - 1) * N + x] != 0 or w.road[(cell.y + s.y) * N + x] != 0:
			return true
	for z in range(cell.y, cell.y + s.y):
		if w.road[z * N + cell.x - 1] != 0 or w.road[z * N + cell.x + s.x] != 0:
			return true
	return false

func _commit_place() -> void:
	if cell.x < 0:
		return
	_preview()
	if err != "":
		Game.refused.emit(err, {})
		return
	if mode == "move":
		if Game.send({"do": "move", "id": moving.id, "x": cell.x, "z": cell.y, "rot": rot}) == "":
			cancel()
		return
	var c := {"do": "place", "type": type, "x": cell.x, "z": cell.y, "rot": rot, "v": variant}
	if tier > 1:
		c.tier = tier
	if Game.send(c) != "":
		return
	variant = randi() % 3
	if DB.buildings[type].get("unique", false):
		cancel()
		return
	if touch:
		# naechster freier Platz daneben
		var s := _size()
		var q := w.find_near(f(), type, cell.x + s.x / 2 + s.x, cell.y + s.y / 2, rot, 5, false)
		if not q.is_empty():
			cell = Vector2i(q.x, q.z)
	_preview()

# ---------------------------------------------------------------- Wege, Leitungen, Mauern

func _cell_ok(i: int) -> bool:
	match mode:
		"road", "road_paved": return w.road_ok(f(), i) == "" or w.road[i] != 0
		"aqueduct": return w.aqua_ok(f(), i) == "" or w.aqua[i] != 0
	return w.wall_ok(f(), i) == "" or (w.occ[i] != 0 and w.buildings[w.occ[i]].def.kind == "wall")

func _cell_at(screen: Vector2) -> Vector2i:
	var g: Variant = view.rig.pick(screen)
	if g == null:
		return Vector2i(-1, -1)
	return Vector2i(clampi(int(g.x / 4.0), 0, N - 1), clampi(int(g.z / 4.0), 0, N - 1))

func _draw_to(c: Vector2i) -> void:
	if c.x < 0 or _start.x < 0:
		return
	var base: int = _segs[-1] if _segs.size() > 0 else 0
	path.resize(base)
	var seg := w.mil.nav.draft(_start, c, _cell_ok)
	if seg.is_empty():
		err = "err.path"
		seg.append(_start.y * N + _start.x)
	else:
		err = ""
	path.append_array(seg.slice(1) if base > 0 else seg)
	_path_cost()
	_preview()

func _path_cost() -> void:
	match mode:
		"road": cost = w.road_cost(path, GameWorld.DIRT)
		"road_paved": cost = w.road_cost(path, GameWorld.PAVED)
		_:
			cost = {}
			var n := 0
			for i in path:
				if (w.aqua[i] == 0 if mode == "aqueduct" else w.occ[i] == 0):
					n += 1
			var one := w.cost_of(f(), DB.buildings[mode])
			for g in one:
				cost[g] = one[g] * n
	info = {"len": path.size()}
	if err == "" and path.size() > 0 and not f().can_pay(cost):
		err = "err.cost"

func _commit_path() -> bool:
	if path.is_empty():
		return false
	var c := {"do": mode, "cells": path}
	if mode == "road_paved":
		c = {"do": "road", "cells": path, "kind": GameWorld.PAVED}
	elif mode == "road":
		c.kind = GameWorld.DIRT
	if Game.send(c) != "":
		return false
	Sfx.play("road", -4.0)
	path = PackedInt32Array()
	_segs = []
	_start = Vector2i(-1, -1)
	cost = {}
	_preview()
	return true

# ---------------------------------------------------------------- Abreissen, Ausbauen

func _mark_at(screen: Vector2) -> void:
	var b := view.pick_building(screen)
	if b and b.fid == f().id:
		if marks.has(b.id):
			marks.erase(b.id)
		elif mode == "raze" or not w.upgrade_cost(f(), b).is_empty():
			marks[b.id] = true
	elif mode == "raze":
		var c := _cell_at(screen)
		var i := c.y * N + c.x
		if c.x >= 0 and (w.road[i] != 0 or w.aqua[i] != 0):
			if cells.has(i):
				cells.erase(i)
			else:
				cells[i] = true
	_sum_marks()

func _mark_box(a: Vector2, b: Vector2) -> void:
	var g0: Variant = view.rig.pick(a)
	var g1: Variant = view.rig.pick(b)
	if g0 == null or g1 == null:
		return
	marks = {}
	cells = {}
	var r := Rect2i(int(minf(g0.x, g1.x) / 4.0), int(minf(g0.z, g1.z) / 4.0), int(absf(g1.x - g0.x) / 4.0) + 1, int(absf(g1.z - g0.z) / 4.0) + 1)
	r = r.intersection(Rect2i(0, 0, N, N))
	if r.get_area() > 40000:
		return
	view.ter.select_rect(r)
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := z * N + x
			if w.occ[i] != 0:
				var o: Building = w.buildings[w.occ[i]]
				if o.fid == f().id and not marks.has(o.id) and (mode == "raze" or w.upgrade_err(f(), o) == "") and not (mode == "raze" and o.type == "harbor"):
					marks[o.id] = true
			elif mode == "raze" and (w.road[i] != 0 or w.aqua[i] != 0) and w.owner_at(x, z) == f().id:
				cells[i] = true
	_sum_marks()

func _sum_marks() -> void:
	cost = {}
	err = ""
	if mode == "upgrade":
		for id: int in marks:
			var c := w.upgrade_cost(f(), w.buildings[id])
			for g in c:
				cost[g] = cost.get(g, 0.0) + c[g]
			if marks.size() == 1:
				err = w.upgrade_err(f(), w.buildings[id])
	info = {"count": marks.size() + cells.size()}
	_preview()

func _commit_raze() -> void:
	if marks.is_empty() and cells.is_empty():
		return
	Game.send({"do": "raze", "ids": PackedInt32Array(marks.keys()), "cells": PackedInt32Array(cells.keys())})
	marks = {}
	cells = {}
	view.ter.select_rect()
	_sum_marks()

func _commit_upgrade() -> void:
	if marks.is_empty():
		return
	Game.send({"do": "upgrade", "ids": PackedInt32Array(marks.keys())})
	marks = {}
	view.ter.select_rect()
	_sum_marks()

# ---------------------------------------------------------------- Auswahl und Truppen

func select(b: Variant) -> void:
	sel = b if b is Building else null
	sel_walker = b if b is PeopleView.Walker else null
	if mode == "":
		if sel:
			view.ter.select_rect(sel.rect())
			var r := w.ppl.radius_of(sel)
			view.ter.show_ring(sel.center(), r * 4.0)
		else:
			view.ter.select_rect()
			view.ter.show_ring()
	picked.emit(b)

func _army() -> void:
	view.army.selected = squads
	army_changed.emit()

func _army_clear() -> void:
	if squads.size() > 0:
		squads.clear()
		_army()

func select_squads(ids: Array, add := false) -> void:
	if not add:
		squads.clear()
	for id: int in ids:
		squads[id] = true
	if squads.size() > 0:
		sel = null
		sel_walker = null
		view.ter.select_rect()
		view.ter.show_ring()
		picked.emit(null)
		Sfx.play("select", -8.0)
	_army()

func _select_at(screen: Vector2, add := false) -> void:
	var r := view.rig.ray(screen)
	var id := view.army.pick(r[0], r[1])
	var now := Time.get_ticks_msec()
	if id != 0:
		var s: Squad = w.mil.squads.get(id)
		if s and s.fid == f().id:
			if _last_id == id and now - _last_tap < 420:
				# Doppeltipp: alle gleichen Typs im Bild
				var l := []
				var vr := view.get_viewport().get_visible_rect()
				for q in w.mil.of(f().id):
					var p3 := Vector3(q.x, w.map.height(q.x, q.z), q.z)
					if q.type == s.type and not view.rig.cam.is_position_behind(p3) and vr.has_point(view.rig.cam.unproject_position(p3)):
						l.append(q.id)
				select_squads(l)
			elif squads.has(id) and squads.size() > 1 and add:
				squads.erase(id)
				_army()
			else:
				select_squads([id], add)
			_last_id = id
			_last_tap = now
			return
		if s and squads.size() > 0 and w.mil.hostile(f().id, s.fid):
			_order(Vector2(s.x, s.z), id, 0)
			return
	_last_tap = now
	_last_id = 0
	var b := view.pick_building(screen)
	if squads.size() > 0:
		if b and w.mil.hostile(f().id, b.fid):
			_order(b.center(), 0, b.id)
			return
		if b == null or b.fid != f().id:
			var g: Variant = view.rig.pick(screen)
			if g != null:
				_order(Vector2(g.x, g.z))
			return
		_army_clear()
	if view.rig.dist < 130.0:
		var p := view.people.pick(r[0], r[1])
		if p:
			select(p)
			Sfx.play("select", -10.0)
			return
	if b == null and sel == null and sel_walker == null:
		return
	select(b)
	if b:
		Sfx.play("select", -8.0)

func _order(p: Vector2, tq := 0, tb := 0) -> void:
	var ids := PackedInt32Array(squads.keys())
	if ids.is_empty():
		return
	Game.send({"do": "order", "ids": ids, "x": p.x, "z": p.y, "attack": true, "tq": tq, "tb": tb})
	Sfx.play("order", -6.0)
	_pulse(p, Color(1.0, 0.35, 0.25) if tq != 0 or tb != 0 else Color(0.55, 1.0, 0.5))

func _pulse(p: Vector2, c: Color) -> void:
	var t := create_tween()
	t.tween_method(func(r: float) -> void: view.ter.show_ring(p, r, c), 13.0, 2.5, 0.45)
	t.tween_callback(func() -> void:
		if sel == null and mode == "":
			view.ter.show_ring())

func _box_select(a: Vector2, b: Vector2) -> void:
	var r := Rect2(a, Vector2.ZERO).expand(b)
	var l := []
	for s in w.mil.of(f().id):
		var p := Vector3(s.x, maxf(w.map.height(s.x, s.z), 0.0) + 1.0, s.z)
		if not view.rig.cam.is_position_behind(p) and r.has_point(view.rig.cam.unproject_position(p)):
			l.append(s.id)
	if l.size() > 0:
		select_squads(l)

func set_box_mode(on: bool) -> void:
	box_mode = on

# ---------------------------------------------------------------- Eingaben

func _unhandled_input(e: InputEvent) -> void:
	if view == null or not view.rig.enabled:
		return
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		touch = true
		_touch(e)
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventMouse:
		touch = false
		if view.rig.handle_input(e):
			return
		_mouse(e)
	elif e is InputEventMagnifyGesture or e is InputEventPanGesture:
		view.rig.handle_input(e)
	elif e is InputEventKey and e.pressed and not e.echo:
		_key(e)

func _mouse(e: InputEventMouse) -> void:
	if e is InputEventMouseMotion:
		if _rpress.x >= 0.0 and e.button_mask & MOUSE_BUTTON_MASK_RIGHT == 0:
			_rpress = Vector2(-1, -1)      # ueber einer Tafel losgelassen
			_rdrag = false
		if _rpress.x >= 0.0:
			# rechte Taste gezogen: Karte verschieben, sonst zaehlt es beim Loslassen als Klick
			if not _rdrag and e.position.distance_to(_rpress) > 9.0:
				_rdrag = true
				view.rig.drag_to(_rpress, e.position)
			elif _rdrag:
				view.rig.drag_to(e.position - e.relative, e.position)
			if _rdrag:
				return
		if _down and not _drag and e.position.distance_to(_press) > 7.0:
			_drag = true
		if mode in ["place", "move"]:
			_aim(e.position)
		elif mode in PATHS:
			var c := _cell_at(e.position)
			if c != _hover:
				_hover = c
				if _start.x >= 0:
					_draw_to(c)
				else:
					_preview()
		elif mode in ["raze", "upgrade"] and _drag:
			_mark_box(_press, e.position)
		elif mode == "" and _drag:
			box = Rect2(_press, Vector2.ZERO).expand(e.position)
		return
	if not e is InputEventMouseButton:
		return
	if e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down = true
			_drag = false
			_press = e.position
			match mode:
				"place", "move":
					_aim(e.position)
					_commit_place()
					return
				"rally": _set_rally(e.position)
				"grab": _grab_at(e.position)
			if mode in PATHS:
				var c := _cell_at(e.position)
				if _start.x >= 0 and path.size() > 0:
					var end := Vector2i(path[-1] % N, path[-1] / N)
					if _commit_path():
						_start = end
				elif c.x >= 0:
					_start = c
					_draw_to(c)
		elif _down:
			_down = false
			if mode in PATHS and _drag and path.size() > 1:
				_commit_path()
			elif mode in ["raze", "upgrade"]:
				if not _drag:
					marks = {}
					cells = {}
					_mark_at(e.position)
					if mode == "raze":
						_commit_raze()
					elif err == "":
						_commit_upgrade()
					elif marks.size() > 0:
						Game.refused.emit(err, {})
			elif mode == "":
				if _drag:
					_box_select(_press, e.position)
				else:
					_select_at(e.position, e.shift_pressed)
			box = Rect2()
			_drag = false
	elif e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed:
			_rpress = e.position
			_rdrag = false
			return
		var dragged := _rdrag or _rpress.x < 0.0
		_rpress = Vector2(-1, -1)
		_rdrag = false
		if dragged:
			return
		if mode in PATHS and _start.x >= 0:
			_start = Vector2i(-1, -1)
			path = PackedInt32Array()
			_segs = []
			cost = {}
			_preview()
		elif mode != "":
			cancel()
		elif squads.size() > 0:
			var r := view.rig.ray(e.position)
			var id := view.army.pick(r[0], r[1])
			var s: Squad = w.mil.squads.get(id)
			var b := view.pick_building(e.position)
			var g: Variant = view.rig.pick(e.position)
			if s and w.mil.hostile(f().id, s.fid):
				_order(Vector2(s.x, s.z), id, 0)
			elif b and w.mil.hostile(f().id, b.fid):
				_order(b.center(), 0, b.id)
			elif g != null:
				_order(Vector2(g.x, g.z))
		else:
			select(null)

func _set_rally(screen: Vector2) -> void:
	var g: Variant = view.rig.pick(screen)
	if g != null and rally_b:
		Game.send({"do": "rally", "b": rally_b.id, "x": g.x, "z": g.z})
		_pulse(Vector2(g.x, g.z), Color(0.6, 0.8, 1.0))
		var b := rally_b
		cancel()
		select(b)

func _touch(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_fingers[e.index] = e.position
			view.rig.handle_input(e)
			if _fingers.size() == 1:
				_press = e.position
				_press_t = Time.get_ticks_msec()
				_drag = false
				_own_drag = _wants_drag(e.position)
				view.rig.one_finger = not _own_drag
			else:
				# zweiter Finger: Werkzeug loslassen, Kamera uebernimmt
				if _own_drag and mode in PATHS and _drag:
					_drag = false
				_own_drag = false
				_press_t = 0
				box = Rect2()
				view.rig.one_finger = true
		else:
			_fingers.erase(e.index)
			view.rig.handle_input(e)
			if _fingers.is_empty():
				if _own_drag and _drag:
					_drag_end(e.position)
				elif not _drag and _press_t > 0 and Time.get_ticks_msec() - _press_t < tap_ms and e.position.distance_to(_press) < 22.0:
					_tap(e.position)
				_own_drag = false
				_drag = false
				view.rig.one_finger = true
	elif e is InputEventScreenDrag:
		if not _fingers.has(e.index):
			return
		_fingers[e.index] = e.position
		if _fingers.size() == 1 and not _drag and e.position.distance_to(_press) > 16.0:
			_drag = true
			if _own_drag:
				_drag_begin()
		if _own_drag and _fingers.size() == 1:
			view.rig.handle_input(e)
			if _drag:
				_drag_move(e.position)
		else:
			view.rig.handle_input(e)

func _wants_drag(p: Vector2) -> bool:
	if mode in ["place", "move"] and cell.x >= 0:
		var c := _center()
		var s := view.rig.cam.unproject_position(Vector3(c.x, w.map.height(c.x, c.y) + 3.0, c.y))
		var e := view.rig.cam.unproject_position(Vector3(c.x, w.map.height(c.x, c.y) + 3.0, c.y) + view.rig.cam.global_basis.x * (_size().x * 2.6))
		_grab = s - p
		return p.distance_to(s) < maxf(e.distance_to(s), 80.0)
	if mode in PATHS or mode in ["raze", "upgrade"]:
		return true
	return box_mode

func _drag_begin() -> void:
	if mode in PATHS:
		var c := _cell_at(_press)
		if path.size() > 0 and _start.x >= 0 and Vector2(c - _start).length() < 10.0:
			_segs.append(path.size())
		else:
			path = PackedInt32Array()
			_segs = []
			_start = c
		err = ""

func _drag_move(p: Vector2) -> void:
	if mode in ["place", "move"]:
		_aim(p + _grab)
	elif mode in PATHS:
		var c := _cell_at(p)
		if c != _hover:
			_hover = c
			_draw_to(c)
	elif mode in ["raze", "upgrade"]:
		_mark_box(_press, p)
	else:
		box = Rect2(_press, Vector2.ZERO).expand(p)

func _drag_end(p: Vector2) -> void:
	if mode in PATHS and path.size() > 0:
		_start = Vector2i(path[-1] % N, path[-1] / N)
		_preview()
	elif mode == "" and box_mode:
		_box_select(_press, p)
		box = Rect2()
		box_mode = false
		army_changed.emit()

func _tap(p: Vector2) -> void:
	if mode in ["place", "move"]:
		_aim(p, true)
	elif mode in PATHS:
		var c := _cell_at(p)
		if path.size() > 0:
			_segs.append(path.size())
			_draw_to(c)
			_start = Vector2i(path[-1] % N, path[-1] / N)
		else:
			_start = c
			_segs = []
			_draw_to(c)
	elif mode in ["raze", "upgrade"]:
		_mark_at(p)
	elif mode == "rally":
		_set_rally(p)
	elif mode == "grab":
		_grab_at(p)
	else:
		_select_at(p, false)

func _grab_at(p: Vector2) -> void:
	var b := view.pick_building(p)
	if b and b.fid == f().id and not b.def.kind in ["wall", "gate"]:
		start("move", b)

func _key(e: InputEventKey) -> void:
	match e.keycode:
		KEY_ESCAPE:
			if mode != "":
				cancel()
			elif sel or sel_walker or squads.size() > 0:
				select(null)
				_army_clear()
			else:
				menu_wanted.emit()
		KEY_R, KEY_COMMA, KEY_PERIOD:
			rotate_piece()
		KEY_ENTER, KEY_KP_ENTER:
			confirm()
		KEY_X, KEY_DELETE:
			if sel and sel.fid == f().id and e.keycode == KEY_DELETE:
				Game.send({"do": "raze", "ids": PackedInt32Array([sel.id]), "cells": PackedInt32Array()})
			else:
				start("raze")
		KEY_M:
			if sel and sel.fid == f().id:
				start("move", sel)
		KEY_U:
			if sel and sel.fid == f().id:
				Game.send({"do": "upgrade", "ids": PackedInt32Array([sel.id])})
			else:
				start("upgrade")
		KEY_P:
			var b := view.pick_building(view.get_viewport().get_mouse_position())
			if b and b.fid == f().id and w.is_unlocked(f(), b.type):
				if b.def.kind == "wall":
					start("wall")
				else:
					start("place", b.type)
