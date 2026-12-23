class_name Building
extends RefCounted
## Zustand eines Gebaeudes. Verhalten steckt in den Systemen (Economy, Population, Military ...).

var id := 0
var type := ""
var def: Dictionary
var fid := 0
var cx := 0
var cz := 0
var rot := 0
var w := 1
var d := 1
var y := 0.0
var variant := 0
var level := 1
var progress := 0.0          ## Baufortschritt 0..1
var done := false
var hp := 100.0
var paused := false
var fire := 0.0              ## 0 = kein Brand, sonst Staerke
var ruin := false

# Strassenanbindung
var link := -1               ## Strassenzelle vor dem Gebaeude, -1 = keine
var dist := -1.0             ## Fahrzeitstrecke bis zum naechsten Lager, -1 = unerreichbar

# Produktion
var t := 0.0
var eff := 0.0
var site := 1.0              ## Standortguete (Boden, Wald, Vorkommen)
var inv := {}
var out := {}
var why := ""                ## Grund fuer Stillstand (Textschluessel)
var cart := 0                ## 0 zu Hause, 1 unterwegs zum Lager, 2 Rueckweg
var cart_t := 0.0
var cart_len := 0.0
var load := {}               ## Ladung des Karrens
var made := 0.0              ## Gesamtproduktion (Statistik)

# Dienste
var active := false          ## versorgt (Wasser, Personal) und in Betrieb

# Haus
var tier := 0
var pop := 0
var sv := {}                 ## Dienst -> erreichte Stufe
var beauty := 0.0
var basic := 0.0
var comfort := 0.0
var can_up := false
var grow := 0.0

# Militaer
var queue: Array = []        ## [Einheit, Restzeit, Gesamtzeit]
var cool := 0.0
var rally := Vector2.ZERO
var capture := 0.0
var capture_by := -1

func center() -> Vector2:
	return Vector2((cx + w * 0.5) * MapData.CELL, (cz + d * 0.5) * MapData.CELL)

func pos3() -> Vector3:
	return Vector3((cx + w * 0.5) * MapData.CELL, y, (cz + d * 0.5) * MapData.CELL)

func rect() -> Rect2i:
	return Rect2i(cx, cz, w, d)

func transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rot * PI * 0.5), pos3())

func brain_fire(v: float) -> void:
	fire = clampf(fire + v, 0.0, 1.0)

func building_has(p: Vector2) -> bool:
	return p.x > cx * 4.0 and p.y > cz * 4.0 and p.x < (cx + w) * 4.0 and p.y < (cz + d) * 4.0

func is_house() -> bool:
	return def.kind == "house"

## Punkt vor dem Eingang (Zelle ausserhalb der Grundflaeche).
func door_cell() -> Vector2i:
	match rot:
		0: return Vector2i(cx + w / 2, cz + d)
		1: return Vector2i(cx + w, cz + d / 2)
		2: return Vector2i(cx + w / 2, cz - 1)
	return Vector2i(cx - 1, cz + d / 2)

## Mittlere Zelle (Durchfahrt eines Tores).
func door_axis_cell() -> Vector2i:
	return Vector2i(cx + w / 2, cz + d / 2)

const SAVED := ["id", "type", "fid", "cx", "cz", "rot", "y", "variant", "level", "progress", "done", "hp", "paused", "fire", "ruin",
	"t", "eff", "site", "inv", "out", "cart", "cart_t", "cart_len", "load", "made", "active", "tier", "pop", "sv", "beauty", "basic", "comfort",
	"can_up", "grow", "queue", "cool", "rally", "link", "dist", "why"]

func save() -> Array:
	var a := []
	for k in SAVED:
		a.append(get(k))
	return a

static func from_save(a: Array) -> Building:
	var b := Building.new()
	for i in mini(SAVED.size(), a.size()):
		b.set(SAVED[i], a[i])
	b.def = DB.buildings[b.type]
	b.fit()
	return b

## Grundflaeche passend zur Drehung.
func fit() -> void:
	w = def.w if rot % 2 == 0 else def.d
	d = def.d if rot % 2 == 0 else def.w
