class_name NavGrid
extends RefCounted
## Wegsuche: je Insel ein zellgenaues Landraster, dazu ein grobes Seeraster (16 m).
## Fuer Feinde sind Gebaeude und Mauern begehbar, aber teuer; dort muessen sie sich durchschlagen.

const N := MapData.SIZE
const SC := 4
const FRIEND := 0
const FOE := 1

var w: GameWorld
var land := {}
var mode := {}
var sea: AStarGrid2D
var beaches := {}
var rivers := {}
var _routes := {}

func _init(world: GameWorld) -> void:
	w = world

func grid(rid: int) -> AStarGrid2D:
	if land.has(rid):
		return land[rid]
	var isl := w.map.island_by_id(rid)
	if isl.is_empty():
		return null
	var r := Rect2i(int(isl.rect[0]) - 1, int(isl.rect[1]) - 1, int(isl.rect[2]) + 2, int(isl.rect[3]) + 2)
	r = r.intersection(Rect2i(1, 1, N - 3, N - 3))
	var g := AStarGrid2D.new()
	g.region = r
	g.cell_size = Vector2.ONE
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.update()
	var type := w.map.type
	var region := w.map.region
	var bl := PackedVector2Array()
	var rv: Array[Vector2i] = []
	for z in range(r.position.y, r.end.y):
		var run := -1
		var i := z * N + r.position.x
		for x in range(r.position.x, r.end.x + 1):
			var solid := false
			if x < r.end.x:
				var t := type[i]
				if t <= MapData.SHALLOW or region[i] != rid:
					solid = true
				elif t == MapData.RIVER:
					solid = w.road[i] == 0
					rv.append(Vector2i(x, z))
				elif t == MapData.ROCK:
					solid = w.map.cell_slope(x, z) > 3.0
				elif t == MapData.BEACH and (x + z * 3) % 7 == 0 and (type[i + 1] <= 1 or type[i - 1] <= 1 or type[i + N] <= 1 or type[i - N] <= 1):
					bl.append(Vector2(x, z))
			if solid:
				if run < 0:
					run = x
			elif run >= 0:
				g.fill_solid_region(Rect2i(run, z, x - run, 1), true)
				run = -1
			i += 1
	land[rid] = g
	mode[rid] = FRIEND
	beaches[rid] = bl
	rivers[rid] = rv
	for b: Building in w.buildings.values():
		if w.island_of(b.cx + b.w / 2, b.cz + b.d / 2) == rid or w.island_of(b.cx, b.cz) == rid:
			_stamp(g, b, FRIEND, true)
	return g

func _stamp(g: AStarGrid2D, b: Building, m: int, on: bool) -> void:
	var gate: bool = b.def.kind == "gate"
	var mid := b.door_axis_cell()
	var weight := 26.0
	if b.def.kind == "wall":
		weight = 30.0
	elif gate:
		weight = 20.0
	for z in range(b.cz, b.cz + b.d):
		for x in range(b.cx, b.cx + b.w):
			var c := Vector2i(x, z)
			if not g.is_in_boundsv(c):
				continue
			if w.map.type[z * N + x] <= MapData.SHALLOW:
				continue
			if on:
				g.set_point_solid(c, m == FRIEND and not (gate and c == mid))
				g.set_point_weight_scale(c, weight if not (gate and c == mid and m == FRIEND) else 1.0)
			else:
				g.set_point_solid(c, false)
				g.set_point_weight_scale(c, 1.0)

func on_building(b: Building, on: bool) -> void:
	for rid: int in land:
		var g: AStarGrid2D = land[rid]
		if g.region.intersects(b.rect()):
			_stamp(g, b, mode[rid], on)

func on_roads(r: Rect2i) -> void:
	# neue Bruecken oeffnen Fluesse
	for rid: int in land:
		var g: AStarGrid2D = land[rid]
		var q := g.region.intersection(r)
		for z in range(q.position.y, q.end.y):
			for x in range(q.position.x, q.end.x):
				var i := z * N + x
				if w.map.type[i] == MapData.RIVER:
					g.set_point_solid(Vector2i(x, z), w.road[i] == 0)

func set_mode(rid: int, m: int) -> void:
	var g := grid(rid)
	if g == null or mode[rid] == m:
		return
	mode[rid] = m
	for b: Building in w.buildings.values():
		if g.region.intersects(b.rect()):
			_stamp(g, b, m, true)

func nearest_free(g: AStarGrid2D, c: Vector2i, radius := 14) -> Vector2i:
	if g.is_in_boundsv(c) and not g.is_point_solid(c):
		return c
	for r in range(1, radius + 1):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) == r:
					var q := c + Vector2i(dx, dz)
					if g.is_in_boundsv(q) and not g.is_point_solid(q):
						return q
	return Vector2i(-1, -1)

## Landweg in Weltkoordinaten; leer, wenn unerreichbar.
func land_path(rid: int, m: int, ax: float, az: float, bx: float, bz: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var g := grid(rid)
	if g == null:
		return out
	set_mode(rid, m)
	var a := nearest_free(g, Vector2i(int(ax / 4.0), int(az / 4.0)))
	var b := nearest_free(g, Vector2i(int(bx / 4.0), int(bz / 4.0)), 24)
	if a.x < 0 or b.x < 0:
		return out
	var ids := g.get_id_path(a, b, true)
	return _smooth(g, ids, 4.0, m == FRIEND)

## Bauzug fuer Strassen und Aquaedukte: erst gerade Winkel, sonst Umweg um Hindernisse.
## Fluesse duerfen ueberbrueckt werden, kosten aber.
func draft(a: Vector2i, b: Vector2i, allowed: Callable) -> PackedInt32Array:
	var out := PackedInt32Array()
	var rid := w.island_of(a.x, a.y)
	if rid == 0:
		rid = w.island_of(b.x, b.y)
	if absi(b.x - a.x) + absi(b.y - a.y) < 240:
		for order in 2:
			out.clear()
			var x := a.x
			var z := a.y
			var ok := true
			var wet := 0
			while true:
				var i := z * N + x
				if not allowed.call(i):
					ok = false
					break
				if w.map.type[i] == MapData.RIVER:
					wet += 1
				out.append(i)
				if x == b.x and z == b.y:
					break
				if (order == 0 or z == b.y) and x != b.x:
					x += signi(b.x - x)
				else:
					z += signi(b.y - z)
			if ok and wet < 9:
				return out
	out.clear()
	var g := grid(rid)
	if g == null or not g.is_in_boundsv(a) or not g.is_in_boundsv(b):
		return out
	set_mode(rid, FRIEND)
	var rv: Array[Vector2i] = rivers[rid]
	for c in rv:
		g.set_point_solid(c, false)
		g.set_point_weight_scale(c, 1.0 if w.road[c.y * N + c.x] != 0 else 7.0)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	var ids := g.get_id_path(a, b)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	for c in rv:
		g.set_point_solid(c, w.road[c.y * N + c.x] == 0)
		g.set_point_weight_scale(c, 1.0)
	for q in ids:
		out.append(q.y * N + q.x)
	return out

func _smooth(g: AStarGrid2D, ids: Array[Vector2i], scale: float, los: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var k := ids.size()
	if k == 0:
		return out
	var i := 0
	out.append(Vector2((ids[0].x + 0.5) * scale, (ids[0].y + 0.5) * scale))
	while i < k - 1:
		var j := i + 1
		if los:
			for q in [24, 12, 6, 3]:
				if i + q < k and _clear(g, ids[i], ids[i + q]):
					j = i + q
					break
		else:
			while j + 1 < k and ids[j + 1] - ids[j] == ids[i + 1] - ids[i]:
				j += 1
		out.append(Vector2((ids[j].x + 0.5) * scale, (ids[j].y + 0.5) * scale))
		i = j
	return out

func _clear(g: AStarGrid2D, a: Vector2i, b: Vector2i) -> bool:
	var dx := absi(b.x - a.x)
	var dy := absi(b.y - a.y)
	var steps := maxi(dx, dy) * 2
	for s in range(1, steps):
		var fx := a.x + 0.5 + float(b.x - a.x) * s / steps
		var fy := a.y + 0.5 + float(b.y - a.y) * s / steps
		if g.is_point_solid(Vector2i(int(fx), int(fy))):
			return false
	return true

# ---------------------------------------------------------------- See

func sea_grid() -> AStarGrid2D:
	if sea:
		return sea
	var m := N / SC
	sea = AStarGrid2D.new()
	sea.region = Rect2i(0, 0, m, m)
	sea.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	sea.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	sea.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	sea.update()
	var h := w.map.h
	for z in m:
		var run := -1
		for x in m + 1:
			var solid := false
			if x < m:
				var i := z * SC * N + x * SC
				solid = h[i + N + 1] > -1.1 or h[i + N + 3] > -1.1 or h[i + 3 * N + 1] > -1.1 or h[i + 3 * N + 3] > -1.1
			if solid:
				if run < 0:
					run = x
			elif run >= 0:
				sea.fill_solid_region(Rect2i(run, z, x - run, 1), true)
				run = -1
	return sea

func sea_path(ax: float, az: float, bx: float, bz: float) -> PackedVector2Array:
	var g := sea_grid()
	var out := PackedVector2Array()
	var a := nearest_free(g, Vector2i(int(ax / 16.0), int(az / 16.0)), 10)
	var b := nearest_free(g, Vector2i(int(bx / 16.0), int(bz / 16.0)), 16)
	if a.x < 0 or b.x < 0:
		return out
	return _smooth(g, g.get_id_path(a, b, true), 16.0, true)

## Kuestenpunkt einer Insel, der dem Ziel am naechsten liegt (Weltkoordinaten).
func landing(rid: int, x: float, z: float) -> Vector2:
	var g := grid(rid)
	if g == null:
		return Vector2(-1, -1)
	var best := Vector2(-1, -1)
	var bd := INF
	for p: Vector2 in beaches[rid]:
		if g.is_point_solid(Vector2i(p)):
			continue
		var dx := p.x * 4.0 - x
		var dz := p.y * 4.0 - z
		var d := dx * dx + dz * dz
		if d < bd:
			bd = d
			best = Vector2(p.x * 4.0 + 2.0, p.y * 4.0 + 2.0)
	return best

## Seeweg vom Hafen zum Kartenrand in Richtung einer fremden Stadt (fuer Haendler).
func exit_route(hb: Building, city: String) -> PackedVector2Array:
	var key := "%d/%s" % [hb.id, city]
	if _routes.has(key):
		return _routes[key]
	var c: Array = DB.cities[city].pos if DB.cities.has(city) else [0.5, 0.2]
	var dx: float = c[0] - 0.53
	var dz: float = c[1] - 0.46
	var k := 0.49 / maxf(absf(dx), absf(dz))
	var e := Vector2((0.5 + dx * k) * MapData.EXTENT, (0.5 + dz * k) * MapData.EXTENT)
	var f := front(hb, 26.0)
	var p := sea_path(f.x, f.y, e.x, e.y)
	if p.size() > 1:
		var last := p[p.size() - 1]
		p.append(last + (e - Vector2(MapData.EXTENT, MapData.EXTENT) * 0.5).normalized() * 1500.0)
		var q := PackedVector2Array([front(hb, 10.0)])
		q.append_array(p)
		p = q
	_routes[key] = p
	return p

## Punkt vor dem Gebaeude auf der Eingangs- bzw. Wasserseite.
func front(b: Building, d: float) -> Vector2:
	var c := b.center()
	var v: Vector2 = [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)][b.rot]
	return c + v * d

func forget_routes() -> void:
	_routes.clear()
