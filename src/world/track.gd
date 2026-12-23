class_name Track
extends RefCounted
## Streckenzug mit Laengenmass; liefert Ort und Richtung zu einer Entfernung.

var pts := PackedVector2Array()
var acc := PackedFloat32Array()
var total := 0.0

func _init(p: PackedVector2Array) -> void:
	pts = p
	acc.resize(p.size())
	for i in range(1, p.size()):
		total += p[i].distance_to(p[i - 1])
		acc[i] = total

func at(d: float) -> Vector2:
	if pts.size() < 2:
		return pts[0] if pts.size() == 1 else Vector2.ZERO
	d = clampf(d, 0.0, total)
	var lo := 0
	var hi := pts.size() - 1
	while hi - lo > 1:
		var m := (lo + hi) / 2
		if acc[m] <= d:
			lo = m
		else:
			hi = m
	var s := acc[hi] - acc[lo]
	return pts[lo].lerp(pts[hi], 0.0 if s <= 0.0 else (d - acc[lo]) / s)

## Weich gerundeter Verlauf fuer Schiffe.
func smooth(d: float, r := 26.0) -> Vector2:
	return (at(d - r) + at(d - r * 0.5) + at(d) + at(d + r * 0.5) + at(d + r)) / 5.0
