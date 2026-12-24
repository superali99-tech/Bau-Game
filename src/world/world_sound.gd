class_name WorldSound
extends RefCounted
## Raeumliche Geraeusche der Welt: Baustellen, Braende, Feste, Hafenglocke.

const NEAR := 280.0

var w: GameWorld
var _t := 1.0
var _k := 0
var _ships := {}

func setup(world: GameWorld) -> void:
	w = world

## Einmalige Ereignisse der Simulation.
func event(kind: String, p: Vector3) -> void:
	match kind:
		"place":
			Sfx.at("build", p, 6.0, 0.25)
		"upgrade":
			Sfx.at("upgrade", p, 6.0, 0.25)
		"collapse":
			Sfx.at("raze", p, 8.0, 0.15)
		"fest":
			Sfx.at("cheer", p, 8.0, 2.0)

## Dauergeraeusche: reihum die naechste Baustelle, der naechste Brand, ankommende Schiffe.
func update(dt: float, focus: Vector3, height: float) -> void:
	_t -= dt
	if _t > 0.0 or height > 380.0:
		return
	_t = 0.7
	_k = (_k + 1) % 3
	match _k:
		0:
			var b := _nearest(focus, func(x: Building) -> bool: return not x.done and not x.ruin and x.progress > 0.0)
			if b:
				Sfx.at("hammer", b.pos3(), 4.0, 1.1)
		1:
			var b := _nearest(focus, func(x: Building) -> bool: return x.fire > 0.0)
			if b:
				Sfx.at("fire", b.pos3(), 7.0, 1.9)
		2:
			_arrivals(focus)

func _nearest(focus: Vector3, ok: Callable) -> Building:
	var best: Building = null
	var bd := NEAR * NEAR
	for b in w.blist:
		if ok.call(b):
			var c := b.center()
			var d := Vector2(c.x - focus.x, c.y - focus.z).length_squared()
			if d < bd:
				bd = d
				best = b
	return best

## Glocke, wenn ein eigenes Handelsschiff im nahen Heimathafen festmacht.
func _arrivals(focus: Vector3) -> void:
	for f in w.factions:
		for r: Dictionary in f.routes:
			var st := int(r.state)
			if _ships.get(r.id, st) == 3 and st == 0:
				var h := w.market.main_harbor(f)
				if h and Vector2(h.center().x - focus.x, h.center().y - focus.z).length() < NEAR:
					Sfx.at("bell", h.pos3(), 4.0, 6.0)
			_ships[r.id] = st
