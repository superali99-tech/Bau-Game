class_name RoadNetwork
extends RefCounted
## Fahrzeitfeld aller Strassenzellen zum naechsten Lager (Breitensuche je Statthalter).

const N := MapData.SIZE
const COST_DIRT := 1.0
const COST_PAVED := 0.58

var w: GameWorld
var dist := PackedFloat32Array()     ## -1 = nicht angeschlossen
var next := PackedInt32Array()       ## naechste Zelle Richtung Lager, -hub-1 am Ziel
var _dirty := {}
var _seen := {}
var _pending: Array[Building] = []

func _init(world: GameWorld) -> void:
	w = world
	dist.resize(N * N)
	dist.fill(-1.0)
	next.resize(N * N)

func mark(fid: int) -> void:
	_dirty[fid] = true

func mark_building(b: Building) -> void:
	_pending.append(b)

func update() -> void:
	if not _dirty.is_empty():
		var fid: int = _dirty.keys()[0]
		_dirty.erase(fid)
		rebuild(fid)
	if not _pending.is_empty():
		for b in _pending:
			if w.buildings.has(b.id):
				_link(b)
		_pending.clear()

func rebuild(fid: int) -> void:
	for i: int in _seen.get(fid, []):
		dist[i] = -1.0
	var q := PackedInt32Array()
	var road := w.road
	for h: Building in w.hubs.get(fid, []):
		if h.ruin:
			continue
		for i in perimeter(h):
			if road[i] != 0 and dist[i] < 0.0:
				dist[i] = 0.5
				next[i] = -h.id - 1
				q.append(i)
	var k := 0
	while k < q.size():
		var i := q[k]
		k += 1
		var c := dist[i]
		for o: int in [1, N, -1, -N]:
			var j := i + o
			var r := road[j]
			if r != 0 and dist[j] < 0.0:
				dist[j] = c + (COST_PAVED if r & 2 else COST_DIRT)
				next[j] = i
				q.append(j)
	_seen[fid] = q
	for b in w.own(fid):
		_link(b)

func perimeter(b: Building) -> PackedInt32Array:
	var r := PackedInt32Array()
	for x in range(b.cx, b.cx + b.w):
		r.append((b.cz + b.d) * N + x)
		r.append((b.cz - 1) * N + x)
	for z in range(b.cz, b.cz + b.d):
		r.append(z * N + b.cx + b.w)
		r.append(z * N + b.cx - 1)
	return r

func _link(b: Building) -> void:
	if b.def.kind == "gate":
		return
	var door := b.door_cell()
	var best := -1
	var bd := INF
	var road := w.road
	for i in perimeter(b):
		if road[i] == 0:
			continue
		var c := dist[i]
		var v := c if c >= 0.0 else 9000.0
		if i == door.y * N + door.x:
			v -= 3.0
		if v < bd:
			bd = v
			best = i
	var old := b.dist
	b.link = best
	b.dist = dist[best] if best >= 0 else -1.0
	if b.def.get("hub", false) and best >= 0:
		b.dist = 0.0
	if (old < 0.0) != (b.dist < 0.0):
		if b.is_house():
			w.ppl.mark_house(b)
		elif b.def.has("service"):
			w.ppl.mark_area(b)

## Weg von einer Zelle zum Lager (Zellindizes), fuer Karren.
func path_to_hub(i: int, limit := 600) -> PackedInt32Array:
	var r := PackedInt32Array()
	while i >= 0 and r.size() < limit:
		r.append(i)
		if dist[i] < 0.0:
			break
		i = next[i]
	return r
