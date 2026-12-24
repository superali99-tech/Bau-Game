class_name Det
extends RefCounted
## Rechenfunktionen, die auf jeder Plattform bitgleiche Ergebnisse liefern.
## Die Bibliotheksfunktionen von Windows und Android runden verschieden; fuer
## Mehrspielerpartien im Gleichlauf reicht das, um auseinanderzulaufen.

const _LN2 := 0.6931471805599453

static func exp(x: float) -> float:
	x = clampf(x, -40.0, 40.0)
	var k := roundf(x / _LN2)
	var r := x - k * _LN2
	var s := 1.0
	for i in range(11, 0, -1):
		s = 1.0 + s * r / i
	return s * float(1 << int(k)) if k >= 0.0 else s / float(1 << int(-k))

static func sin(x: float) -> float:
	x = x - roundf(x / TAU) * TAU
	if x > PI * 0.5:
		x = PI - x
	elif x < -PI * 0.5:
		x = -PI - x
	var q := x * x
	var s := 1.0
	for i in range(8, 0, -1):
		s = 1.0 - s * q / float(2 * i * (2 * i + 1))
	return x * s

static func cos(x: float) -> float:
	return Det.sin(x + PI * 0.5)

static func len2(x: float, y: float) -> float:
	return sqrt(x * x + y * y)
