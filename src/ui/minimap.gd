class_name Minimap
extends Control
## Uebersichtskarte mit Gebaeuden, Truppen und Blickfeld. Tippen oder Ziehen bewegt die Kamera.

const PX := 512                   ## Aufloesung der Gebaeudeebene (2 Zellen je Pixel)

var hud: Hud
var w: GameWorld
var zoom := 1.0
var _base: Texture2D
var _img: Image
var _tex: ImageTexture
var _dirty := true
var _t := 0.0
var _drag := false

func _init(h: Hud) -> void:
	hud = h
	w = Game.w
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_base = load("res://assets/maps/%s/preview.png" % w.map.id)
	_img = Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	repaint()
	_tex = ImageTexture.create_from_image(_img)
	w.building_added.connect(_paint)
	w.building_changed.connect(_paint)
	w.building_removed.connect(func(b: Building) -> void: _area(b.rect().grow(1)))
	w.roads_changed.connect(_area)

func repaint() -> void:
	_img.fill(Color(0, 0, 0, 0))
	for z in range(0, MapData.SIZE):
		var o := z * MapData.SIZE
		if w.road.slice(o, o + MapData.SIZE).count(0) == MapData.SIZE:
			continue
		for x in range(0, MapData.SIZE):
			if w.road[o + x] != 0:
				_img.set_pixel(x >> 1, z >> 1, Color(0.93, 0.86, 0.68, 0.85))
	for b: Building in w.buildings.values():
		_paint(b)
	_dirty = true

func _paint(b: Building) -> void:
	var c := w.factions[b.fid].color.lightened(0.18)
	if b.def.kind == "wall":
		c = Color(0.95, 0.92, 0.85)
	_img.fill_rect(Rect2i(b.cx / 2, b.cz / 2, maxi((b.w + 1) / 2, 1), maxi((b.d + 1) / 2, 1)), c)
	_dirty = true

func _area(r: Rect2i) -> void:
	r = r.intersection(Rect2i(0, 0, MapData.SIZE, MapData.SIZE))
	for z in range(r.position.y & ~1, r.end.y + 1, 2):
		for x in range(r.position.x & ~1, r.end.x + 1, 2):
			var c := Color(0, 0, 0, 0)
			for q in [0, 1, MapData.SIZE, MapData.SIZE + 1]:
				var i: int = mini(z * MapData.SIZE + x + q, w.occ.size() - 1)
				if w.occ[i] != 0 and w.buildings.has(w.occ[i]):
					c = w.factions[w.buildings[w.occ[i]].fid].color.lightened(0.18)
				elif w.road[i] != 0 and c.a == 0.0:
					c = Color(0.93, 0.86, 0.68, 0.85)
			_img.set_pixel(mini(x >> 1, PX - 1), mini(z >> 1, PX - 1), c)
	_dirty = true

func _src() -> Rect2:
	var s := 1.0 / zoom
	var c := Vector2(hud.view.rig.focus.x, hud.view.rig.focus.z) / MapData.EXTENT
	var p := (c - Vector2(s, s) * 0.5).clamp(Vector2.ZERO, Vector2(1.0 - s, 1.0 - s))
	return Rect2(p, Vector2(s, s))

func _to(p: Vector2, r: Rect2) -> Vector2:
	return (p / MapData.EXTENT - r.position) / r.size * size

func _process(dt: float) -> void:
	_t += dt
	if _dirty and _t > 0.7:
		_t = 0.0
		_dirty = false
		_tex.update(_img)
	if is_visible_in_tree():
		queue_redraw()

func _draw() -> void:
	var r := _src()
	var full := Rect2(Vector2.ZERO, size)
	draw_texture_rect_region(_base, full, Rect2(r.position * _base.get_size(), r.size * _base.get_size()))
	draw_texture_rect_region(_tex, full, Rect2(r.position * PX, r.size * PX))
	for s in w.mil.list:
		var p := _to(Vector2(s.x, s.z), r)
		if full.has_point(p):
			var c := w.factions[s.fid].color.lightened(0.35)
			draw_circle(p, 3.4, Color(0, 0, 0, 0.8))
			draw_circle(p, 2.4, c if not w.factions[s.fid].npc else Color(1.0, 0.15, 0.1))
	var kind := hud.tools.deposit_kind()
	if kind != "":
		for d: Dictionary in hud.tools.free_deposits(kind):
			var p := _to(Vector2(d.cell[0], d.cell[1]) * 4.0, r)
			if full.has_point(p):
				draw_circle(p, 5.0, Color(0, 0, 0, 0.85))
				draw_circle(p, 3.6, Color(1.0, 0.86, 0.4))
	# Blickfeld
	var rig := hud.view.rig
	var vs := get_viewport_rect().size
	var pts := PackedVector2Array()
	var pl := Plane(Vector3.UP, 0.0)
	for q in [Vector2(0, 0), Vector2(vs.x, 0), vs, Vector2(0, vs.y)]:
		var o := rig.cam.project_ray_origin(q)
		var d := rig.cam.project_ray_normal(q)
		d.y = minf(d.y, -0.09)
		var hit: Variant = pl.intersects_ray(o, d.normalized())
		if hit == null:
			return
		pts.append(_to(Vector2(hit.x, hit.z), r))
	pts.append(pts[0])
	draw_polyline(pts, Color(0, 0, 0, 0.6), 3.0)
	draw_polyline(pts, Color(1.0, 0.92, 0.62, 0.95), 1.4)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
			if e.pressed:
				_go(e.position)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = minf(zoom * 1.4, 5.0)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = maxf(zoom / 1.4, 1.0)
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		_go(e.position)
		accept_event()

func _go(p: Vector2) -> void:
	var r := _src()
	var q := (r.position + p / size * r.size) * MapData.EXTENT
	hud.view.rig.fly_to(Vector3(q.x, 0, q.y))
