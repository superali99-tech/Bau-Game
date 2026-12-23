class_name ModuleView
extends Node3D
## Wege, Bruecken, Stadtmauern und Aquaedukte: alles, was zellenweise gebaut wird.

const N := MapData.SIZE
const C := 32
const DIRS := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]

var w: GameWorld
var ter: TerrainView
var _chunks := {}               ## Vector2i -> Array[MultiMeshInstance3D]
var _dirty := {}
var _aq := {}                   ## Zelle -> geglaettete Hoehe
var _walk := {}                 ## Ecke -> Laufhoehe auf Bruecken

func setup(world: GameWorld, terrain: TerrainView) -> void:
	w = world
	ter = terrain
	w.roads_changed.connect(_on_roads)
	w.aqua_changed.connect(_on_aqua)
	w.building_added.connect(_on_building)
	w.building_removed.connect(_on_building)
	w.land_changed.connect(_on_land)
	var aq_seen := []
	for i in N * N:
		if w.road[i] != 0:
			_mark(i % N, i / N)
			_paint_cell(i % N, i / N, true)
		elif w.bare[i] != 0:
			_paint_cell(i % N, i / N, false)
		if w.aqua[i] != 0:
			_mark(i % N, i / N)
			if not _aq.has(i):
				_smooth(i)
	for b: Building in w.buildings.values():
		if b.def.kind == "wall" or b.def.kind == "gate":
			_on_building(b)
	flush(9999)

# ---------------------------------------------------------------- Bodenbemalung

func paint_rect(r: Rect2i) -> void:
	for z in range(maxi(r.position.y, 1), mini(r.end.y, N - 1)):
		for x in range(maxi(r.position.x, 1), mini(r.end.x, N - 1)):
			_paint_cell(x, z, false)

func _paint_cell(x: int, z: int, spread: bool) -> void:
	var i := z * N + x
	var c := Color(0, 0, 0, 0)
	var o := w.occ[i]
	if o != 0:
		var b: Building = w.buildings[o]
		c.r = 0.35 if b.def.cat == "public" and b.def.passive else 0.85
		if b.def.has("crop") or b.def.has("pasture"):
			c.r = 0.15
	var rd := w.road[i]
	if rd != 0:
		c.r = 0.75
		c.a = 0.15 if rd & GameWorld.BRIDGE else (1.0 if (rd & 3) == GameWorld.PAVED else 0.5)
	elif o == 0:
		var near := 0
		for d in [1, -1, N, -N, N + 1, N - 1, -N - 1, 1 - N]:
			if w.road[i + d] != 0 or w.occ[i + d] != 0:
				near += 1
		c.r = minf(0.42, near * 0.11)
		if w.aqua[i] != 0:
			c.r = 0.45
	if w.bare[i] != 0:
		c.g = 1.0
	ter.paint(x, z, c)
	if spread:
		for d in DIRS:
			var j: int = (z + d.y) * N + x + d.x
			if w.road[j] == 0 and w.occ[j] == 0:
				_paint_cell(x + d.x, z + d.y, false)

# ---------------------------------------------------------------- Ereignisse

func _mark(x: int, z: int) -> void:
	_dirty[Vector2i(x / C, z / C)] = true

func _mark_rect(r: Rect2i) -> void:
	for z in range(maxi(r.position.y, 0) / C, mini(r.end.y, N - 1) / C + 1):
		for x in range(maxi(r.position.x, 0) / C, mini(r.end.x, N - 1) / C + 1):
			_dirty[Vector2i(x, z)] = true

func _on_roads(r: Rect2i) -> void:
	paint_rect(r.grow(1))
	_mark_rect(r)

func _on_aqua(r: Rect2i) -> void:
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_aq.erase(z * N + x)
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := z * N + x
			if w.aqua[i] != 0 and not _aq.has(i):
				_smooth(i)
	paint_rect(r)
	_mark_rect(r)

func _on_building(b: Building) -> void:
	paint_rect(b.rect().grow(2))
	if b.def.kind == "wall" or b.def.kind == "gate" or b.def.get("wallish", false):
		_mark_rect(b.rect().grow(1))

func _on_land(corners: PackedInt32Array) -> void:
	for i in corners:
		ter.corner_changed(i)
		if _walk.has(i):
			ter.set_walk(i, _walk[i])

## Hoehe der Leitung entlang des zusammenhaengenden Verlaufs glaetten.
func _smooth(start: int) -> void:
	var list := PackedInt32Array([start])
	var seen := {start: true}
	var k := 0
	while k < list.size() and list.size() < 3000:
		var i := list[k]
		k += 1
		for d in GameWorld.NB:
			var j: int = i + d
			if w.aqua[j] != 0 and not seen.has(j):
				seen[j] = true
				list.append(j)
	var y := {}
	var base := {}
	for i in list:
		var h := maxf(maxf(w.map.h[i], w.map.h[i + 1]), maxf(w.map.h[i + N], w.map.h[i + N + 1]))
		var lo := minf(minf(w.map.h[i], w.map.h[i + 1]), minf(w.map.h[i + N], w.map.h[i + N + 1]))
		base[i] = maxf(maxf(lo, 0.0) + (h - lo) * 0.5, 0.4)
		y[i] = base[i]
	for it in 14:
		for i in list:
			var s := 0.0
			var c := 0
			for d in GameWorld.NB:
				if y.has(i + d):
					s += y[i + d]
					c += 1
			if c > 1:
				y[i] = maxf(base[i], lerpf(y[i], s / c, 0.75))
	for i in list:
		_aq[i] = y[i]

func flush(limit := 1) -> void:
	for c in _dirty.keys():
		if limit <= 0:
			return
		limit -= 1
		_dirty.erase(c)
		_build(c)

func _build(c: Vector2i) -> void:
	for m in _chunks.get(c, []):
		m.queue_free()
	_chunks.erase(c)
	var parts := {}
	var add := func(mesh: String, xf: Transform3D) -> void:
		if not parts.has(mesh):
			parts[mesh] = []
		parts[mesh].append(xf)
	for z in range(maxi(c.y * C, 1), mini(c.y * C + C, N - 2)):
		for x in range(maxi(c.x * C, 1), mini(c.x * C + C, N - 2)):
			var i := z * N + x
			if w.road[i] & GameWorld.BRIDGE:
				_bridge(x, z, add)
			if w.aqua[i] != 0:
				_aqueduct(x, z, add)
			if w.occ[i] != 0:
				var b: Building = w.buildings[w.occ[i]]
				if b.def.kind == "wall":
					_wall(b, add)
	var out := []
	for k: String in parts:
		var list: Array = parts[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Mats.mesh(k)
		mm.instance_count = list.size()
		for q in list.size():
			mm.set_instance_transform(q, list[q])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		add_child(mi)
		out.append(mi)
	if not out.is_empty():
		_chunks[c] = out

func _mid(x: int, z: int) -> Vector3:
	return Vector3(x * 4.0 + 2.0, 0, z * 4.0 + 2.0)

# ---------------------------------------------------------------- Bauteile

func _aqueduct(x: int, z: int, add: Callable) -> void:
	var i := z * N + x
	var y: float = _aq.get(i, w.map.h[i])
	var p := _mid(x, z)
	p.y = y
	var links := []
	for k in 4:
		var d: Vector2i = DIRS[k]
		var j := i + d.y * N + d.x
		if w.aqua[j] != 0:
			links.append([k, (_aq.get(j, y) - y) * 0.25])
		elif w.occ[j] != 0 and w.buildings[w.occ[j]].type in ["castellum", "spring"]:
			links.append([k, 0.0])
	var over := w.road[i] != 0
	if over and links.size() == 2 and absi(links[0][0] - links[1][0]) == 2:
		add.call("aq_span", Inst.sheared(links[0][0], p, (links[0][1] - links[1][1]) * 0.5))
		return
	add.call("aq_pier", Transform3D(Basis(), p))
	for l in links:
		add.call("aq_arm", Inst.sheared(l[0], p, l[1]))

func _wall(b: Building, add: Callable) -> void:
	var i := b.cz * N + b.cx
	var p := _mid(b.cx, b.cz)
	p.y = b.y
	add.call("wall_pier", Transform3D(Basis(), p))
	for k in 4:
		var d: Vector2i = DIRS[k]
		var j := i + d.y * N + d.x
		if w.occ[j] == 0:
			continue
		var o: Building = w.buildings[w.occ[j]]
		if o.def.kind == "wall":
			add.call("wall_arm", Inst.sheared(k, p, (o.y - b.y) * 0.25))
		elif o.def.kind == "gate" or o.def.get("wallish", false):
			add.call("wall_arm", Inst.sheared(k, p, 0.0))

## Brueckenzelle: Verlauf zum naechsten Ufer suchen, Hoehe zwischen den Ufern angleichen.
func _bridge(x: int, z: int, add: Callable) -> void:
	var best := []
	for axis in 2:
		var d: int = N if axis == 0 else 1
		var i := z * N + x
		var a := 0
		while a < 24 and w.road[i - d * (a + 1)] & GameWorld.BRIDGE:
			a += 1
		var b := 0
		while b < 24 and w.road[i + d * (b + 1)] & GameWorld.BRIDGE:
			b += 1
		var ea := w.road[i - d * (a + 1)] != 0
		var eb := w.road[i + d * (b + 1)] != 0
		var score := (0 if ea else 40) + (0 if eb else 40) + a + b
		if best.is_empty() or score < best[0]:
			best = [score, axis, a, b, d]
	var axis: int = best[1]
	var a: int = best[2]
	var b: int = best[3]
	var i := z * N + x
	var d: int = best[4]
	var h0 := _bank(i - d * (a + 1))
	var h1 := _bank(i + d * (b + 1))
	var n := a + b + 1
	var y0 := lerpf(h0, h1, float(a) / n)
	var y1 := lerpf(h0, h1, float(a + 1) / n)
	var p := _mid(x, z)
	p.y = (y0 + y1) * 0.5
	add.call("bridge", Inst.sheared(0 if axis == 0 else 1, p, (y1 - y0) * 0.25))
	var side := 1 if axis == 0 else N
	for q in [[i, y0], [i + side, y0], [i + d, y1], [i + d + side, y1]]:
		_walk[q[0]] = q[1] + 0.06
		ter.set_walk(q[0], q[1] + 0.06)

func _bank(i: int) -> float:
	return maxf((w.map.h[i] + w.map.h[i + 1] + w.map.h[i + N] + w.map.h[i + N + 1]) * 0.25, 0.9)
