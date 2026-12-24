class_name TradeMap
extends Control
## Mittelmeerkarte mit Handelsstaedten, Routen und eigenen Schiffen.

signal city_picked(id: String)

const HOME := Vector2(0.5355, 0.6302)

var city := ""                    ## gewaehlte Stadt
var ship := -1                    ## hervorgehobenes Schiff
var _tex: Texture2D
var _hot := ""

func _init() -> void:
	_tex = load("res://assets/ui/mare.webp")
	custom_minimum_size = Vector2(640, 336)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP

func _rect() -> Rect2:
	var s := _tex.get_size()
	var k := minf(size.x / s.x, size.y / s.y)
	return Rect2((size - s * k) * 0.5, s * k)

func _p(n: Vector2) -> Vector2:
	var r := _rect()
	return r.position + n * r.size

func _city(id: String) -> Vector2:
	var a: Array = DB.cities[id].pos
	return _p(Vector2(a[0], a[1]))

## Sanft geschwungener Seeweg zwischen Heimat und Stadt.
func _way(id: String) -> Curve2D:
	var a := _p(HOME)
	var b := _city(id)
	var c := Curve2D.new()
	var n := (b - a).orthogonal().normalized() * a.distance_to(b) * 0.16
	if n.y < 0.0:
		n = -n
	c.add_point(a, Vector2.ZERO, (b - a) * 0.3 + n)
	c.add_point(b, (a - b) * 0.3 + n, Vector2.ZERO)
	return c

func _process(_dt: float) -> void:
	if is_visible_in_tree():
		queue_redraw()

func _draw() -> void:
	draw_texture_rect(_tex, _rect(), false)
	var f := Game.f()
	if f == null:
		return
	var lines := {}
	for r: Dictionary in f.routes:
		if r.city != "":
			lines[r.city] = lines.get(r.city, false) or r.id == ship
	if city != "" and not lines.has(city):
		lines[city] = true
	for id: String in lines:
		var pts := _way(id).get_baked_points()
		var hot: bool = lines[id]
		for i in range(0, pts.size() - 1, 2):
			draw_line(pts[i], pts[mini(i + 1, pts.size() - 1)], Color(1.0, 0.86, 0.5, 0.95 if hot else 0.5), 3.0 if hot else 2.0, true)
	var h := _p(HOME)
	draw_circle(h, 9.0, Color("1c1410"))
	draw_circle(h, 7.0, f.color.lightened(0.15))
	draw_arc(h, 9.0, 0, TAU, 24, Ui.GOLD, 2.0, true)
	for id: String in DB.cities:
		var p := _city(id)
		var on := id == city
		var rad := 7.5 if on or id == _hot else 5.5
		draw_circle(p, rad + 2.0, Color("1c1410"))
		draw_circle(p, rad, Color("ffe9b0") if on else Color("c8442e"))
		if on:
			draw_arc(p, 13.0 + sin(Time.get_ticks_msec() * 0.005) * 1.6, 0, TAU, 30, Color("ffe9b0"), 2.0, true)
		var s := Loc.t("city." + id)
		var fs := 17 if on else 15
		var w := Ui.bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var up: bool = id in ["roma", "athenae", "byzantium", "antiochia"]
		var q := Vector2(clampf(p.x - w * 0.5, 2.0, size.x - w - 2.0), p.y - 13.0 if up else p.y + 24.0)
		if id == "ostia":
			q = Vector2(p.x - w - 12.0, p.y + 6.0)
		elif id == "neapolis":
			q = Vector2(p.x + 11.0, p.y + 8.0)
		elif id == "corinthus":
			q = Vector2(p.x - w - 9.0, p.y + 14.0)
		draw_string_outline(Ui.bold, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0.08, 0.05, 0.03, 0.85))
		draw_string(Ui.bold, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffe9b0") if on else Color("fbf0d8"))
	for r: Dictionary in f.routes:
		if r.city == "":
			continue
		var c := _way(r.city)
		var k := Market.route_progress(r)
		var p := c.sample_baked(c.get_baked_length() * k)
		var hot: bool = r.id == ship
		var s := 32.0 if hot else 25.0
		draw_circle(p, s * 0.56, Color(0.09, 0.06, 0.04, 0.9))
		draw_arc(p, s * 0.56, 0, TAU, 26, Ui.GOLD if hot else Color(Ui.GOLD, 0.6), 2.0, true)
		draw_texture_rect(Icons.sym("ship"), Rect2(p - Vector2(s, s) * 0.4, Vector2(s, s) * 0.8), false, Color("ffe9b0"))

func _hit(p: Vector2) -> String:
	var best := ""
	var bd := 42.0
	for id: String in DB.cities:
		var d := _city(id).distance_to(p)
		if d < bd:
			bd = d
			best = id
	return best

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_hot = _hit(e.position)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var id := _hit(e.position)
		if id != "":
			city = id
			Sfx.play("click", -6.0)
			city_picked.emit(id)
		accept_event()
