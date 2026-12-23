class_name Squad
extends RefCounted
## Ein Trupp oder Schiff. Einzelne Soldaten existieren nur in der Darstellung.

enum { IDLE, MOVE, FIGHT }

var id := 0
var fid := 0
var type := ""
var def: Dictionary
var x := 0.0
var z := 0.0
var hx := 0.0                 ## Blickrichtung (Einheitsvektor)
var hz := 1.0
var hp := 1.0
var hp_max := 1.0
var state := IDLE
var at_sea := false           ## Landtrupp auf Transportschiff
var legs: Array = []          ## [[0 Land | 1 See, PackedVector2Array], ...]
var pi := 0                   ## naechster Punkt im ersten Abschnitt
var wait := 0.0
var cool := 0.0
var tq := 0                   ## Zieltrupp
var tb := 0                   ## Zielgebaeude
var goal := Vector2.ZERO
var attack := true            ## unterwegs angreifen
var forced := 0               ## befohlenes Ziel (Trupp-Id)
var forced_b := 0
var hit := 0.0                ## Zeit des letzten Treffers
var repath := 0.0
var rally := false
var tag := ""                 ## Kennung der KI-Gruppe

func men() -> int:
	return clampi(int(ceil(hp / hp_max * def.men)), 0, def.men)

func on_water() -> bool:
	return def.ship or at_sea

func pos() -> Vector2:
	return Vector2(x, z)

func speed_now() -> float:
	return 8.6 if at_sea else def.speed

const SAVED := ["id", "fid", "type", "x", "z", "hx", "hz", "hp", "hp_max", "state", "at_sea", "legs", "pi", "wait", "cool", "tq", "tb", "goal", "attack", "forced", "forced_b", "hit", "repath", "tag"]

func save() -> Array:
	var a := []
	for k in SAVED:
		a.append(get(k))
	return a

static func from_save(a: Array) -> Squad:
	var s := Squad.new()
	for i in mini(SAVED.size(), a.size()):
		s.set(SAVED[i], a[i])
	s.def = DB.units[s.type]
	return s
