class_name MapData
extends RefCounted
## Unveraenderliche Weltkarte plus Gelaendeanpassungen (Planieren unter Gebaeuden).
##
## Raster: SIZE x SIZE Zellen zu CELL Metern. Hoehen liegen an den Zellecken,
## Index = z * SIZE + x. Aufbau von map.bin siehe tools/mapgen/mapgen.py.

const SIZE := 1024
const CELL := 4.0
const EXTENT := SIZE * CELL
const BLOCK := 32

enum { SEA, SHALLOW, LAND, BEACH, RIVER, ROCK }

var id := ""
var title := {}
var islands: Array = []
var rivers: Array = []
var deposits: Array = []
var starts: Array = []

var h: PackedFloat32Array
var type: PackedByteArray
var region: PackedByteArray
var forest: PackedByteArray
var fertility: PackedByteArray
var veg: PackedByteArray      ## Bewuchs je Zelle: Art + 1, 0 = frei
var minmax: PackedFloat32Array

## Geaenderte Eckhoehen (Index -> Hoehe); wird mitgespeichert.
var height_delta := {}
## Rohstoffvorkommen: Zellindex -> Eintrag aus deposits
var deposit_at := {}

static func path_of(map_id: String) -> String:
	return "res://assets/maps/%s/map.bin" % map_id

static func load_map(map_id: String) -> MapData:
	var f := FileAccess.open(path_of(map_id), FileAccess.READ)
	if f == null:
		push_error("Karte nicht gefunden: " + map_id)
		return null
	if f.get_buffer(4).get_string_from_ascii() != "PAXM":
		push_error("Ungueltige Karte: " + map_id)
		return null
	var hl := f.get_32()
	var ul := f.get_32()
	var cl := f.get_32()
	var head: Dictionary = JSON.parse_string(f.get_buffer(hl).get_string_from_utf8())
	var raw := f.get_buffer(cl).decompress(ul, FileAccess.COMPRESSION_DEFLATE)
	var n := SIZE * SIZE
	var m := MapData.new()
	m.id = map_id
	m.title = head.title
	m.islands = head.islands
	m.rivers = head.rivers
	m.deposits = head.deposits
	m.starts = head.starts
	m.h = raw.slice(0, n * 4).to_float32_array()
	var o := n * 4
	m.type = raw.slice(o, o + n)
	m.region = raw.slice(o + n, o + 2 * n)
	m.forest = raw.slice(o + 2 * n, o + 3 * n)
	m.fertility = raw.slice(o + 3 * n, o + 4 * n)
	m.veg = raw.slice(o + 4 * n, o + 5 * n)
	m.minmax = raw.slice(o + 5 * n).to_float32_array()
	for d in m.deposits:
		m.deposit_at[int(d.cell[1]) * SIZE + int(d.cell[0])] = d
	return m

static func inside(x: int, z: int) -> bool:
	return x >= 0 and z >= 0 and x < SIZE - 1 and z < SIZE - 1

func cell_type(x: int, z: int) -> int:
	return type[z * SIZE + x] if inside(x, z) else SEA

## Hoehe in Weltkoordinaten (Meter), bilinear.
func height(wx: float, wz: float) -> float:
	var fx := clampf(wx / CELL, 0.0, SIZE - 1.001)
	var fz := clampf(wz / CELL, 0.0, SIZE - 1.001)
	var x := int(fx)
	var z := int(fz)
	fx -= x
	fz -= z
	var i := z * SIZE + x
	var a := h[i] + (h[i + 1] - h[i]) * fx
	var b := h[i + SIZE] + (h[i + SIZE + 1] - h[i + SIZE]) * fx
	return a + (b - a) * fz

## Mittlere Hoehe einer Zelle.
func cell_height(x: int, z: int) -> float:
	var i := z * SIZE + x
	return (h[i] + h[i + 1] + h[i + SIZE] + h[i + SIZE + 1]) * 0.25

## Groesster Hoehenunterschied der vier Ecken.
func cell_slope(x: int, z: int) -> float:
	var i := z * SIZE + x
	var a := h[i]
	var b := h[i + 1]
	var c := h[i + SIZE]
	var d := h[i + SIZE + 1]
	return maxf(maxf(a, b), maxf(c, d)) - minf(minf(a, b), minf(c, d))

func is_water(x: int, z: int) -> bool:
	return cell_type(x, z) <= SHALLOW

func is_land(x: int, z: int) -> bool:
	var t := cell_type(x, z)
	return t == LAND or t == BEACH or t == ROCK

func set_corner(i: int, v: float) -> void:
	h[i] = v
	height_delta[i] = v

func apply_delta(d: Dictionary) -> void:
	for i: int in d:
		h[i] = d[i]
	height_delta = d

func island_by_id(rid: int) -> Dictionary:
	for i in islands:
		if int(i.rid) == rid:
			return i
	return {}

## Schnitt eines Sehstrahls mit dem Gelaende; Rueckgabe Vector3 oder null.
func raycast(from: Vector3, dir: Vector3, max_dist := 6000.0) -> Variant:
	var t := 0.0
	if from.y > 280.0 and dir.y < -0.0001:
		t = (280.0 - from.y) / dir.y
	var step := 6.0
	var last := t
	while t < max_dist:
		var p := from + dir * t
		var g := maxf(height(p.x, p.z), 0.0)
		if p.y <= g:
			var lo := last
			var hi := t
			for k in 12:
				var mid := (lo + hi) * 0.5
				var q := from + dir * mid
				if q.y <= maxf(height(q.x, q.z), 0.0):
					hi = mid
				else:
					lo = mid
			return from + dir * hi
		if dir.y >= 0.0 and p.y > 300.0:
			return null
		last = t
		step = clampf((p.y - g) * 0.45, 1.5, 60.0)
		t += step
	return null
