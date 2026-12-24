class_name WorldSound
extends RefCounted
## Raeumliche Geraeusche der Welt: Baustellen, Braende, Kaempfe, Marschtritt, Hafenglocke.

const NEAR := 280.0

var w: GameWorld
var _t := 1.0
var _k := 0
var _ships := {}

func setup(world: GameWorld) -> void:
	w = world

## Einmalige Ereignisse der Simulation.
func event(kind: String, p: Vector3, b: Vector3) -> void:
	match kind:
		"place":
			Sfx.at("build", p, 6.0, 0.25)
		"upgrade":
			Sfx.at("upgrade", p, 6.0, 0.25)
		"collapse":
			Sfx.at("raze", p, 8.0, 0.15)
		"embark":
			Sfx.at("splash", p, 5.0, 0.3)
		"arrows", "bolt":
			Sfx.at("arrow", p, 3.0, 0.35)
		"hit", "clash":
			Sfx.at("clash", p, 4.0, 0.28)
		"death":
			if b.x > 0.5:
				Sfx.at("splash", p, 6.0, 0.3)
		"fest":
			Sfx.at("cheer", p, 8.0, 2.0)

## Dauergeraeusche: reihum die naechste Baustelle, der naechste Brand, die naechste Truppe.
func update(dt: float, focus: Vector3, height: float) -> void:
	_t -= dt
	if _t > 0.0 or height > 380.0:
		return
	_t = 0.55
	_k = (_k + 1) % 4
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
			var best: Squad = null
			var bd := NEAR * NEAR
			for s: Squad in w.mil.list:
				if s.state == Squad.MOVE and not s.on_water():
					var d := Vector2(s.x, s.z).distance_squared_to(Vector2(focus.x, focus.z))
					if d < bd:
						bd = d
						best = s
			if best:
				Sfx.at("march", Vector3(best.x, w.map.height(best.x, best.z), best.z), 1.0, 1.4)
		3:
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
