extends Node
## Lageplan der Menuestadt fuer die Kamerafahrt.
func _ready() -> void:
	var w := SaveGame.from_bytes(FileAccess.get_file_as_bytes("res://assets/maps/menu.pax"))
	var hb := w.market.main_harbor(w.factions[0])
	print("Hafen ", hb.center(), " rot ", hb.rot, " Front ", w.mil.nav.front(hb, 260.0))
	var im := Image.create(360, 300, false, Image.FORMAT_RGB8)
	var ox := 380
	var oz := 560
	for z in 300:
		for x in 360:
			var h := w.map.height((x + ox) * 4.0, (z + oz) * 4.0)
			var c := Color(0.1, 0.25, 0.5).lerp(Color(0.3, 0.6, 0.8), clampf(1.0 + h / 12.0, 0, 1)) if h < 0.0 else Color(0.35, 0.5, 0.25).lerp(Color(0.8, 0.75, 0.6), clampf(h / 70.0, 0, 1))
			im.set_pixel(x, z, c)
	for b: Building in w.buildings.values():
		for z in b.d:
			for x in b.w:
				var q := Vector2i(b.cx + x - ox, b.cz + z - oz)
				if q.x >= 0 and q.y >= 0 and q.x < 360 and q.y < 300:
					im.set_pixelv(q, {"harbor": Color.RED, "colosseum": Color.MAGENTA, "house": Color(0.8, 0.35, 0.2), "naval_base": Color.YELLOW, "shipyard": Color.ORANGE, "lighthouse": Color.WHITE}.get(b.type, Color(0.95, 0.9, 0.8)))
	for e: Array in MenuScene.LANES:
		var pts := PackedVector2Array()
		for q: Array in e[4]:
			pts.append(Vector2(q[0], q[1]) * 4.0)
		var tr := Track.new(pts)
		var worst := -99.0
		var at := Vector2.ZERO
		for k in int(tr.total / 6.0):
			var p: Vector2 = tr.smooth(k * 6.0)
			var h := w.map.height(p.x, p.y)
			if h > worst:
				worst = h
				at = p / 4.0
			im.set_pixelv(Vector2i(int(p.x / 4.0) - ox, int(p.y / 4.0) - oz).clamp(Vector2i.ZERO, Vector2i(359, 299)), Color(1, 1, 0.3))
		print("%s Laenge %.0f flachste Stelle %.1f m bei %s" % [e[0], tr.total, worst, at])
	im.resize(1080, 900, Image.INTERPOLATE_NEAREST)
	im.save_png("/tmp/claude-0/s/274227483137/scratchpad/v/plan.png")
	get_tree().quit()
