class_name Pacer
extends RefCounted
## Haelt die Bildrate: passt die Aufloesung der 3D-Welt stufenweise an die Leistung des Geraets an.

const LOW := 0.5
const STEP := 0.1

var scale := 1.0
var weak := false               ## auch mit kleinster Aufloesung zu langsam: Detailstufe senken
var _t := 0.0
var _n := 0
var _good := 0.0
var _slow := 0.0
var _bad := 9.0                 ## diese Stufe war zuletzt zu langsam
var _retry := 0.0
var _before := 0.0              ## Bildrate vor der letzten Senkung
var _useless := 0
var _hold := 0.0

func _init(start: float) -> void:
	scale = start

## Je Bild aufrufen; true, wenn sich scale geaendert hat. top = vom Spieler gewaehlte Aufloesung.
func step(dt: float, target: float, top: float) -> bool:
	if dt > 0.7:
		return false            # Ladepause, kein Mass fuer die Leistung
	_t += dt
	_n += 1
	if _t < 2.0:
		return false
	var fps := _n / _t
	var span := _t
	_t = 0.0
	_n = 0
	_retry -= span
	_hold -= span
	if _before > 0.0:
		# hat die Senkung ueberhaupt geholfen? Sonst bremst nicht die Grafikkarte.
		_useless = _useless + 1 if fps < _before * 1.05 else 0
		_before = 0.0
		if _useless >= 2 or _useless == 1 and scale <= LOW + 0.01:
			_useless = 0
			_hold = 300.0
			scale = minf(top, scale + 3.0 * STEP)
			return true
	if fps < target * 0.8:
		_good = 0.0
		if scale > LOW + 0.01:
			_slow = 0.0
			if _hold > 0.0:
				return false
			_bad = scale
			_retry = 60.0
			_before = fps
			scale = maxf(LOW, scale - (2.0 if fps < target * 0.5 else 1.0) * STEP)
			return true
		_slow += span
		if _slow > 8.0 and fps < 22.0:
			_slow = 0.0
			weak = true
	elif fps > target * 0.94:
		_slow = 0.0
		_good += span
		var up := minf(top, scale + STEP)
		if up > scale + 0.01 and _good > 10.0 and (up < _bad - 0.01 or _retry <= 0.0):
			_good = 0.0
			scale = up
			return true
	else:
		_good = 0.0
	return false
