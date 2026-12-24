class_name Chart
extends Control
## Verlaufslinie einer Groesse mit Ablesekreuz (Maus oder Finger).

var pts := PackedVector2Array()       ## x = Spielzeit in Sekunden, y = Wert
var col := Ui.GOLD
var fmt := func(v: float) -> String: return Loc.short(v)
var zero := true                      ## Nulllinie einschliessen
var small := false                    ## Kleinform ohne Achsen
var ref := NAN                        ## Bezugslinie (z. B. Grundpreis)
var _at := -1.0

func _init(size_ := Vector2(400, 220), small_ := false) -> void:
	custom_minimum_size = size_
	small = small_
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS

func set_data(p: PackedVector2Array) -> void:
	pts = p
	queue_redraw()

static func _step(span: float, n: int) -> float:
	var raw := maxf(span / n, 0.0001)
	var mag := pow(10.0, floorf(log(raw) / log(10.0)))
	for m in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if raw <= m * mag:
			return m * mag
	return 10.0 * mag

func _draw() -> void:
	var font := Ui.body
	var fs := 15
	var l := 6.0 if small else 62.0
	var b := 4.0 if small else 24.0
	var r := Rect2(l, 6.0, size.x - l - 10.0, size.y - b - 10.0)
	if pts.size() < 2:
		draw_string(font, Vector2(0, size.y * 0.5), Loc.t("ui.nodata"), HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, Ui.DIM)
		return
	var lo := pts[0].y
	var hi := pts[0].y
	for p in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	if not is_nan(ref):
		lo = minf(lo, ref)
		hi = maxf(hi, ref)
	if zero:
		lo = minf(lo, 0.0)
		hi = maxf(hi, 0.0)
	if hi - lo < 0.0001:
		hi = lo + 1.0
	var st := _step(hi - lo, 4)
	if not small:
		lo = floorf(lo / st) * st
		hi = ceilf(hi / st) * st
	else:
		var pad := (hi - lo) * 0.12
		lo -= pad
		hi += pad
	var x0 := pts[0].x
	var x1 := maxf(pts[-1].x, x0 + 1.0)
	var to := func(p: Vector2) -> Vector2:
		return Vector2(r.position.x + (p.x - x0) / (x1 - x0) * r.size.x, r.end.y - (p.y - lo) / (hi - lo) * r.size.y)
	if not small:
		var v := lo
		while v <= hi + st * 0.01:
			var y: float = to.call(Vector2(x0, v)).y
			draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1, 0.93, 0.8, 0.22 if absf(v) < st * 0.01 else 0.08), 1.0)
			draw_string(font, Vector2(0, y + 5), fmt.call(v), HORIZONTAL_ALIGNMENT_RIGHT, l - 8, fs, Ui.DIM)
			v += st
		var ts := maxf(_step((x1 - x0) / 60.0, 5), 1.0) * 60.0
		var t := ceilf(x0 / ts) * ts
		while t <= x1:
			var x: float = to.call(Vector2(t, lo)).x
			if x > r.position.x + 16 and x < r.end.x - 20:
				draw_string(font, Vector2(x - 40, size.y - 5), Loc.t("ui.min", [int(t / 60.0)]), HORIZONTAL_ALIGNMENT_CENTER, 80, fs, Ui.DIM)
			t += ts
	if not is_nan(ref):
		var y: float = to.call(Vector2(x0, ref)).y
		var x := r.position.x
		while x < r.end.x:
			draw_line(Vector2(x, y), Vector2(minf(x + 5, r.end.x), y), Color(Ui.DIM, 0.6), 1.0)
			x += 10
	# hoechstens ein Punkt je Bildpunkt
	var k := maxi(1, int(pts.size() / maxf(r.size.x, 1.0)))
	var line := PackedVector2Array()
	for i in range(0, pts.size(), k):
		line.append(to.call(pts[i]))
	if line[-1] != to.call(pts[-1]):
		line.append(to.call(pts[-1]))
	var base: float = to.call(Vector2(x0, clampf(0.0, lo, hi))).y if zero else r.end.y
	var poly := line.duplicate()
	poly.append(Vector2(line[-1].x, base))
	poly.append(Vector2(line[0].x, base))
	if not zero or lo >= 0.0:
		if Geometry2D.triangulate_polygon(poly).size() > 0:
			draw_colored_polygon(poly, Color(col, 0.13))
	draw_polyline(line, col, 2.0, true)
	draw_circle(line[-1], 4.5, Color("1c1410"))
	draw_circle(line[-1], 3.2, col)
	if _at >= 0.0:
		var best := pts[0]
		for p in pts:
			if absf(to.call(p).x - _at) < absf(to.call(best).x - _at):
				best = p
		var q: Vector2 = to.call(best)
		draw_line(Vector2(q.x, r.position.y), Vector2(q.x, r.end.y), Color(1, 0.95, 0.85, 0.45), 1.0)
		draw_circle(q, 6.0, Color("1c1410"))
		draw_circle(q, 4.2, col)
		var s: String = fmt.call(best.y) + ("" if small else "  ·  " + Loc.t("ui.min", [int(best.x / 60.0)]))
		var w := Ui.bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 16
		var bx := clampf(q.x - w * 0.5, r.position.x, maxf(r.end.x - w, r.position.x))
		var by := clampf(q.y - 38, 0.0, size.y - 28)
		draw_rect(Rect2(bx, by, w, 26), Color(0.09, 0.06, 0.045, 0.94))
		draw_rect(Rect2(bx, by, w, 26), Color(Ui.GOLD, 0.5), false, 1.0)
		draw_string(Ui.bold, Vector2(bx + 8, by + 19), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Ui.TEXT)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion or e is InputEventMouseButton and e.pressed:
		_at = e.position.x
		queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_at = -1.0
		queue_redraw()
