class_name Overlay
extends Control
## Zeichen ueber der Stadt: Stoerungen, Braende, Truppenfahnen, Namen der Statthalter.

var hud: Hud
var w: GameWorld
var _marks: Array = []            ## [Vector3, Texture2D, Color, Groesse]
var _names: Array = []            ## [Vector3, Text, Color]
var _t := 0.0
var _pulse := 0.0

func _init(h: Hud) -> void:
	hud = h
	w = Game.w
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.fill(self)

func _process(dt: float) -> void:
	_t -= dt
	_pulse += dt
	if _t <= 0.0:
		_t = 0.5
		_collect()
	queue_redraw()

func _collect() -> void:
	_marks.clear()
	_names.clear()
	var h := hud.view.rig.height_above()
	var fo := hud.view.rig._focus
	var f := Game.f()
	if f == null:
		return
	var tm := hud.tools.mode
	var kind := hud.tools.deposit_kind()
	if kind != "":
		var tx := Icons.good(kind + "_ore" if kind in ["iron", "copper", "tin", "gold"] else kind)
		for d: Dictionary in hud.tools.free_deposits(kind):
			var px: float = d.cell[0] * 4.0 + 2.0
			var pz: float = d.cell[1] * 4.0 + 2.0
			_marks.append([Vector3(px, w.map.height(px, pz) + 9.0, pz), tx, Color.WHITE, 40.0])
	if h < 330.0:
		var reach := maxf(h * 1.7, 90.0)
		for b in w.own(f.id):
			var c := b.center()
			if absf(c.x - fo.x) > reach or absf(c.y - fo.z) > reach:
				continue
			var sym := ""
			var col := Ui.WARN
			var tex: Texture2D = null
			if b.fire > 0.0:
				sym = "fire"
				col = Color("ff8a4a")
			elif not b.done:
				continue
			elif b.is_house():
				if tm == "upgrade" and b.can_up:
					sym = "upgrade"
					col = Ui.GOOD
				elif b.dist < 0.0:
					sym = "road"
				elif f.happy[b.tier - 1] < 28.0 and b.id % 3 == 0:
					sym = "sad"
					col = Ui.BAD
			elif b.why != "" and b.why != "why.store":
				var k: String = b.why.get_slice(".", 1)
				if k == "input":
					tex = Icons.good(b.why.get_slice(".", 2))
					col = Color.WHITE
				else:
					sym = Inspector.WHY.get(k, "info")
			if sym != "":
				tex = Icons.sym(sym)
			if tex:
				_marks.append([Vector3(c.x, b.y + hud.view.builds.item_top(b) + 2.5, c.y), tex, col, 30.0 if h < 160.0 else 23.0])
			if _marks.size() > 90:
				break
		# Reichweite beim Platzieren: versorgte Haeuser hervorheben
		if tm in ["place", "move"] and hud.tools.info.get("houses", 0) > 0:
			var r := hud.tools._radius(DB.buildings[hud.tools.type])
			var cc := hud.tools._center() / 4.0
			for b in w.own(f.id):
				if b.is_house() and Vector2(b.cx + 1.5, b.cz + 1.5).distance_to(cc) <= r:
					_marks.append([Vector3(b.center().x, b.y + 11.0, b.center().y), Icons.sym("home"), Ui.GOOD, 22.0])
	else:
		for o in w.factions:
			if o.alive and not o.npc and o.id < w.map.starts.size():
				var hb := w.market.main_harbor(o)
				if hb:
					_names.append([Vector3(hb.center().x, 20, hb.center().y), o.name, o.color.lightened(0.45)])

func _draw() -> void:
	var cam := hud.view.rig.cam
	var vr := get_viewport_rect().grow(-10)
	for m: Array in _marks:
		if cam.is_position_behind(m[0]):
			continue
		var p := cam.unproject_position(m[0])
		if not vr.has_point(p):
			continue
		var s: float = m[3]
		draw_circle(p, s * 0.72, Color(0.07, 0.05, 0.04, 0.82))
		draw_arc(p, s * 0.72, 0, TAU, 26, Color(m[2], 0.95) if m[2] != Color.WHITE else Ui.WARN, 1.8, true)
		draw_texture_rect(m[1], Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false, m[2])
	for m: Array in _names:
		if cam.is_position_behind(m[0]):
			continue
		var p := cam.unproject_position(m[0])
		if vr.has_point(p):
			var sz := Ui.head_bold.get_string_size(m[1], HORIZONTAL_ALIGNMENT_CENTER, -1, 22)
			draw_string_outline(Ui.head_bold, p - Vector2(sz.x * 0.5, 0), m[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 7, Color(0, 0, 0, 0.8))
			draw_string(Ui.head_bold, p - Vector2(sz.x * 0.5, 0), m[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, m[2])
	_squads(cam, vr)
	if hud.tools.box.size != Vector2.ZERO:
		draw_rect(hud.tools.box, Color(1.0, 0.88, 0.5, 0.13))
		draw_rect(hud.tools.box, Color(1.0, 0.88, 0.5, 0.9), false, 1.6)

func _squads(cam: Camera3D, vr: Rect2) -> void:
	for s in w.mil.list:
		var g := Vector3(s.x, maxf(w.map.height(s.x, s.z), 0.0) + (12.0 if s.on_water() else 5.5), s.z)
		if cam.is_position_behind(g):
			continue
		var p := cam.unproject_position(g)
		if not vr.has_point(p):
			continue
		var f := w.factions[s.fid]
		var sel := hud.tools.squads.has(s.id)
		var foe := s.fid != Game.me and w.mil.hostile(Game.me, s.fid)
		var k := 1.0 if hud.view.rig.dist < 240.0 else 0.8
		var r := Rect2(p - Vector2(17, 44) * k, Vector2(34, 40) * k)
		if sel:
			draw_rect(r.grow(3.0), Color(1.0, 0.92, 0.55, 0.65 + 0.3 * sin(_pulse * 5.0)))
		draw_rect(r, f.color.darkened(0.25))
		draw_rect(r, Ui.BAD if foe else Ui.GOLD, false, 1.6)
		draw_colored_polygon(PackedVector2Array([Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), Vector2(p.x, r.end.y + 8.0 * k)]), f.color.darkened(0.25))
		var sym: String = "anchor" if s.def.ship else {"archers": "bow", "cavalry": "horse", "ballista": "ram"}.get(s.type, "cat_military")
		draw_texture_rect(Icons.sym(sym), Rect2(r.position + Vector2(5, 3) * k, Vector2(24, 24) * k), false, Color("fff3d0"))
		var hp := clampf(s.hp / s.hp_max, 0.0, 1.0)
		var b := Rect2(r.position.x + 3 * k, r.end.y - 9 * k, r.size.x - 6 * k, 5 * k)
		draw_rect(b, Color(0, 0, 0, 0.75))
		draw_rect(Rect2(b.position, Vector2(b.size.x * hp, b.size.y)), Ui.happy_color(hp * 80.0))
